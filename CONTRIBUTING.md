# Contributing to Vice Bike

Ride it and say how it feels: [open an issue](../../issues/new/choose) with the bike (ViceHook.log names each one:
`Vice Bike: akuma, motorbike, 6 gears, ...`), your runner and ViceHook version, your pad, and the `Vice Bike` lines
from `ViceHook.log`. With `debug = true` in `config.lua` it logs what it sees and asks for ten times a second, which
is the most useful thing to attach for a wheelie or a jump that feels wrong.

Pull requests are welcome. `mod/main.lua` is the whole mod and `mod/config.lua` its settings; `tests/` runs it
offline against `tests/support/bikesim.lua`. Add or change a test for what you change and keep `scripts/build.sh`
passing. `docs/HOW-IT-WORKS.md` says why things are done the way they are.

The version is in `mod/manifest.ini`, `mod/main.lua`, `mod/README.md` and `CHANGELOG.md` (the build checks they
agree). The **Release** workflow (or a `v<version>` tag) builds, tests and publishes the zip.
