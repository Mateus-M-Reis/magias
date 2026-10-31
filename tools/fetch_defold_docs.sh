#!/usr/bin/env bash
# Refresh the offline Defold documentation and generated easing data.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOURCE="$ROOT/docs/defold/source"
mkdir -p "$SOURCE"

echo "Downloading Defold documentation..."
curl -fsSL https://defold.com/llms-full.txt -o "$SOURCE/llms-full.txt"
curl -fsSL https://defold.com/llms.txt -o "$SOURCE/llms.txt"

echo "Downloading engine references..."
curl -fsSL https://raw.githubusercontent.com/defold/defold/dev/engine/engine/content/builtins/render/default.render_script -o "$SOURCE/default.render_script"
curl -fsSL https://raw.githubusercontent.com/defold/defold/dev/engine/dlib/src/dlib/easing_lookup.h -o "$SOURCE/easing_lookup.h"
curl -fsSL https://raw.githubusercontent.com/defold/defold/dev/engine/dlib/src/dlib/easing.cpp -o "$SOURCE/easing.cpp"
curl -fsSL https://raw.githubusercontent.com/defold/defold/dev/engine/dlib/scripts/gen_easing.cpp -o "$SOURCE/gen_easing.cpp"

echo "Splitting manuals, API and examples..."
python3 "$ROOT/tools/split_defold_docs.py"

echo "Regenerating magias/easing_lookup.lua..."
python3 "$ROOT/tools/gen_easing_lua.py" > "$ROOT/magias/easing_lookup.lua"

echo "Done."
