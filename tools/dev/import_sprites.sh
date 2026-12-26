#!/usr/bin/env bash
# Imports new sprites and turns their mipmaps on, like the other sprites have (they flicker when zoomed out otherwise).
cd "$(dirname "$0")/../.." || exit 1
imp() { timeout 300 godot --headless --path . --import 2>&1 | grep -E "SCRIPT|Parse" -A2; }
imp; N=0
while IFS= read -r f; do
  grep -q "mipmaps/generate=false" "$f" && { sed -i 's/mipmaps\/generate=false/mipmaps\/generate=true/' "$f"; N=$((N+1)); }
done < <(git ls-files -o --exclude-standard -- 'assets/sprites/**/*.png.import')
[ $N -gt 0 ] && imp
echo "$N new sprites changed"
