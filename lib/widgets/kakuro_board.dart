/// The Kakuro board, custom-painted.
///
/// CustomPainter rather than N widgets: the whole board is one repaint, which
/// matters on the low-end hardware this audience often uses.
///
/// The hard part of kakuro rendering is the CLUE CELL: a dark square split by
/// a diagonal, with the down-clue in the lower-left triangle and the across-
/// clue in the upper-right. Both numbers must stay legible at large text
/// scales inside half a cell, which is why clue text is capped independently
/// of the player's font scale.
library;

import 'package:flutter/material.dart';
import '../models/game_state.dart';
import 'app_theme.dart';

class KakuroBoard extends StatelessWidget {
  final GameState game;
  final double fontScale;
  final bool highContrast;
  final bool highlightRun;
  final bool showMistakes;
  final int? hintIndex;
  final ValueChanged<int> onTapCell;

  const KakuroBoard({
    super.key,
    required this.game,
    required this.fontScale,
    required this.highContrast,
    required this.highlightRun,
    required this.showMistakes,
    required this.onTapCell,
    this.hintIndex,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final n = game.puzzle.size;
    return LayoutBuilder(
      builder: (context, c) {
        final side = c.biggest.shortestSide;
        return Center(
          child: SizedBox(
            width: side,
            height: side,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) {
                final cell = side / n;
                final col = (d.localPosition.dx / cell).floor().clamp(0, n - 1);
                final row = (d.localPosition.dy / cell).floor().clamp(0, n - 1);
                onTapCell(row * n + col);
              },
              child: CustomPaint(
                painter: _BoardPainter(
                  game: game,
                  scheme: scheme,
                  fontScale: fontScale,
                  highContrast: highContrast,
                  highlightRun: highlightRun,
                  showMistakes: showMistakes,
                  hintIndex: hintIndex,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BoardPainter extends CustomPainter {
  final GameState game;
  final ColorScheme scheme;
  final double fontScale;
  final bool highContrast;
  final bool highlightRun;
  final bool showMistakes;
  final int? hintIndex;

  _BoardPainter({
    required this.game,
    required this.scheme,
    required this.fontScale,
    required this.highContrast,
    required this.highlightRun,
    required this.showMistakes,
    this.hintIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final p = game.puzzle;
    final n = p.size;
    final cell = size.width / n;
    final sel = game.selected;

    // Cells sharing a run with the selection.
    final runCells = <int>{};
    if (sel >= 0 && highlightRun && !p.isBlock[sel]) {
      for (final r in game.runsAt(sel)) {
        runCells.addAll(r.cells);
      }
    }
    final wrong = showMistakes ? game.wrongCells : const <int>{};

    canvas.drawRect(Offset.zero & size, Paint()..color = scheme.surface);

    for (int i = 0; i < p.cellCount; i++) {
      final r = i ~/ n, c = i % n;
      final rect = Rect.fromLTWH(c * cell, r * cell, cell, cell);

      if (p.isBlock[i]) {
        _paintBlock(canvas, rect, i, cell);
        continue;
      }

      // Entry cell fill
      Color? fill;
      if (runCells.contains(i)) fill = AppTheme.runFill(scheme);
      if (i == sel) fill = AppTheme.selectedFill(scheme);
      if (i == hintIndex) fill = AppTheme.hintFill(scheme);
      if (fill != null) canvas.drawRect(rect, Paint()..color = fill);

      final v = game.entries[i];
      if (v != 0) {
        final given = p.isGiven(i);
        final isWrong = wrong.contains(i);
        final colour = isWrong
            ? AppTheme.wrongText(scheme)
            : given
                ? AppTheme.givenText(scheme)
                : AppTheme.enteredText(scheme);
        _text(canvas, '$v', rect.center, cell * 0.58 * fontScale, colour,
            given ? FontWeight.w800 : FontWeight.w600);
        if (isWrong) {
          // Underline as well as colour: never signal an error by colour alone.
          final w = cell * 0.34;
          canvas.drawLine(
            Offset(rect.center.dx - w / 2, rect.center.dy + cell * 0.29),
            Offset(rect.center.dx + w / 2, rect.center.dy + cell * 0.29),
            Paint()
              ..color = AppTheme.wrongText(scheme)
              ..strokeWidth = 2.5,
          );
        }
      } else if (game.notes[i].isNotEmpty) {
        for (final note in game.notes[i]) {
          final nr = (note - 1) ~/ 3, nc = (note - 1) % 3;
          final np = Offset(
            c * cell + cell * (0.20 + nc * 0.30),
            r * cell + cell * (0.20 + nr * 0.30),
          );
          _text(canvas, '$note', np, cell * 0.20 * fontScale,
              scheme.onSurface.withValues(alpha: .60), FontWeight.w600);
        }
      }
    }

    // Grid lines last so they sit above every fill.
    final line = Paint()
      ..color = highContrast
          ? scheme.outline
          : scheme.onSurface.withValues(alpha: .55)
      ..strokeWidth = highContrast ? 2.0 : 1.2
      ..style = PaintingStyle.stroke;
    for (int i = 0; i <= n; i++) {
      final o = i * cell;
      canvas.drawLine(Offset(o, 0), Offset(o, size.height), line);
      canvas.drawLine(Offset(0, o), Offset(size.width, o), line);
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = scheme.onSurface
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke,
    );
  }

  /// A block cell: solid dark, plus a split diagonal when it carries clues.
  void _paintBlock(Canvas canvas, Rect rect, int i, double cell) {
    final p = game.puzzle;
    canvas.drawRect(rect, Paint()..color = AppTheme.blockFill(scheme));

    final across = p.acrossClue[i];
    final down = p.downClue[i];
    if (across == 0 && down == 0) return;

    // Diagonal from top-left to bottom-right separates the two clues.
    canvas.drawLine(
      rect.topLeft,
      rect.bottomRight,
      Paint()
        ..color = AppTheme.clueText(scheme).withValues(alpha: .75)
        ..strokeWidth = 1.4,
    );

    // Clue text is capped independently of the player's font scale: two
    // numbers must fit inside half a cell no matter how large body text is.
    final clueSize = cell * 0.30 * fontScale.clamp(0.85, 1.25);

    if (down != 0) {
      // Lower-left triangle.
      _text(canvas, '$down',
          Offset(rect.left + cell * 0.28, rect.top + cell * 0.70),
          clueSize, AppTheme.clueText(scheme), FontWeight.w700);
    }
    if (across != 0) {
      // Upper-right triangle.
      _text(canvas, '$across',
          Offset(rect.left + cell * 0.72, rect.top + cell * 0.30),
          clueSize, AppTheme.clueText(scheme), FontWeight.w700);
    }
  }

  void _text(Canvas canvas, String s, Offset centre, double size, Color colour,
      FontWeight weight) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontSize: size,
          color: colour,
          fontWeight: weight,
          height: 1.0,
          // Tabular figures stop digits jittering as the grid fills.
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(centre.dx - tp.width / 2, centre.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _BoardPainter old) => true;
}
