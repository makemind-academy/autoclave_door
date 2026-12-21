#!/bin/bash
# autoclave-door — verified in AppPlayer. Prerequisites: tools/appplayer.py header.
set -euo pipefail
cd "$(dirname "$0")"
echo "   [build] autoclave (C stand-in for the controller and chamber)"
( cd autoclave && cc -O2 -o autoclave autoclave.c )
echo "   [1/2] autoclave_server (dart analyze)"
( cd autoclave_server && dart pub get >/dev/null && dart analyze | tail -1 )
echo "   [2/2] open in AppPlayer, drive it, capture"
rm -f captures/*.png
python3 verify.py
COUNT=$(ls captures/*.png | wc -l | tr -d ' ')
[ "$COUNT" -eq 2 ] || { echo "   expected 2 captures, got $COUNT"; exit 1; }
