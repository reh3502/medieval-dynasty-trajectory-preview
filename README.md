# Medieval Dynasty Trajectory Preview

Shows where your arrow, bolt or spear will fly, and outlines the first thing it
will hit.

Tested on Medieval Dynasty **2.7.0.5** (Steam).

## Install

1. Download a ZIP from the
   [Releases page](https://github.com/reh3502/medieval-dynasty-trajectory-preview/releases)
   (not the green Code button):
   - **First mod?** Get `TrajectoryPreview-<version>-Bundled.zip`.
   - **Already have UE4SS mods?** Get `TrajectoryPreview-<version>.zip`.
2. In Steam, right-click Medieval Dynasty → Manage → Browse local files.
3. Extract the ZIP into that folder. If asked, merge folders and replace files.
4. Check that this file exists:
   `Medieval_Dynasty/Binaries/Win64/ue4ss/Mods/TrajectoryPreview/enabled.txt`.
   If it's inside an extra folder named after the ZIP, move that folder's
   `Medieval_Dynasty` folder up one level.
5. Start the game and equip a bow, crossbow or spear with ammo.

No launch options needed.

**Steam Deck / Linux:** add this to the game's launch options:
`WINEDLLOVERRIDES="dwmapi=n,b" %command%`

**Update:** extract the new ZIP over the old one.

## Use

- **Ctrl+Shift+F6** turns the preview on and off.
- It hides in menus and while reloading.

Works with:

- **Bows:** Bow, Longbow, Recurve Bow, The Silencing Wind, Legendary Eagle Bow.
- **Crossbows:** wooden, iron, Legendary Perch Crossbow.
- **Spears:** wooden, stone, copper, bronze, iron, fishing spear, Legendary
  Pigeon Spear.
- **Ammo:** normal and poisoned arrows and bolts, Arrows of Randomness.

## Not working?

Open `Medieval_Dynasty/Binaries/Win64/ue4ss/UE4SS.log` and search for
`TrajectoryPreview`.

- **No line at all:** the mod didn't load. Check step 4 above, and the launch
  option on Steam Deck / Linux.
- **"cannot start":** your UE4SS is too old. Use the Bundled ZIP.
- **"Loaded", but nothing shows:** the next `TrajectoryPreview` line names what
  it didn't recognise. Post that line in the Nexus thread.
- **Windows says `VCRUNTIME140` or `MSVCP140` is missing:** install the
  [Microsoft Visual C++ runtime](https://aka.ms/vs/17/release/vc_redist.x64.exe).

## Uninstall

Delete:

- `Medieval_Dynasty/Binaries/Win64/ue4ss/Mods/TrajectoryPreview`
- `Medieval_Dynasty/Content/Paks/MDTrajectoryThread_P.pak`
- `Medieval_Dynasty/Content/Paks/MDTrajectoryOutline_P.pak`

If this was your only UE4SS mod, also delete `Binaries/Win64/dwmapi.dll` and
the `Binaries/Win64/ue4ss` folder.

## Optional

- **Animated line:** add `-fileopenlog` to the launch options. That's a
  diagnostic flag, and it also turns off the game's pak signature check.
- **Settings** are in `Mods/TrajectoryPreview/Scripts/config.lua`:
  `world_renderer=false` draws the line on screen instead of in the world, and
  `telemetry=true` writes detailed logs.

## Development

```sh
python -m pip install -r requirements-dev.txt
python tooling/test-mod.py
python tooling/test-analyzer.py
python tooling/test-package.py
python tooling/package-mod.py --all
```

- `python tooling/test-mod.py --list` lists the tests. Pass names to run some.
- Tests run each Lua file in its own runtime with mocked engine calls.
- `tooling/outline-material` has the outline shader for Unreal Editor 4.27. CI
  packages the checked-in paks and doesn't rebuild them.
- `vendor/ue4ss` holds the pinned UE4SS runtime and its licenses. Packaging
  checks its checksums.
- To release: add a section to `CHANGELOG.md`, bump `VERSION`, and push a tag
  like `v0.6.14`. CI publishes the release with both ZIPs and that changelog
  section as notes.
