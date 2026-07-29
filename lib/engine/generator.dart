/// Kakuro puzzle generation.
///
/// Strategy:
///   1. Lay out blocks so every run is 2-9 cells long (a 1-cell run is a
///      giveaway and looks like a mistake to the player).
///   2. Fill entry cells with a valid assignment (no repeats per run).
///   3. Derive each clue from the filled values.
///   4. VERIFY the result has exactly one solution; retry if not.
///
/// Step 4 is the whole point. A kakuro whose clues admit two fillings is
/// unsolvable by logic, and the player cannot tell that it is our fault.
library;

import 'kakuro_engine.dart';

class KakuroGenerator {
  static KakuroPuzzle generate({
    required Difficulty difficulty,
    required int seed,
    int maxAttempts = 40,
  }) {
    final size = difficulty.size;

    for (int attempt = 0; attempt < maxAttempts; attempt++) {
      final rng = Mulberry32(seed + attempt * 7919);
      final isBlock = _layout(size, difficulty.blockRatio, rng);
      final runs = _findRuns(size, isBlock);

      if (runs.isEmpty) continue;
      if (runs.any((r) => r.length < 2 || r.length > 9)) continue;
      if (!_allCellsFullyConstrained(size, isBlock, runs)) continue;

      final solution = _fillGrid(size, isBlock, runs, rng);
      if (solution == null) continue;

      for (final r in runs) {
        r.sum = r.cells.fold(0, (a, c) => a + solution[c]);
      }

      final across = List<int>.filled(size * size, 0);
      final down = List<int>.filled(size * size, 0);
      for (final r in runs) {
        if (r.horizontal) {
          across[r.clueCell] = r.sum;
        } else {
          down[r.clueCell] = r.sum;
        }
      }

      var puzzle = KakuroPuzzle(
        size: size,
        isBlock: isBlock,
        acrossClue: across,
        downClue: down,
        solution: solution,
        runs: runs,
        difficulty: difficulty,
        seed: seed,
        givens: const {},
      );

      // Ambiguity in kakuro is structural, not bad luck: differing solutions
      // form closed swap cycles where values rotate between cells while every
      // run sum stays identical. Measured on 6x6: 200 random fillings of one
      // layout produced ZERO unique puzzles, best case 2 solutions.
      //
      // The standard remedy is to pre-fill a small number of cells. We add the
      // fewest givens that collapse the ambiguity, always choosing a cell that
      // actually differs between two solutions - so every given does real work.
      final givens = <int>{};
      for (int guard = 0; guard < 12; guard++) {
        final n = KakuroEngine.countSolutions(puzzle, limit: 2);
        if (n == 1) {
          return puzzle;
        }
        if (n == 0) break; // over-constrained: abandon this layout
        final cell = _firstDifferingCell(puzzle);
        if (cell == null) break;
        givens.add(cell);
        puzzle = KakuroPuzzle(
          size: size,
          isBlock: isBlock,
          acrossClue: across,
          downClue: down,
          solution: solution,
          runs: runs,
          difficulty: difficulty,
          seed: seed,
          givens: Set.of(givens),
        );
      }
    }

    throw GenerationFailure(
        'Could not build a unique ${difficulty.label} kakuro from seed $seed '
        'in $maxAttempts attempts.');
  }

  /// Find a cell where two different solutions disagree. Pre-filling such a
  /// cell is guaranteed to eliminate at least one solution, whereas pre-filling
  /// an agreeing cell would change nothing.
  static int? _firstDifferingCell(KakuroPuzzle p) {
    final sols = KakuroEngine.enumerateSolutions(p, limit: 2);
    if (sols.length < 2) return null;
    for (int i = 0; i < p.cellCount; i++) {
      if (p.isBlock[i] || p.givens.contains(i)) continue;
      if (sols[0][i] != sols[1][i]) return i;
    }
    return null;
  }

  /// Block layout, built to be VALID BY CONSTRUCTION.
  ///
  /// Purely random block placement is hopeless here: it almost always strands
  /// a single entry cell between two blocks, and a length-1 run is both a
  /// giveaway and a layout bug. Measured: 60/60 random layouts rejected.
  ///
  /// Instead we start from an all-entry interior and only convert a cell to a
  /// block when doing so leaves EVERY affected run either empty or >= 2 cells.
  /// That makes the constraint an invariant of the construction rather than a
  /// filter applied afterwards.
  static List<bool> _layout(int size, double ratio, Mulberry32 rng) {
    final b = List<bool>.filled(size * size, false);
    for (int c = 0; c < size; c++) {
      b[c] = true; // top row holds down-clues
    }
    for (int r = 0; r < size; r++) {
      b[r * size] = true; // left column holds across-clues
    }

    final interior = <int>[];
    for (int r = 1; r < size; r++) {
      for (int c = 1; c < size; c++) {
        interior.add(r * size + c);
      }
    }
    rng.shuffle(interior);

    final target = (interior.length * ratio).round();
    int placed = 0;
    for (final idx in interior) {
      if (placed >= target) break;
      b[idx] = true;
      if (_runsAllValid(size, b)) {
        placed++;
      } else {
        b[idx] = false; // would strand a cell: undo
      }
    }
    return b;
  }

  /// True when every maximal run in the current layout has length 0 or 2..9.
  static bool _runsAllValid(int size, List<bool> b) {
    for (int r = 1; r < size; r++) {
      int len = 0;
      for (int c = 1; c <= size; c++) {
        final blocked = c == size || b[r * size + c];
        if (blocked) {
          if (len == 1 || len > 9) return false;
          len = 0;
        } else {
          len++;
        }
      }
    }
    for (int c = 1; c < size; c++) {
      int len = 0;
      for (int r = 1; r <= size; r++) {
        final blocked = r == size || b[r * size + c];
        if (blocked) {
          if (len == 1 || len > 9) return false;
          len = 0;
        } else {
          len++;
        }
      }
    }
    return true;
  }

  /// Collect every maximal horizontal and vertical run of entry cells.
  static List<Run> _findRuns(int size, List<bool> isBlock) {
    final runs = <Run>[];

    // Horizontal
    for (int r = 0; r < size; r++) {
      int c = 0;
      while (c < size) {
        if (isBlock[r * size + c]) {
          c++;
          continue;
        }
        final start = c;
        final cells = <int>[];
        while (c < size && !isBlock[r * size + c]) {
          cells.add(r * size + c);
          c++;
        }
        // The clue lives on the block immediately left of the run.
        if (start == 0) return const []; // no clue cell: invalid layout
        runs.add(Run(
          cells: cells,
          horizontal: true,
          clueCell: r * size + (start - 1),
        ));
      }
    }

    // Vertical
    for (int c = 0; c < size; c++) {
      int r = 0;
      while (r < size) {
        if (isBlock[r * size + c]) {
          r++;
          continue;
        }
        final start = r;
        final cells = <int>[];
        while (r < size && !isBlock[r * size + c]) {
          cells.add(r * size + c);
          r++;
        }
        if (start == 0) return const [];
        runs.add(Run(
          cells: cells,
          horizontal: false,
          clueCell: (start - 1) * size + c,
        ));
      }
    }

    return runs;
  }

  static bool _allCellsFullyConstrained(
      int size, List<bool> isBlock, List<Run> runs) {
    final across = <int>{}, down = <int>{};
    for (final r in runs) {
      for (final c in r.cells) {
        (r.horizontal ? across : down).add(c);
      }
    }
    for (int i = 0; i < size * size; i++) {
      if (isBlock[i]) continue;
      if (!across.contains(i) || !down.contains(i)) return false;
    }
    return true;
  }

  /// Backtracking fill honouring the no-repeat-per-run rule.
  static List<int>? _fillGrid(
      int size, List<bool> isBlock, List<Run> runs, Mulberry32 rng) {
    final grid = List<int>.filled(size * size, 0);
    final runsOf = List.generate(size * size, (_) => <Run>[]);
    for (final r in runs) {
      for (final c in r.cells) {
        runsOf[c].add(r);
      }
    }
    final order = <int>[];
    for (int i = 0; i < size * size; i++) {
      if (!isBlock[i]) order.add(i);
    }

    bool rec(int k) {
      if (k == order.length) return true;
      final cell = order[k];
      final vals = [1, 2, 3, 4, 5, 6, 7, 8, 9];
      rng.shuffle(vals);
      for (final v in vals) {
        bool ok = true;
        for (final run in runsOf[cell]) {
          for (final c in run.cells) {
            if (c != cell && grid[c] == v) {
              ok = false;
              break;
            }
          }
          if (!ok) break;
        }
        if (!ok) continue;
        grid[cell] = v;
        if (rec(k + 1)) return true;
        grid[cell] = 0;
      }
      return false;
    }

    return rec(0) ? grid : null;
  }
}

/// Test-only access to the private stages, so a diagnostic can attribute
/// generation failures to a specific step instead of guessing.
class KakuroGeneratorTestHook {
  static List<bool> layout(int size, double ratio, Mulberry32 rng) =>
      KakuroGenerator._layout(size, ratio, rng);
  static List<Run> findRuns(int size, List<bool> b) =>
      KakuroGenerator._findRuns(size, b);
  static bool fullyConstrained(int size, List<bool> b, List<Run> runs) =>
      KakuroGenerator._allCellsFullyConstrained(size, b, runs);
  static List<int>? fill(
          int size, List<bool> b, List<Run> runs, Mulberry32 rng) =>
      KakuroGenerator._fillGrid(size, b, runs, rng);
}
