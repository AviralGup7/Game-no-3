import 'package:flutter_test/flutter_test.dart';
import 'package:large_print_kakuro/engine/kakuro_engine.dart';
import 'package:large_print_kakuro/engine/generator.dart';

void main() {
  group('combination table', () {
    test('classic kakuro facts', () {
      // 3 in 2 cells can only be 1+2.
      expect(KakuroEngine.combos(2, 3).length, 1);
      // 17 in 2 cells can only be 8+9.
      expect(KakuroEngine.combos(2, 17).length, 1);
      // 45 in 9 cells is 1..9 exactly once.
      expect(KakuroEngine.combos(9, 45).length, 1);
      // Impossible sums yield nothing.
      expect(KakuroEngine.combos(2, 1), isEmpty);
      expect(KakuroEngine.combos(2, 18), isEmpty);
    });

    test('min and max run sums', () {
      expect(KakuroEngine.minSum(2), 3);
      expect(KakuroEngine.maxSum(2), 17);
      expect(KakuroEngine.minSum(9), 45);
      expect(KakuroEngine.maxSum(9), 45);
    });
  });

  group('generation - the critical invariant', () {
    test('every puzzle has EXACTLY one solution', () {
      int n = 0;
      for (final d in Difficulty.values) {
        for (int s = 0; s < 10; s++) {
          final p = KakuroGenerator.generate(difficulty: d, seed: s * 211 + 13);
          expect(KakuroEngine.countSolutions(p, limit: 3), 1,
              reason: '${d.label} seed ${s * 211 + 13} is not unique');
          n++;
        }
      }
      expect(n, 40);
    });

    test('the stored solution satisfies every clue', () {
      for (final d in Difficulty.values) {
        for (int s = 0; s < 8; s++) {
          final p = KakuroGenerator.generate(difficulty: d, seed: s * 97 + 5);
          for (final r in p.runs) {
            final sum = r.cells.fold(0, (a, c) => a + p.solution[c]);
            expect(sum, r.sum, reason: '${d.label}: run sum mismatch');
            final digits = r.cells.map((c) => p.solution[c]).toSet();
            expect(digits.length, r.length,
                reason: '${d.label}: repeated digit inside a run');
            for (final c in r.cells) {
              expect(p.solution[c], inInclusiveRange(1, 9));
            }
          }
        }
      }
    });

    test('solver reproduces the stored solution', () {
      for (int s = 0; s < 8; s++) {
        final p =
            KakuroGenerator.generate(difficulty: Difficulty.easy, seed: s + 40);
        final solved = KakuroEngine.solve(p);
        expect(solved, isNotNull);
        for (int i = 0; i < p.cellCount; i++) {
          if (!p.isBlock[i]) expect(solved![i], p.solution[i]);
        }
      }
    });

    test('no run is shorter than 2 or longer than 9', () {
      for (final d in Difficulty.values) {
        for (int s = 0; s < 8; s++) {
          final p = KakuroGenerator.generate(difficulty: d, seed: s * 53 + 3);
          for (final r in p.runs) {
            expect(r.length, inInclusiveRange(2, 9),
                reason: 'a length-1 run is a giveaway and looks like a bug');
          }
        }
      }
    });

    test('every entry cell belongs to both an across and a down run', () {
      final p =
          KakuroGenerator.generate(difficulty: Difficulty.medium, seed: 777);
      final across = <int>{}, down = <int>{};
      for (final r in p.runs) {
        for (final c in r.cells) {
          (r.horizontal ? across : down).add(c);
        }
      }
      for (int i = 0; i < p.cellCount; i++) {
        if (p.isBlock[i]) continue;
        expect(across.contains(i), isTrue, reason: 'cell $i has no across run');
        expect(down.contains(i), isTrue, reason: 'cell $i has no down run');
      }
    });

    test('givens are few and always agree with the solution', () {
      for (final d in Difficulty.values) {
        for (int s = 0; s < 8; s++) {
          final p = KakuroGenerator.generate(difficulty: d, seed: s * 31 + 9);
          expect(p.givens.length, lessThanOrEqualTo(14),
              reason: 'too many givens leaves nothing to solve');
          for (final g in p.givens) {
            expect(p.isBlock[g], isFalse);
            expect(p.solution[g], inInclusiveRange(1, 9));
          }
        }
      }
    });

    test('is deterministic for a seed', () {
      final a = KakuroGenerator.generate(difficulty: Difficulty.easy, seed: 99);
      final b = KakuroGenerator.generate(difficulty: Difficulty.easy, seed: 99);
      expect(a.solution, b.solution);
      expect(a.isBlock, b.isBlock);
      expect(a.givens, b.givens);
    });

    test('different seeds give different puzzles', () {
      final a = KakuroGenerator.generate(difficulty: Difficulty.easy, seed: 1);
      final b = KakuroGenerator.generate(difficulty: Difficulty.easy, seed: 2);
      expect(a.solution, isNot(b.solution));
    });
  });

  group('conflict detection', () {
    late KakuroPuzzle p;
    setUp(() =>
        p = KakuroGenerator.generate(difficulty: Difficulty.easy, seed: 4242));

    test('the true solution has no conflicts', () {
      expect(KakuroEngine.findConflicts(p, p.solution), isEmpty);
      expect(KakuroEngine.isComplete(p, p.solution), isTrue);
    });

    test('a repeated digit in a run is flagged', () {
      final run = p.runs.firstWhere((r) => r.length >= 2);
      final grid = List<int>.filled(p.cellCount, 0);
      grid[run.cells[0]] = 3;
      grid[run.cells[1]] = 3;
      final bad = KakuroEngine.findConflicts(p, grid);
      expect(bad, containsAll([run.cells[0], run.cells[1]]));
    });

    test('overshooting a clue is flagged before the run is full', () {
      final run = p.runs.firstWhere((r) => r.length >= 2);
      final grid = List<int>.filled(p.cellCount, 0);
      grid[run.cells[0]] = 9;
      grid[run.cells[1]] = 9;
      expect(KakuroEngine.findConflicts(p, grid), isNotEmpty);
    });

    test('an empty grid is not complete', () {
      expect(
          KakuroEngine.isComplete(p, List<int>.filled(p.cellCount, 0)), isFalse);
    });
  });

  group('performance', () {
    test('generation stays fast enough for the UI thread', () {
      final sw = Stopwatch()..start();
      for (final d in Difficulty.values) {
        for (int s = 0; s < 5; s++) {
          KakuroGenerator.generate(difficulty: d, seed: s * 17 + 2);
        }
      }
      sw.stop();
      // 20 puzzles; generous ceiling so slow CI hardware does not flake.
      expect(sw.elapsedMilliseconds, lessThan(5000),
          reason: '20 puzzles took ${sw.elapsedMilliseconds}ms');
    });
  });
}
