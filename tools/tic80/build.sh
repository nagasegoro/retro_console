#!/bin/bash
# retro_console: rebuild the patched TIC-80 web player (web/tic80.js + web/tic80lua.wasm).
#
# Needs on PATH: git, python3, the Emscripten SDK (emcmake / emcc; tested with emsdk 7.0.3), cmake (>= 3.20), ninja.
#   git clone https://github.com/emscripten-core/emsdk && cd emsdk && ./emsdk install latest && ./emsdk activate latest && source ./emsdk_env.sh
#   pip install cmake ninja
# Usage:  bash tools/tic80/build.sh [work dir]      (default work dir: work/tic80_build, ignored by git)
#
# What it does: clones TIC-80 v1.4.1 (MIT), fetches only the third-party sources a Lua-only web build needs, applies
# tic80-v1.4.1-kana8.patch, builds the same configuration as TIC-80's own "per-language player" (Lua, with the editors),
# and copies the result into web/. The same files serve the work terminals (editor) and the handheld (player).
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
WORK="${1:-$ROOT/work/tic80_build}"
TAG=v1.4.1

command -v emcmake >/dev/null || { echo "emcmake not found: activate the Emscripten SDK first (source emsdk_env.sh)" >&2; exit 1; }

mkdir -p "$WORK"
cd "$WORK"
[ -d TIC-80 ] || git clone --depth 1 --branch "$TAG" https://github.com/nesbox/TIC-80.git
cd TIC-80
git submodule update --init --depth 1 --jobs 4 vendor/argparse vendor/blip-buf vendor/clay vendor/giflib vendor/jsmn vendor/libpng vendor/lua vendor/sokol vendor/zip vendor/zlib

if [ ! -f src/kana8.h ]; then
  git apply --whitespace=nowarn "$HERE/tic80-v1.4.1-kana8.patch"
fi

# the same flags as TIC-80's CI step "Build per-language players", with only Lua switched on
flags=(-DBUILD_WITH_ALL=OFF)
for l in lua ruby js moon yue fennel scheme squirrel wren wasm janet python miniscript gravity; do
  up=$(echo "$l" | tr '[:lower:]' '[:upper:]')
  if [ "$l" = lua ]; then flags+=("-DBUILD_WITH_$up=ON"); else flags+=("-DBUILD_WITH_$up=OFF"); fi
done

mkdir -p "$WORK/build"
cd "$WORK/build"
emcmake cmake -G Ninja -DBUILD_TOUCH_INPUT=ON -DCMAKE_BUILD_TYPE=Release -DBUILD_EDITORS=ON "${flags[@]}" -DTIC80_TARGET=tic80lua "$WORK/TIC-80"
cmake --build . --parallel

# the loader is renamed to the name the page loads; the wasm keeps the name the loader asks for
cp bin/tic80lua.js "$ROOT/web/tic80.js"
cp bin/tic80lua.wasm "$ROOT/web/tic80lua.wasm"
ls -la "$ROOT/web/tic80.js" "$ROOT/web/tic80lua.wasm"
