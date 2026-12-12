#!/bin/sh
# Build build/visualsound.kpf (stored zip) from src/, optionally install into the game's mods folder.
#   ./build.sh            make art + pack (art needs Python 3 + Pillow and Thief: Deadly Shadows)
#   ./build.sh install    also copy to <game>/mods/visualsound.kpf
set -e
cd "$(dirname "$0")"
GAME="${THIEF_DIR:-$HOME/.local/share/Steam/steamapps/common/Thief The Dark Project Remastered}"
python3 tools/make_art.py
mkdir -p build
rm -f build/visualsound.kpf
python3 tools/pack.py build/visualsound.kpf
unzip -l build/visualsound.kpf
if [ "$1" = install ]; then
	if pgrep -f '[T]hief1Remastered\.exe' >/dev/null; then
		echo "The game is running: quit it first, nothing installed." >&2
		exit 1
	fi
	cp build/visualsound.kpf "$GAME/mods/.visualsound.kpf.tmp" && mv -f "$GAME/mods/.visualsound.kpf.tmp" "$GAME/mods/visualsound.kpf"
	echo "Installed to $GAME/mods/visualsound.kpf"
fi
