/// Widget + state tests. These assert the ACCESSIBILITY and CORRECTNESS
/// guarantees, not just that widgets render.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:large_print_kakuro/engine/kakuro_engine.dart';
import 'package:large_print_kakuro/engine/generator.dart';
import 'package:large_print_kakuro/models/game_state.dart';
import 'package:large_print_kakuro/services/settings.dart';
import 'package:large_print_kakuro/services/progress.dart';
import 'package:large_print_kakuro/services/audio.dart';
import 'package:large_print_kakuro/services/daily_puzzle.dart';
import 'package:large_print_kakuro/widgets/app_theme.dart';
import 'package:large_print_kakuro/widgets/kakuro_board.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Audio', () {
    test('music is opt-in, sound effects are on', () async {
      final s = Settings();
      await s.load();
      // Unprompted music is an uninstall trigger for this audience.
      expect(s.music, isFalse);
      expect(s.sound, isTrue);
    });

    test('audio preferences persist', () async {
      final s = Settings();
      await s.load();
      await s.setMusic(true);
      await s.setSound(false);
      final again = Settings();
      await again.load();
      expect(again.music, isTrue);
      expect(again.sound, isFalse);
    });

    test('the silent fallback service never throws without a platform', () {
      // Widget tests have no audio plugin. Every call must be a safe no-op,
      // because audio must never be able to break the game.
      final a = AudioService.silent();
      expect(a.isReady, isFalse);
      for (final s in Sfx.values) {
        a.play(s);
      }
      expect(() => a.dispose(), returnsNormally);
    });

    test('AudioService.instance is never null', () {
      expect(AudioService.instance, isNotNull);
    });

    test('every sound effect maps to a declared asset path', () {
      for (final s in Sfx.values) {
        expect(s.path, startsWith('sfx/'));
        expect(s.path, endsWith('.ogg'));
      }
      for (final m in Music.values) {
        expect(m.path, startsWith('music/'));
        expect(m.path, endsWith('.ogg'));
      }
    });
  });

  group('Settings defaults', () {
    test('opens large with helpers on', () async {
      final s = Settings();
      await s.load();
      expect(s.fontScale, greaterThanOrEqualTo(1.15));
      expect(s.comboHelp, isTrue, reason: 'hiding combos gatekeeps beginners');
      expect(s.showMistakes, isTrue);
      expect(s.highlightRun, isTrue);
      expect(s.seenTutorial, isFalse);
    });

    test('font scale clamps to a legible range', () async {
      final s = Settings();
      await s.load();
      await s.setFontScale(99);
      expect(s.fontScale, lessThanOrEqualTo(1.6));
      await s.setFontScale(0);
      expect(s.fontScale, greaterThanOrEqualTo(0.85));
    });

    test('preferences survive a reload', () async {
      final a = Settings();
      await a.load();
      await a.setHighContrast(true);
      await a.setFontScale(1.45);
      final b = Settings();
      await b.load();
      expect(b.highContrast, isTrue);
      expect(b.fontScale, closeTo(1.45, 0.001));
    });
  });

  group('Progress + streaks', () {
    test('counts consecutive days and persists', () async {
      final p = Progress();
      await p.load();
      final t = DateTime.now();
      await p.markComplete(t.subtract(const Duration(days: 2)));
      await p.markComplete(t.subtract(const Duration(days: 1)));
      await p.markComplete(t);
      expect(p.currentStreak, 3);
      final q = Progress();
      await q.load();
      expect(q.currentStreak, 3);
    });

    test('a gap breaks the streak', () async {
      final p = Progress();
      await p.load();
      final t = DateTime.now();
      await p.markComplete(t.subtract(const Duration(days: 5)));
      await p.markComplete(t);
      expect(p.currentStreak, 1);
    });

    test('best times only improve', () async {
      final p = Progress();
      await p.load();
      await p.recordPractice(300, 'Easy');
      await p.recordPractice(200, 'Easy');
      await p.recordPractice(400, 'Easy');
      expect(p.bestTimes['Easy'], 200);
    });
  });

  group('GameState', () {
    late KakuroPuzzle puzzle;
    setUp(() => puzzle =
        KakuroGenerator.generate(difficulty: Difficulty.easy, seed: 4242));

    test('starts with givens pre-filled and not editable', () {
      final g = GameState(puzzle);
      for (final i in puzzle.givens) {
        expect(g.entries[i], puzzle.solution[i]);
        expect(g.isEditable(i), isFalse);
      }
    });

    test('block cells are never editable', () {
      final g = GameState(puzzle);
      for (int i = 0; i < puzzle.cellCount; i++) {
        if (puzzle.isBlock[i]) expect(g.isEditable(i), isFalse);
      }
    });

    test('a wrong value is reported and counted', () {
      final g = GameState(puzzle);
      final e = List.generate(puzzle.cellCount, (i) => i)
          .firstWhere((i) => g.isEditable(i));
      final wrong = puzzle.solution[e] == 9 ? 1 : 9;
      expect(g.place(e, wrong), isTrue);
      expect(g.mistakes, 1);
      expect(g.wrongCells, contains(e));
    });

    test('undo restores values and pencil notes', () {
      final g = GameState(puzzle);
      final e = List.generate(puzzle.cellCount, (i) => i)
          .firstWhere((i) => g.isEditable(i));
      g.toggleNote(e, 3);
      g.toggleNote(e, 7);
      expect(g.notes[e], {3, 7});
      g.place(e, puzzle.solution[e]);
      expect(g.notes[e], isEmpty);
      g.undo();
      expect(g.entries[e], 0);
      expect(g.notes[e], {3, 7}, reason: 'undo must restore pencil marks');
    });

    test('filling the solution solves the puzzle', () {
      final g = GameState(puzzle);
      for (int i = 0; i < puzzle.cellCount; i++) {
        if (g.isEditable(i)) g.place(i, puzzle.solution[i]);
      }
      expect(g.isSolved, isTrue);
      expect(g.mistakes, 0);
      expect(KakuroEngine.isComplete(puzzle, g.entries), isTrue);
    });

    test('save and restore round-trips exactly', () {
      final g = GameState(puzzle);
      final e = List.generate(puzzle.cellCount, (i) => i)
          .firstWhere((i) => g.isEditable(i));
      g.place(e, puzzle.solution[e]);
      g.elapsedSeconds = 123;
      g.mistakes = 2;
      final r = GameState.fromJson(g.toJson())!;
      expect(r.entries, g.entries);
      expect(r.elapsedSeconds, 123);
      expect(r.mistakes, 2);
      expect(r.puzzle.solution, puzzle.solution);
      expect(r.puzzle.givens, puzzle.givens);
      expect(r.puzzle.runs.length, puzzle.runs.length);
    });

    test('a corrupt save returns null instead of throwing', () {
      expect(GameState.fromJson('not json'), isNull);
      expect(GameState.fromJson('{"size":"wrong"}'), isNull);
    });

    test('runsAt returns the across and down run for a cell', () {
      final g = GameState(puzzle);
      final e = List.generate(puzzle.cellCount, (i) => i)
          .firstWhere((i) => g.isEditable(i));
      final runs = g.runsAt(e);
      expect(runs.length, 2, reason: 'every entry cell has an across and down run');
      expect(runs.where((r) => r.horizontal).length, 1);
      expect(runs.where((r) => !r.horizontal).length, 1);
    });
  });

  group('Daily puzzle', () {
    test('is deterministic regardless of time of day', () {
      final a = DailyPuzzle.forDate(DateTime(2026, 3, 15, 0, 0, 1));
      final b = DailyPuzzle.forDate(DateTime(2026, 3, 15, 23, 59));
      expect(a.solution, b.solution);
      expect(a.isBlock, b.isBlock);
    });

    test('consecutive days differ', () {
      expect(DailyPuzzle.forDate(DateTime(2026, 5, 1)).solution,
          isNot(DailyPuzzle.forDate(DateTime(2026, 5, 2)).solution));
    });

    test('weekday ramp follows newspaper convention', () {
      expect(DailyPuzzle.difficultyFor(DateTime(2026, 7, 27)), Difficulty.gentle);
      expect(DailyPuzzle.difficultyFor(DateTime(2026, 7, 30)), Difficulty.medium);
      expect(DailyPuzzle.difficultyFor(DateTime(2026, 8, 1)), Difficulty.hard);
    });

    test('a full quarter of dailies all generate and are unique', () {
      var d = DateTime(2026, 1, 1);
      int n = 0;
      while (d.isBefore(DateTime(2026, 4, 1))) {
        final p = DailyPuzzle.forDate(d);
        expect(KakuroEngine.countSolutions(p, limit: 2), 1,
            reason: '${d.toIso8601String().substring(0, 10)} is not unique');
        d = d.add(const Duration(days: 1));
        n++;
      }
      expect(n, 90);
    }, timeout: const Timeout(Duration(minutes: 3)));
  });

  group('Theme accessibility', () {
    testWidgets('buttons meet a 56dp minimum target', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Column(children: [
            FilledButton(onPressed: () {}, child: const Text('Play')),
            OutlinedButton(onPressed: () {}, child: const Text('Easy')),
          ]),
        ),
      ));
      for (final t in [find.byType(FilledButton), find.byType(OutlinedButton)]) {
        expect(tester.getSize(t).height, greaterThanOrEqualTo(56.0));
      }
    });

    testWidgets('high contrast is pure black on white', (tester) async {
      final hc = AppTheme.light(highContrast: true);
      expect(hc.colorScheme.onSurface, const Color(0xFF000000));
      expect(hc.colorScheme.surface, const Color(0xFFFFFFFF));
    });
  });

  group('Board widget', () {
    testWidgets('renders and reports the tapped cell', (tester) async {
      final p =
          KakuroGenerator.generate(difficulty: Difficulty.gentle, seed: 7);
      final g = GameState(p);
      int? tapped;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 360,
              height: 360,
              child: KakuroBoard(
                game: g,
                fontScale: 1.15,
                highContrast: false,
                highlightRun: true,
                showMistakes: true,
                onTapCell: (i) => tapped = i,
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      final rect = tester.getRect(find.byType(CustomPaint).last);
      final cell = rect.width / p.size;
      await tester.tapAt(rect.topLeft + Offset(cell * 2.5, cell * 3.5));
      await tester.pumpAndSettle();
      expect(tapped, 3 * p.size + 2);
    });
  });
}
