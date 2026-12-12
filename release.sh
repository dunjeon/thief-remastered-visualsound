#!/bin/sh
# Make the release zip dist/VisualSound-v<version>.zip: mods/visualsound.kpf + installers + INSTALL.txt + LICENSE.
# Packs src/ fresh (the art in src/intrface is committed; it is not remade here), version from src/modinfo.json.
set -e
cd "$(dirname "$0")"
if grep -q "^const VS_DEBUG = 1;" src/sq_scripts/visualsound.nut; then echo "VS_DEBUG is 1: set it to 0 before a release."; exit 1; fi
VER=$(python3 -c 'import json; print(json.load(open("src/modinfo.json"))["version"])')
mkdir -p build dist
rm -f build/visualsound.kpf
python3 tools/pack.py build/visualsound.kpf
STAGE=dist/VisualSound-v$VER
rm -rf "$STAGE" "$STAGE.zip"
mkdir -p "$STAGE/mods"
cp build/visualsound.kpf "$STAGE/mods/"
cp -r release/INSTALL.txt release/INSTALL.bat release/UNINSTALL.bat release/install_linux.sh release/uninstall_linux.sh release/installer LICENSE "$STAGE/"
rm -rf "$STAGE/installer/__pycache__"
(cd "$STAGE" && python3 -m zipfile -c "../VisualSound-v$VER.zip" INSTALL.txt INSTALL.bat UNINSTALL.bat install_linux.sh uninstall_linux.sh installer LICENSE mods)
rm -rf "$STAGE"
python3 -m zipfile -l "dist/VisualSound-v$VER.zip"
echo "Release: $PWD/dist/VisualSound-v$VER.zip"
