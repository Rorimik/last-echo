# Last Echo

A one-button platformer for iOS and Android where failure is progress: every
failed attempt leaves a **solid echo** where it ended. Echoes fall onto whatever
is below them. Stand on echoes, bridge spikes with them, park them on pressure
plates, or press ECHO in mid-air to drop one exactly where you want it.

> Prototype stage. World 1 (First Echoes): 15 levels. World 2 (Fading Echoes):
> 15 levels that add an echo limit per level: once it is reached, the oldest
> echo fades and anything resting on it falls. World 3 (Bounce): 15 levels with
> springs (a launch of about 5.5 tiles) and ceiling spikes; an echo resting on
> a spring switches it off. World 4 (Living Echoes): first 5 levels; echoes
> replay your moves every attempt and you can ride them (jump off at the top of
> their jump to get ~265 px instead of 114). Progress and best stars are saved
> on the device.

## Controls

| Action | Touch | Keyboard |
|---|---|---|
| Jump (hold = higher) | tap anywhere | Space / W / ↑ |
| Leave an echo here | **ECHO** button | E |
| Restart level (clears echoes) | ↺ button | R |
| Back to level select | **LEVELS** button | Esc |

The runner moves right on its own and stops against walls.

## Run it

1. Install **Godot 4.4+** (standard build, GDScript only, no .NET needed).
2. Open `project.godot` in Godot and press **F5**.

## Project layout

```
scenes/main.tscn        entry scene (just hosts game.gd)
scripts/game.gd         game loop, tick order, HUD, level select, level flow
scripts/player.gd       runner physics (coyote time, jump buffer, variable jump)
scripts/echo.gd         solid echo + replay trail of a failed attempt
scripts/level.gd        builds geometry and trigger rects from ASCII maps
scripts/level_data.gd   the levels (ASCII, 32x18 tiles of 40 px)
scripts/save_data.gd    best stars per level (user://save.cfg), unlock rule
scripts/palette.gd      colours
tests/playtest.gd       headless bot that beats every level at par
```

### Design notes

- **Fixed tick order.** Only `game.gd` has a `_physics_process`. Every tick it
  steps the player, records the position, steps the echoes, then checks the
  triggers. Nothing depends on node processing order.
- **Echo replay is playback, not re-simulation.** Each echo stores the recorded
  positions of its attempt, so the trail looks the same on every device.
- **Echo falls are resolved on the tile grid, not by physics.** `_settle_echoes()`
  drops every echo onto the highest wall, door or echo below it, lowest first,
  so stacks collapse correctly when the echo underneath fades. Only the drawing
  animates the fall.
- **Living echoes replay positions, not physics.** Each tick `Echo.advance()`
  moves a living echo to where the player was on that tick of its attempt,
  before the player steps; if the player stood on it last tick, the vertical
  part of that move is added to the player (both run right at the same speed,
  so only lifts and drops need carrying). After its path ends the echo drops to
  the same resting place a still echo would have.
- **Echoes become solid only once the player is clear of them**, so an echo at
  the spawn point can't trap or launch the player.
- **Triggers are plain `Rect2` checks** (spikes, plates, goal), not `Area2D`
  signals, so they are evaluated at a known point in the tick.

### Adding a level

Add an entry to `scripts/level_data.gd`. Legend:
`#` wall, `^` spikes, `v` ceiling spikes (hang from the tile above), `*` spring,
`S` start, `G` goal, `_` plate, `D` door (open while every plate is held). Every map must be 18 rows of 32 characters. Give each
level a unique `id` and never change it: it keys the save file. Optional
`"limit": n` allows at most n echoes at once; `"living": true` makes echoes
replay their attempt (World 4). Levels are grouped into worlds of
`WORLD_SIZE` (15) in list order; world names live in `LevelData.WORLDS`.

Reach with a full jump (computed from the player constants, confirmed by the bot):

| Obstacle | no echo | 1 echo | 2 echoes | 3 echoes |
|---|---|---|---|---|
| Wall height | 2 tiles | 3 | 4 | 5 |
| Spike strip width | 2 tiles | 3 (echo at its edge) | ~7 (bridge) | |

Springs launch the player about 222 px (clears 5 tiles, not 6) and about 200 px
forward. Ceiling spikes placed with `ceiling(row 9)` end 224 px above the floor:
normal jumps (even from one or two echoes) pass under them, spring launches do
not. Pick obstacle sizes from these numbers so that par is forced by geometry.

## Tests

```bash
godot --headless --path . -s res://tests/playtest.gd
```

The bot plays every level with real physics and exits non-zero if a level
can't be solved at par. Add a plan to `PLANS` for each new level.

## Exporting to phones

1. Godot → *Editor → Manage Export Templates* → download the templates.
2. **Android:** set up the Android SDK and a debug keystore in *Editor Settings
   → Export → Android*, then *Project → Export → Add… → Android*.
3. **iOS:** needs a Mac with Xcode and an Apple Developer team ID.
   *Project → Export → Add… → iOS* produces an Xcode project you build there
   (or use a cloud macOS CI such as Codemagic).
