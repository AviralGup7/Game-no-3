/// Onboarding. Shown once on first run, reachable any time from the toolbar.
///
/// Kakuro needs this far more than sudoku: most people have never seen one,
/// and the split-diagonal clue cell is genuinely unintuitive until explained.
library;

import 'package:flutter/material.dart';
import '../services/settings.dart';

class HowToPlayScreen extends StatelessWidget {
  final Settings settings;
  const HowToPlayScreen({super.key, required this.settings});

  @override
  Widget build(BuildContext context) {
    final fs = settings.fontScale;
    final scheme = Theme.of(context).colorScheme;

    Widget step(String icon, String title, String body) => Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(icon, style: TextStyle(fontSize: 28 * fs)),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                            fontSize: 18.5 * fs, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(body,
                        style: TextStyle(fontSize: 16.5 * fs, height: 1.45)),
                  ],
                ),
              ),
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('How to play')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
          children: [
            Text('Kakuro is a crossword with numbers',
                style:
                    TextStyle(fontSize: 21 * fs, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Text(
              'Instead of words, you fill in digits 1 to 9 that add up to the '
              'given totals.',
              style: TextStyle(fontSize: 17 * fs, height: 1.45),
            ),
            const SizedBox(height: 22),
            step('◤', 'The dark squares hold the totals',
                'A dark square is split by a diagonal line. The number in the '
                'TOP-RIGHT is the total for the row running to the RIGHT. The '
                'number in the BOTTOM-LEFT is the total for the column running '
                'DOWN.'),
            step('➕', 'Each run must add up exactly',
                'Fill the white squares so every run adds up to its total.'),
            step('🚫', 'No repeats inside one run',
                'A run cannot use the same digit twice. Different runs may '
                'reuse digits freely.'),
            const Divider(height: 32),
            Text('Helpful things',
                style:
                    TextStyle(fontSize: 21 * fs, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            step('💡', 'Combination helper',
                'Tap a square and the app lists every set of digits that can '
                'make its totals. This is exactly what experienced players work '
                'out on paper.'),
            step('✏️', 'Notes',
                'Turn on Notes to pencil in small maybe-numbers, then turn it '
                'off to enter a real answer.'),
            step('↩️', 'Undo',
                'Undo steps back as far as you like.'),
            step('🕒', 'No time limit',
                'There is no countdown and nothing to lose. The clock is only '
                'there if you want it.'),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: scheme.secondaryContainer.withValues(alpha: .5),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                'Good first move: look for a short run with an extreme total. '
                '3 in two squares can only be 1+2. 17 in two squares can only '
                'be 8+9.',
                style: TextStyle(fontSize: 16 * fs, height: 1.45),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 68,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child:
                    Text('Start playing', style: TextStyle(fontSize: 20 * fs)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
