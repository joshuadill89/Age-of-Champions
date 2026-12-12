#!/usr/bin/env bash
# One-time setup for a fresh agent session: Godot 4.4.1 + virtual display for QA screenshots.
# Idempotent. Usage: tools/setup_godot.sh
set -euo pipefail
VER=4.4.1
if ! command -v godot >/dev/null 2>&1 || ! godot --version 2>/dev/null | grep -q "^$VER"; then
  mkdir -p "$HOME/godot"
  curl -sSL -o /tmp/godot.zip "https://github.com/godotengine/godot/releases/download/${VER}-stable/Godot_v${VER}-stable_linux.x86_64.zip"
  unzip -q -o /tmp/godot.zip -d /tmp
  mv -f "/tmp/Godot_v${VER}-stable_linux.x86_64" "$HOME/godot/godot"
  ln -sf "$HOME/godot/godot" /usr/local/bin/godot 2>/dev/null || sudo ln -sf "$HOME/godot/godot" /usr/local/bin/godot
fi
if ! command -v xvfb-run >/dev/null 2>&1; then
  (apt-get install -y -qq xvfb libgl1-mesa-dri >/dev/null 2>&1 || (apt-get update -qq && apt-get install -y -qq xvfb libgl1-mesa-dri >/dev/null)) || echo "warning: xvfb not installed; QA will run headless without screenshots"
fi
cd "$(dirname "$0")/.."
timeout 600 godot --headless --import >/dev/null 2>&1 || true
godot --version
