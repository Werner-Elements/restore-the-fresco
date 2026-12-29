# Restore the Fresco

An incremental game about restoring fresco ceilings, from a village chapel to the Sistine Chapel.
Scrub away centuries of grime, upgrade your tools and scaffold, fix what you break, and seal each
section before the evening bell. By Werner Elements, LLC.

- **Design doc:** [Restore the Fresco — Game Design (Draft)](https://claude.ai/artifact/4ePhRo2uX4kwT8CaSEgHRH)
- **Balance sheet:** [Restore the Fresco — Balance Sheet](https://claude.ai/artifact/Cw5XCesMczGJwMvt3G7Acw)

## Getting started

1. Install **Godot 4.7.2, Standard** (not .NET). Move to 4.8 once it's a stable release; back up first.
2. Install **Git LFS** once on your Mac: `brew install git-lfs`, then `git lfs install`.
   GitHub Desktop handles LFS for you after that.
3. Clone this repository and open `project.godot` in Godot.
4. Press Play. The placeholder screen shows the village chapel's bell timer counting down;
   Space pauses it, the way every in-game menu will.

## Project settings already decided

| Setting | Value | Why |
|---|---|---|
| Renderer | Mobile | Runs on Mac, Windows and phones with one look |
| Orientation | Landscape | Suits a wide vault |
| Base resolution | 1920 × 1080, stretch mode `canvas_items`, aspect `expand` | Scales to any screen |
| Save folder | `Werner Elements/Restore the Fresco` in the user data folder | Keeps saves under the studio name |
| Units | 1 unit = 1 meter, in Blender and Godot | Rooms import at real size |

## Folders

| Folder | What goes in it |
|---|---|
| `assets/frescoes/` | Your fresco paintings, one per location, at each ceiling's unrolled proportions |
| `assets/models/locations/` | Exported `.glb` rooms from Blender |
| `assets/models/tools/`, `assets/models/characters/` | Tool and restorer models |
| `assets/textures/` | Plaster, wood, stone and other surface textures |
| `assets/audio/music/` | Music stems, one folder per location (see below) |
| `assets/audio/sfx/` | Tool sounds, cracks, repairs, bells and chimes |
| `assets/ui/`, `assets/fonts/` | Interface art and fonts |
| `scenes/` | Godot scenes: `locations/`, `ui/`, `characters/` |
| `scripts/core/` | Rules that don't depend on a scene: balance numbers, save data, grading |
| `scripts/gameplay/` | Things that run during a job, like the bell timer |
| `scripts/ui/` | Screens and menus |
| `data/balance.json` | Every tuning number, copied from the balance sheet |
| `tests/` | Automated checks of the numbers and rules |
| `docs/` | Notes that belong with the code |

## What's built so far

- **`Balance`** (autoload, `scripts/core/balance.gd`): reads `data/balance.json` and uses the same formulas
  as the balance sheet: tool and scaffold prices, tool speed and break rates, bell lengths, ranks,
  and the time and cost estimates for each location.
- **`GameState`** (autoload, `scripts/core/game_state.gd`): the player's restorer, background, Reputation,
  best seals per location, skills and collectibles. Handles rank, skill points (one per new seal),
  replays that pay only for new seals, the demo lock and three save slots.
- **`BellTimer`** (`scripts/gameplay/bell_timer.gd`): the evening Mass countdown with its one-minute warning,
  ten-second candles, and a day that gets 10% shorter each time down to half the first. Has a `paused`
  flag for menus.
- **`Grading`** (`scripts/core/grading.gd`): turns restored share, lost pieces and time into 1–5 wax seals.
  First-pass weights.
- **`scenes/main.tscn`**: a placeholder start screen that proves everything above runs.

## The chapel prototype

Press **Start the chapel prototype** on the title screen. Placeholder art and text throughout:
the fresco is a geometric stand-in drawn in code (`scripts/prototype/placeholder_art.gd`), to be
replaced with your painting.

| Control | What it does |
|---|---|
| Hold left mouse button (or a finger) | Scrub with the selected tool |
| 1, 2, 3 or click the tool belt | Dust brush, soot sponge, varnish swab |
| B | Shop: buy the next tool level (the chapel stops at level 3). Pauses the bell |
| S | Seal every bare section |
| Esc | Pause |
| Mouse wheel or up/down arrows | Move along the chapel |
| Click a section on the map | Look straight up at that section |
| F1 | Test speed (10x), to try the bell and sealing quickly (editor only; off in release exports) |

What it shows: the vault at the design doc's size (5 × 6 m, 8 sections), the three layers coming
off in order, pay per cm² from the balance data, the shop, the bell bringing soot back to unsealed
sections, sealing, and a graded finish. Not in it yet: scaffold, breaks and repairs, helpers,
collectibles, sound.

## Where the numbers live

The balance sheet is the source of truth. When you change a number there, copy it into
`data/balance.json`, then run the tests. They check the game's estimates against the sheet's results:

```
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd
```

Every line should read `ok`, ending with `0 failed`. If you deliberately change the balance,
update the expected values in `tests/run_tests.gd` to the sheet's new results.

## Art and audio

- **Blender:** Metric, Unit Scale 1.0, apply scale before export, export glTF 2.0 (`.glb`). Room sizes for
  every location are in the design doc under "Room sizes for Blender". Keep working `.blend` files
  outside the repository, or commit them (they go through LFS).
- **Frescoes:** paint flat at the ceiling's unrolled proportions; 4096 px for desktop, 2048 for phones.
- **Music:** one GarageBand project per location, kept out of the repository. Export each layer as its
  own file, same length and start point, then convert to `.ogg`. Name them so they sort in order:
  `assets/audio/music/village_chapel/village_chapel_1_pad.ogg`, `..._2_guitar.ogg`, and so on.

## Git habits

- Commit at the end of every work session with a one-line note on what changed.
- Try risky changes on a branch, so `main` always runs.
- Large files (`.png`, `.blend`, `.glb`, `.wav`, `.ogg` and more) go through Git LFS automatically;
  see `.gitattributes`.

## AI and Steam's disclosure

All art, music, sound and in-game text that ships are made by Werner. AI helps with code, planning,
balancing and suggestions only, which Steam's AI disclosure doesn't require you to declare.
Keep it that way so the store page needs no AI disclosure.
