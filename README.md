# Large Print Kakuro

An offline, large-print, no-timer Kakuro built for older adults.
Accessibility is the product, not a settings screen.

**Status:** builds and ships. Release APK and Play AAB both verified building
from this repo. Not yet run on a physical device.

| Artifact | Size | Verified |
|---|---|---|
| `app-release.apk` (arm64, R8) | 18.7 MB | ✅ builds |
| `app-release.aab` (Play) | 45.1 MB | ✅ builds |

Toolchain: Flutter 3.35.7 · JDK 21 · SDK 36 / build-tools 35.0.0.
See [RELEASE.md](RELEASE.md).

---

## Audio

Eight sound effects and three background-music tracks, all **CC0** (Kenney
*Interface Sounds*, MintoDog *Cozy Puzzle*). Full provenance in
[`ATTRIBUTION.md`](ATTRIBUTION.md); `tool/verify_assets.sh` checks in CI that
every path referenced in Dart exists, decodes, is long enough to be audible,
is declared in `pubspec.yaml`, and is attributed.

Background music **defaults to OFF** — audio that starts unasked is an
uninstall trigger for this audience. Sound effects default on, mono and quiet.
A wrong entry plays a soft click, never a buzzer. If the audio plugin is
unavailable the app runs silently rather than crashing.

## Why Kakuro

Game #3 in a portfolio strategy, scoring 75.5 on the opportunity model. The
market read: Kakuro has **proven demand** — "Real Kakuro" shows 37k ratings at
4.77★ — but the competition is a single dominant indie rather than a funded
studio. That is a winnable niche, unlike match-3 or block-puzzle.

| Typical Kakuro app | This app |
|---|---|
| Small numerals, dense grids | Opens at 115%; 85–160% slider with live preview |
| Countdown timers | **No countdown ever** — elapsed clock only |
| Ads mid-puzzle | Interstitials only *after* a win, 1-in-3 with a 150 s floor |
| Assumes you know Kakuro | Onboarding explains the split-diagonal clue cell |
| "Work out the combos yourself" | **Built-in combination helper** |
| Colour-only error marking | Colour **+** underline **+** shake |

The combination helper matters most. Listing which digit sets make a total is
exactly what experienced players do on paper; hiding it doesn't add challenge,
it just gatekeeps beginners.

---

## Correctness

The non-negotiable invariant: **every generated puzzle has exactly one
solution.** A player who satisfies every visible clue and is still told they're
wrong concludes the app is broken.

Getting there was harder than sudoku, and the diagnostics are worth recording:

1. **Random block placement is hopeless.** It strands single entry cells, and a
   length-1 run is both a giveaway and a layout bug. Measured: **60/60 random
   layouts rejected.** Fixed by building layouts *valid by construction* — a
   cell only becomes a block if every affected run stays empty or ≥2 cells.

2. **Even with good layouts, uniqueness was still zero.** Block ratio was not
   the lever: sweeping 0.30 → 0.58 across three grid sizes gave ~0 unique
   puzzles either way.

3. **Root cause**, found by enumerating and diffing two solutions of the same
   board: the differing cells form a **closed swap cycle** where values rotate
   while every run sum stays identical. That is structural to Kakuro — 200
   different fillings of one layout produced *zero* unique puzzles, best case 2.

   The fix is the standard one: pre-fill a few cells. The generator adds the
   fewest givens that collapse the ambiguity, always choosing a cell where two
   solutions actually **disagree**, so every given does real work.

**Result:** 240/240 puzzles unique across all difficulties, 0 failures, 22 ms
worst case, ~5 givens on average.

### Test coverage — 38 tests

| Suite | What it proves |
|---|---|
| `engine_test.dart` (18) | Unique solutions; solver agrees with stored solution; no run outside 2–9; every entry cell has both an across and down run; combination table matches classic Kakuro facts (3-in-2 = 1+2, 17-in-2 = 8+9) |
| `app_test.dart` (20) | Accessibility defaults; streak logic; undo restores pencil notes; save/resume round-trip; corrupt save fails safe; 56 dp touch targets; **90-day daily sweep** |

```bash
flutter analyze   # clean
flutter test      # 38 tests
```

---

## Architecture

```
lib/
  engine/kakuro_engine.dart   solver, combination table, conflict detection
  engine/generator.dart       layout, filling, uniqueness enforcement
  models/game_state.dart      entries, notes, undo, save/resume
  services/                   daily puzzle, settings, progress, ads, IAP
  widgets/                    CustomPainter board, theme
  screens/                    home, game, settings, how-to-play
tool/
  generate_icons.py           deterministic branding
  make_keystore.sh            one-time signing setup
```

The engine has **no Flutter dependency**, so it unit-tests on a bare Dart VM.
The daily puzzle hashes the calendar date into a seed — same board worldwide,
zero server, fully offline.

---

## Branding is generated, not sourced

`tool/generate_icons.py` deterministically produces 15 icon files plus both
Play graphics — a 2×2 Kakuro fragment with a `16\` clue cell over entries 7 and
9 (a real Kakuro fact). No AI assets, no licence to track. CI fails on drift.

---

## Before shipping

- [ ] Replace AdMob **test** IDs (manifest + `lib/services/ads.dart`)
- [ ] Run `./tool/make_keystore.sh`, back up the keystore
- [ ] Create the `remove_ads` IAP product in Play Console
- [ ] Test on a real device — **and with an actual older adult**

Do **not** claim cognitive or medical benefits; Lumosity paid a $2M FTC
settlement for exactly that.

## Licence

MIT — see `LICENSE`.
