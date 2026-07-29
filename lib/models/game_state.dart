/// Mutable game state: entries, notes, undo, timer. Kept out of the widget
/// tree so it is unit-testable and serialisable for save/resume.
library;

import 'dart:convert';
import '../engine/kakuro_engine.dart';

class _Move {
  final int index;
  final int prevValue;
  final Set<int> prevNotes;
  _Move(this.index, this.prevValue, this.prevNotes);
}

class GameState {
  final KakuroPuzzle puzzle;
  final List<int> entries;
  final List<Set<int>> notes;
  final List<_Move> _undo = [];

  int selected = -1;
  bool noteMode = false;
  int mistakes = 0;
  int hintsUsed = 0;
  int elapsedSeconds = 0;

  GameState(this.puzzle)
      : entries = List<int>.filled(puzzle.cellCount, 0),
        notes = List.generate(puzzle.cellCount, (_) => <int>{}) {
    // Pre-filled cells are part of the puzzle, not the player's work.
    for (final g in puzzle.givens) {
      entries[g] = puzzle.solution[g];
    }
  }

  bool isEditable(int i) => !puzzle.isBlock[i] && !puzzle.isGiven(i);
  bool get canUndo => _undo.isNotEmpty;

  int get filledCount {
    int n = 0;
    for (int i = 0; i < puzzle.cellCount; i++) {
      if (!puzzle.isBlock[i] && entries[i] != 0) n++;
    }
    return n;
  }

  /// Returns true if the placed value was WRONG.
  bool place(int index, int value) {
    if (!isEditable(index)) return false;
    _undo.add(_Move(index, entries[index], Set.of(notes[index])));
    entries[index] = value;
    notes[index].clear();
    final wrong = value != 0 && value != puzzle.solution[index];
    if (wrong) mistakes++;
    return wrong;
  }

  void toggleNote(int index, int value) {
    if (!isEditable(index) || entries[index] != 0) return;
    _undo.add(_Move(index, entries[index], Set.of(notes[index])));
    if (!notes[index].add(value)) notes[index].remove(value);
  }

  void erase(int index) {
    if (!isEditable(index)) return;
    if (entries[index] == 0 && notes[index].isEmpty) return;
    _undo.add(_Move(index, entries[index], Set.of(notes[index])));
    entries[index] = 0;
    notes[index].clear();
  }

  void undo() {
    if (_undo.isEmpty) return;
    final m = _undo.removeLast();
    entries[m.index] = m.prevValue;
    notes[m.index]
      ..clear()
      ..addAll(m.prevNotes);
  }

  Set<int> get conflicts => KakuroEngine.findConflicts(puzzle, entries);

  Set<int> get wrongCells {
    final out = <int>{};
    for (int i = 0; i < puzzle.cellCount; i++) {
      if (isEditable(i) && entries[i] != 0 && entries[i] != puzzle.solution[i]) {
        out.add(i);
      }
    }
    return out;
  }

  bool get isSolved {
    for (int i = 0; i < puzzle.cellCount; i++) {
      if (!puzzle.isBlock[i] && entries[i] != puzzle.solution[i]) return false;
    }
    return true;
  }

  /// Runs passing through a cell - drives the highlight and combo help.
  List<Run> runsAt(int index) =>
      puzzle.runs.where((r) => r.cells.contains(index)).toList();

  /// Next hint: the first empty cell whose value is forced. Falls back to any
  /// empty cell. Returning a deducible cell makes a hint feel like teaching.
  int? nextHintCell() {
    for (int i = 0; i < puzzle.cellCount; i++) {
      if (!isEditable(i) || entries[i] != 0) continue;
      return i;
    }
    return null;
  }

  String toJson() => jsonEncode({
        'size': puzzle.size,
        'isBlock': puzzle.isBlock,
        'across': puzzle.acrossClue,
        'down': puzzle.downClue,
        'solution': puzzle.solution,
        'difficulty': puzzle.difficulty.index,
        'seed': puzzle.seed,
        'givens': puzzle.givens.toList(),
        'runs': puzzle.runs
            .map((r) => {
                  'cells': r.cells,
                  'h': r.horizontal,
                  'clue': r.clueCell,
                  'sum': r.sum,
                })
            .toList(),
        'entries': entries,
        'notes': notes.map((s) => s.toList()).toList(),
        'mistakes': mistakes,
        'hints': hintsUsed,
        'seconds': elapsedSeconds,
      });

  static GameState? fromJson(String raw) {
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final runs = (m['runs'] as List)
          .map((e) => Run(
                cells: (e['cells'] as List).cast<int>(),
                horizontal: e['h'] as bool,
                clueCell: e['clue'] as int,
                sum: e['sum'] as int,
              ))
          .toList();
      final p = KakuroPuzzle(
        size: m['size'] as int,
        isBlock: (m['isBlock'] as List).cast<bool>(),
        acrossClue: (m['across'] as List).cast<int>(),
        downClue: (m['down'] as List).cast<int>(),
        solution: (m['solution'] as List).cast<int>(),
        runs: runs,
        difficulty: Difficulty.values[m['difficulty'] as int],
        seed: m['seed'] as int,
        givens: (m['givens'] as List).cast<int>().toSet(),
      );
      final g = GameState(p);
      final e = (m['entries'] as List).cast<int>();
      for (int i = 0; i < g.entries.length && i < e.length; i++) {
        g.entries[i] = e[i];
      }
      final n = m['notes'] as List;
      for (int i = 0; i < g.notes.length && i < n.length; i++) {
        g.notes[i] = (n[i] as List).cast<int>().toSet();
      }
      g.mistakes = m['mistakes'] as int? ?? 0;
      g.hintsUsed = m['hints'] as int? ?? 0;
      g.elapsedSeconds = m['seconds'] as int? ?? 0;
      return g;
    } catch (_) {
      // A corrupt save must never crash the app; just start fresh.
      return null;
    }
  }
}
