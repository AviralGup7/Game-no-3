/// Kakuro generation and solving.
///
/// Pure Dart, no Flutter imports, so the engine unit-tests on a bare VM.
///
/// Kakuro rules:
///   * The board is a grid of BLOCK cells (with optional clues) and ENTRY cells.
///   * Each horizontal or vertical RUN of entry cells has a clue = its sum.
///   * A run uses digits 1-9 with NO REPEATS inside that run.
///
/// The non-negotiable invariant, exactly as in the sudoku build: every puzzle
/// has EXACTLY ONE solution. A player who fills a grid that satisfies every
/// visible clue, only to be told it is wrong, concludes the app is broken.
library;

/// Deterministic PRNG so a seed maps to the same puzzle on every device.
/// This is what lets the daily puzzle work with no server at all.
class Mulberry32 {
  int _s;
  Mulberry32(int seed) : _s = seed & 0xFFFFFFFF;

  double next() {
    _s = (_s + 0x6D2B79F5) & 0xFFFFFFFF;
    int t = _s;
    t = (t ^ (t >>> 15)) * (t | 1) & 0xFFFFFFFF;
    t = (t ^ (t + ((t ^ (t >>> 7)) * (t | 61) & 0xFFFFFFFF))) & 0xFFFFFFFF;
    return ((t ^ (t >>> 14)) & 0xFFFFFFFF) / 4294967296.0;
  }

  int nextInt(int max) => (next() * max).floor();

  void shuffle<T>(List<T> l) {
    for (int i = l.length - 1; i > 0; i--) {
      final j = nextInt(i + 1);
      final t = l[i];
      l[i] = l[j];
      l[j] = t;
    }
  }
}

enum Difficulty { gentle, easy, medium, hard }

extension DifficultyInfo on Difficulty {
  String get label => switch (this) {
        Difficulty.gentle => 'Gentle',
        Difficulty.easy => 'Easy',
        Difficulty.medium => 'Medium',
        Difficulty.hard => 'Hard',
      };

  /// Plain language. "Expert"/"evil" naming implies failure and discourages
  /// people from starting - the opposite of what this audience needs.
  String get blurb => switch (this) {
        Difficulty.gentle => 'A small grid to warm up',
        Difficulty.easy => 'A relaxed puzzle',
        Difficulty.medium => 'A bit more thinking',
        Difficulty.hard => 'A real challenge',
      };

  /// Grid size. Kept deliberately small: a 9x9 kakuro at 160% text still has
  /// to show a two-digit clue in half a cell.
  int get size => switch (this) {
        Difficulty.gentle => 5,
        Difficulty.easy => 6,
        Difficulty.medium => 7,
        Difficulty.hard => 8,
      };

  /// Probability a cell becomes a block during layout generation.
  double get blockRatio => switch (this) {
        Difficulty.gentle => 0.34,
        Difficulty.easy => 0.30,
        Difficulty.medium => 0.27,
        Difficulty.hard => 0.24,
      };
}

/// A straight run of entry cells sharing one clue.
class Run {
  final List<int> cells;   // board indices, in reading order
  final bool horizontal;
  final int clueCell;      // index of the block cell holding the clue
  int sum;

  Run({
    required this.cells,
    required this.horizontal,
    required this.clueCell,
    this.sum = 0,
  });

  int get length => cells.length;
}

/// A generated puzzle.
class KakuroPuzzle {
  final int size;
  /// true where the cell is a block (wall/clue), false where it is an entry.
  final List<bool> isBlock;
  /// Clue shown on a block cell for the run running RIGHT from it (0 = none).
  final List<int> acrossClue;
  /// Clue for the run running DOWN from it (0 = none).
  final List<int> downClue;
  /// The unique solution; 0 on block cells.
  final List<int> solution;
  final List<Run> runs;
  final Difficulty difficulty;
  final int seed;
  /// Cells pre-filled for the player. Kakuro ambiguity is structural (closed
  /// swap cycles keep every run sum identical), so a small number of givens is
  /// the standard way to force a single solution.
  final Set<int> givens;

  const KakuroPuzzle({
    required this.size,
    required this.isBlock,
    required this.acrossClue,
    required this.downClue,
    required this.solution,
    required this.runs,
    required this.difficulty,
    required this.seed,
    this.givens = const {},
  });

  bool isGiven(int i) => givens.contains(i);

  int get cellCount => size * size;
  int get entryCount => isBlock.where((b) => !b).length;

  String get debugString {
    final b = StringBuffer();
    for (int r = 0; r < size; r++) {
      for (int c = 0; c < size; c++) {
        final i = r * size + c;
        if (isBlock[i]) {
          final a = acrossClue[i], d = downClue[i];
          if (a == 0 && d == 0) {
            b.write('  ####  ');
          } else {
            b.write('${d == 0 ? "  " : d.toString().padLeft(2)}'
                '\\'
                '${a == 0 ? "  " : a.toString().padRight(2)} ');
          }
        } else {
          b.write('   ${solution[i]}    ');
        }
      }
      b.writeln();
    }
    return b.toString();
  }
}

class GenerationFailure implements Exception {
  final String message;
  GenerationFailure(this.message);
  @override
  String toString() => 'GenerationFailure: $message';
}

class KakuroEngine {
  /// All subsets of 1..9 of a given length summing to a target, as bitmasks.
  /// Cached because the solver queries this constantly.
  static final Map<int, List<int>> _comboCache = {};

  static List<int> combos(int length, int sum) {
    final key = length * 100 + sum;
    final hit = _comboCache[key];
    if (hit != null) return hit;

    final out = <int>[];
    void rec(int start, int remaining, int count, int mask) {
      if (count == 0) {
        if (remaining == 0) out.add(mask);
        return;
      }
      for (int v = start; v <= 9; v++) {
        if (v > remaining) break;
        rec(v + 1, remaining - v, count - 1, mask | (1 << v));
      }
    }

    if (length >= 1 && length <= 9 && sum >= 1 && sum <= 45) {
      rec(1, sum, length, 0);
    }
    _comboCache[key] = out;
    return out;
  }

  /// Minimum and maximum achievable sums for a run of [length] distinct digits.
  static int minSum(int length) => length * (length + 1) ~/ 2;
  static int maxSum(int length) {
    int s = 0;
    for (int v = 9; v > 9 - length; v--) {
      s += v;
    }
    return s;
  }

  /// Count solutions with early termination at [limit].
  ///
  /// Branches on the most-constrained cell (fewest candidates) rather than
  /// scanning in index order, which prunes the tree enormously and is what
  /// makes uniqueness-checking cheap enough to run on every emitted puzzle.
  static int countSolutions(KakuroPuzzle p, {int limit = 2}) {
    final grid = _seededGrid(p);
    final runsOf = _runsPerCell(p);
    return _count(p, grid, runsOf, limit);
  }

  /// A blank working grid with any givens already placed.
  static List<int> _seededGrid(KakuroPuzzle p) {
    final g = List<int>.filled(p.cellCount, 0);
    for (final i in p.givens) {
      g[i] = p.solution[i];
    }
    return g;
  }

  /// Return up to [limit] distinct solutions. Used by the generator to locate
  /// a cell where solutions disagree.
  static List<List<int>> enumerateSolutions(KakuroPuzzle p, {int limit = 2}) {
    final out = <List<int>>[];
    final grid = _seededGrid(p);
    final runsOf = _runsPerCell(p);

    void rec() {
      if (out.length >= limit) return;
      int best = -1, bestCount = 10, bestMask = 0;
      for (int i = 0; i < p.cellCount; i++) {
        if (p.isBlock[i] || grid[i] != 0) continue;
        final mask = _candidateMask(p, grid, runsOf, i);
        if (mask == 0) return;
        final n = _popcount(mask);
        if (n < bestCount) {
          bestCount = n;
          best = i;
          bestMask = mask;
          if (n == 1) break;
        }
      }
      if (best == -1) {
        out.add(List.of(grid));
        return;
      }
      for (int v = 1; v <= 9; v++) {
        if (bestMask & (1 << v) == 0) continue;
        grid[best] = v;
        rec();
        grid[best] = 0;
        if (out.length >= limit) return;
      }
    }

    rec();
    return out;
  }

  static List<List<Run>> _runsPerCell(KakuroPuzzle p) {
    final out = List.generate(p.cellCount, (_) => <Run>[]);
    for (final r in p.runs) {
      for (final c in r.cells) {
        out[c].add(r);
      }
    }
    return out;
  }

  /// Candidate digits for [cell] given the partial [grid].
  static int _candidateMask(
      KakuroPuzzle p, List<int> grid, List<List<Run>> runsOf, int cell) {
    int mask = 0x3FE; // bits 1..9 set
    for (final run in runsOf[cell]) {
      int used = 0, filled = 0, placedSum = 0;
      for (final c in run.cells) {
        final v = grid[c];
        if (v != 0) {
          used |= 1 << v;
          filled++;
          placedSum += v;
        }
      }
      // No repeats inside a run.
      mask &= ~used;

      final remainingCells = run.length - filled;
      final remainingSum = run.sum - placedSum;
      if (remainingCells <= 0 || remainingSum <= 0) return 0;

      // Only digits that appear in some valid completion of this run.
      int allowed = 0;
      for (final combo in combos(remainingCells, remainingSum)) {
        if (combo & used != 0) continue; // combo reuses a placed digit
        allowed |= combo;
      }
      mask &= allowed;
      if (mask == 0) return 0;
    }
    return mask;
  }

  static int _count(KakuroPuzzle p, List<int> grid, List<List<Run>> runsOf,
      int limit) {
    int best = -1, bestCount = 10, bestMask = 0;

    for (int i = 0; i < p.cellCount; i++) {
      if (p.isBlock[i] || grid[i] != 0) continue;
      final mask = _candidateMask(p, grid, runsOf, i);
      if (mask == 0) return 0;
      final n = _popcount(mask);
      if (n < bestCount) {
        bestCount = n;
        best = i;
        bestMask = mask;
        if (n == 1) break;
      }
    }

    if (best == -1) return 1; // every entry filled

    int total = 0;
    for (int v = 1; v <= 9; v++) {
      if (bestMask & (1 << v) == 0) continue;
      grid[best] = v;
      total += _count(p, grid, runsOf, limit);
      grid[best] = 0;
      if (total >= limit) return total;
    }
    return total;
  }

  static int _popcount(int x) {
    int n = 0;
    while (x != 0) {
      x &= x - 1;
      n++;
    }
    return n;
  }

  /// Solve, returning the first solution found, or null.
  static List<int>? solve(KakuroPuzzle p) {
    final grid = _seededGrid(p);
    final runsOf = _runsPerCell(p);
    return _solve(p, grid, runsOf) ? grid : null;
  }

  static bool _solve(
      KakuroPuzzle p, List<int> grid, List<List<Run>> runsOf) {
    int best = -1, bestCount = 10, bestMask = 0;
    for (int i = 0; i < p.cellCount; i++) {
      if (p.isBlock[i] || grid[i] != 0) continue;
      final mask = _candidateMask(p, grid, runsOf, i);
      if (mask == 0) return false;
      final n = _popcount(mask);
      if (n < bestCount) {
        bestCount = n;
        best = i;
        bestMask = mask;
        if (n == 1) break;
      }
    }
    if (best == -1) return true;
    for (int v = 1; v <= 9; v++) {
      if (bestMask & (1 << v) == 0) continue;
      grid[best] = v;
      if (_solve(p, grid, runsOf)) return true;
      grid[best] = 0;
    }
    return false;
  }

  /// Validate a filled or partial grid. Returns indices that break a rule.
  static Set<int> findConflicts(KakuroPuzzle p, List<int> grid) {
    final bad = <int>{};
    for (final run in p.runs) {
      final seen = <int, int>{}; // digit -> first cell
      int sum = 0, filled = 0;
      for (final c in run.cells) {
        final v = grid[c];
        if (v == 0) continue;
        filled++;
        sum += v;
        final prev = seen[v];
        if (prev != null) {
          bad.add(prev);
          bad.add(c);
        } else {
          seen[v] = c;
        }
      }
      // Overshooting the clue is wrong even before the run is complete.
      if (sum > run.sum || (filled == run.length && sum != run.sum)) {
        bad.addAll(run.cells.where((c) => grid[c] != 0));
      }
    }
    return bad;
  }

  static bool isComplete(KakuroPuzzle p, List<int> grid) {
    for (int i = 0; i < p.cellCount; i++) {
      if (!p.isBlock[i] && grid[i] == 0) return false;
    }
    return findConflicts(p, grid).isEmpty;
  }
}
