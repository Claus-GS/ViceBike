# Contributing to Vice Wheelie

Ride it and say how it feels: [open an issue](../../issues/new/choose) with the bike (`ViceHook.log` names each one
as you get on: `Vice Wheelie: sanchez, motorbike (by name)`), your runner and ViceHook version, your pad, and the
`Vice Wheelie` and `ViceWheelie.asi` lines from `ViceHook.log`. For a wheelie or a hop that feels wrong, turn on
**Record rides (for tuning)** in the menu, ride it, and attach `bikelog-<model>.csv` from `scripts\vice-wheelie`:
every number the mod is tuned by came from such a file.

Pull requests are welcome. `mod/main.lua` is the whole mod and `mod/config.lua` its settings; `tests/` rides it
offline on `tests/support/bikesim.lua`. `plugin/ViceWheelie.cpp` is the plugin and `plugin/test/hook_test.cpp` its
test. Add or change a test for what you change and keep `scripts/build.sh` passing (Lua 5.4, luacheck, g++,
MinGW-w64, zip). `docs/HOW-IT-WORKS.md` says why things are done the way they are.

Two rules the mod keeps: it sets no speed, rotation or angular velocity (only impulses), and it stands alone: it
needs no other mod and talks to none.

The version is in `mod/manifest.ini`, `mod/main.lua`, `plugin/version.h`, `mod/README.md` and `CHANGELOG.md` (the
build checks they agree). The **Release** workflow (or a `v<version>` tag) builds, tests and publishes the zip.
