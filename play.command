#!/bin/bash
# Mac launcher for Cruise Shipulator: double-click it in Finder. Needs the free Godot 4 app
# (godotengine.org, or `brew install --cask godot`). The first time, macOS may refuse to open a
# file it has just downloaded: right-click it, choose Open, then Open again.
cd "$(dirname "$0")" || exit 1

is_godot4() {      # $1: a Godot binary. True if it runs and says it is version 4.
  [ -x "$1" ] || return 1
  case "$("$1" --version 2>/dev/null | head -n 1)" in
    4.*) return 0 ;;
  esac
  return 1
}

try_app() {      # $1: a Godot .app bundle. Starts the game with it if it is Godot 4.
  [ -d "$1/Contents/MacOS" ] || return 1
  for bin in "$1/Contents/MacOS/Godot" "$1"/Contents/MacOS/*; do
    if is_godot4 "$bin"; then
      echo "Starting Cruise Shipulator with $1"
      exec "$bin" --path .
    fi
  done
  return 1
}

# The usual places: Applications (as downloaded, as Homebrew puts it, or the .NET build), then Downloads and the Desktop.
for app in /Applications/Godot.app "$HOME/Applications/Godot.app" \
    /Applications/Godot*.app "$HOME"/Applications/Godot*.app \
    "$HOME"/Downloads/Godot*.app "$HOME"/Desktop/Godot*.app; do
  try_app "$app"
done

# Anywhere else Spotlight knows of a Godot app.
if command -v mdfind >/dev/null 2>&1; then
  while IFS= read -r app; do
    [ -n "$app" ] && try_app "$app"
  done < <(mdfind "kMDItemCFBundleIdentifier == 'org.godotengine.godot'" 2>/dev/null)
fi

# A godot on the PATH, or where Homebrew keeps one (Finder does not always hand a script the Homebrew PATH).
for bin in "$(command -v godot 2>/dev/null)" "$(command -v godot4 2>/dev/null)" /opt/homebrew/bin/godot /usr/local/bin/godot; do
  if [ -n "$bin" ] && is_godot4 "$bin"; then
    echo "Starting Cruise Shipulator with $bin"
    exec "$bin" --path .
  fi
done

echo "Godot 4 was not found (Godot 3 will not run this game)."
echo "Download Godot 4 from godotengine.org, drag Godot.app into Applications, open it once, then run this again."
read -n 1 -s -r -p "Press any key to close."
echo
