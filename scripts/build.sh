#!/usr/bin/env bash
# Builds Vice Bike's release zip. Linux, WSL or MSYS2; CI runs the same script.
#
#   scripts/build.sh            lint, test, build ViceBike.asi, make dist/ViceBike-<version>.zip
#   scripts/build.sh --no-lint  without luacheck
#
# Needs: lua5.4 (or lua 5.4 as `lua`), a MinGW-w64 cross compiler (x86_64-w64-mingw32-g++ and -windres), a native
# g++ for the hook test, zip, and luacheck unless --no-lint.
set -euo pipefail
cd "$(dirname "$0")/.."

LINT=1
for a in "$@"; do
  case "$a" in
    --no-lint) LINT=0 ;;
    *) echo "unknown option: $a" >&2; exit 2 ;;
  esac
done

LUA=$(command -v lua5.4 || command -v lua || true)
[ -n "$LUA" ] || { echo "no lua 5.4 found" >&2; exit 1; }
"$LUA" -v 2>&1 | grep -q "Lua 5.4" || { echo "$LUA isn't Lua 5.4" >&2; exit 1; }
CXX=${CXX:-x86_64-w64-mingw32-g++}
WINDRES=${WINDRES:-x86_64-w64-mingw32-windres}

# ---- one version everywhere
VERSION=$(sed -n 's/^version *= *\([0-9.]*\).*/\1/p' mod/manifest.ini)
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "mod/manifest.ini: no version" >&2; exit 1; }
grep -q "^local VERSION = \"$VERSION\"" mod/main.lua || { echo "mod/main.lua's VERSION isn't $VERSION" >&2; exit 1; }
IFS=. read -r MAJ MIN PAT <<< "$VERSION"
grep -q "#define MG_VERSION_MAJOR $MAJ$" plugin/version.h && grep -q "#define MG_VERSION_MINOR $MIN$" plugin/version.h &&
  grep -q "#define MG_VERSION_PATCH $PAT$" plugin/version.h || { echo "plugin/version.h isn't $VERSION" >&2; exit 1; }
grep -q "^## $VERSION" CHANGELOG.md || { echo "CHANGELOG.md has no '## $VERSION' section" >&2; exit 1; }
grep -q "^# Vice Bike $VERSION" mod/README.md || { echo "mod/README.md isn't for $VERSION" >&2; exit 1; }
echo "== Vice Bike $VERSION"

if [ "$LINT" = 1 ]; then
  echo "== luacheck"
  luacheck . --no-color --quiet
fi
echo "== Lua tests"
"$LUA" tools/test.lua | tail -n 1  # pipefail: a failed test stops the build
echo "== plugin hook test"
mkdir -p build
g++ -std=c++17 -O2 -Wall -Wextra -Wno-unused-function -I plugin/test plugin/test/hook_test.cpp -o build/hook_test
build/hook_test | tail -n 1

# ---- the plugin
echo "== ViceBike.asi"
"$WINDRES" -I plugin plugin/ViceBike.rc -O coff -o build/ViceBike.res.o
"$CXX" -std=c++17 -O2 -Wall -Wextra -Wpedantic -Werror -shared -static -static-libgcc -static-libstdc++ -s \
  -o build/ViceBike.asi plugin/ViceBike.cpp build/ViceBike.res.o \
  -Wl,--no-insert-timestamp,--exclude-all-symbols
imports=$(x86_64-w64-mingw32-objdump -p build/ViceBike.asi | sed -n 's/^\tDLL Name: //p' | sort | tr '\n' ' ')
[ "$imports" = "KERNEL32.dll msvcrt.dll " ] || { echo "unexpected imports: $imports" >&2; exit 1; }

# ---- the zip: a ViceHook mod package (docs/PACKAGE.md in ViceHook): `install.bat -Mod <zip>` installs it, and
# by hand asi/ViceBike.asi and scripts/vice-bike/ go into the mods folder (the one with ViceHook.dll).
echo "== zip"
STAGE=build/stage
rm -rf "$STAGE" && mkdir -p "$STAGE/asi" "$STAGE/scripts/vice-bike"
cat > "$STAGE/vicemod.json" <<JSON
{
  "id": "vice-bike",
  "name": "Vice Bike",
  "version": "$VERSION",
  "author": "Claus",
  "game_build": "1.0.2.1",
  "needs": { "vicehook": "0.24.0" }
}
JSON
cp build/ViceBike.asi "$STAGE/asi/"
cp mod/main.lua mod/config.lua mod/manifest.ini mod/README.md LICENSE NOTICE.md "$STAGE/scripts/vice-bike/"
find "$STAGE" -exec touch -h -d "@${SOURCE_DATE_EPOCH:-1797724800}" {} +
mkdir -p dist
ZIP="dist/ViceBike-$VERSION.zip"
rm -f "$ZIP" "$ZIP.sha256"
(cd "$STAGE" && find . -type f | sed 's|^\./||' | LC_ALL=C sort | zip -X -q -@ "../../$ZIP")
bad=$(unzip -Z1 "$ZIP" | grep -Ev '^(vicemod\.json|asi/[^/]+\.(asi|dll)|scripts/vice-bike/.+)$' || true)
[ -z "$bad" ] || { echo "not allowed in a package: $bad" >&2; exit 1; }
unzip -Z1 "$ZIP" | grep -qx 'scripts/vice-bike/main.lua' || { echo "the package has no main.lua" >&2; exit 1; }
(cd dist && sha256sum "ViceBike-$VERSION.zip" > "ViceBike-$VERSION.zip.sha256")
unzip -l "$ZIP"
cat "$ZIP.sha256"
