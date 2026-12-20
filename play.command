#!/bin/bash
# Mac launcher for Cruise Shipulator. Needs the free Godot 4 app in Applications.
cd "$(dirname "$0")"
for app in /Applications/Godot.app "$HOME/Applications/Godot.app" /Applications/Godot_v4*.app; do
  if [ -x "$app/Contents/MacOS/Godot" ]; then
    exec "$app/Contents/MacOS/Godot" --path .
  fi
done
if command -v godot >/dev/null 2>&1; then
  exec godot --path .
fi
echo "Godot 4 was not found. Download it from godotengine.org, put Godot.app in Applications, then run this again."
read -n 1 -s -r -p "Press any key to close."
