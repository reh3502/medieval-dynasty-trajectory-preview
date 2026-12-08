# Changelog

Each release names the game version it was tested on. The GitHub release notes
are taken from the matching section below.

## 0.6.14 - 2026-12-08

Tested on Medieval Dynasty 2.7.0.5 (Steam build 26431490) with UE4SS
v3.0.1-1127-g2bfa839f, which the Bundled download includes.

- Works on 2.7.0.5 again. Collision uses the engine's own traces instead of
  reading private game data, so the mod no longer checks the game executable
  and a game update doesn't turn it off. `compat.lua` is gone; a hand-edited
  copy from an earlier version can be deleted.
- No launch options needed: extract the zip and start the game. The trajectory
  line is drawn in the world, and the target gets an orange outline that
  follows its exact shape, mane and tail included. `-fileopenlog` is now
  optional and only adds the animated thread.
- Added the Legendary Eagle Bow, Legendary Perch Crossbow and Legendary Pigeon
  Spear.
- The crosshair is hidden only while a trajectory is on screen, and comes back
  when the preview can't draw.
- Even with telemetry off, the log says when the mod loads, and names the
  weapon, ammunition or game property it didn't recognise the first time it
  can't draw.
- On a UE4SS build that lacks functions the mod needs, the log names them and
  points to the Bundled download instead of failing silently.
