#!/bin/zsh
zmodload zsh/mathfunc
# Renders the 20 second demo to a video, frame by frame.
#   tool/record.sh out.mp4            full resolution, 60 fps
#   FPS=10 SCALE=1 FROM=4 TO=8 tool/record.sh check.mp4
# SKIP_BUILD=1 reuses the last build. SIM picks the simulator by UDID.
set -e
cd ${0:A:h}/..
OUT=${1:-darkroom.mp4}; FPS=${FPS:-60}; SCALE=${SCALE:-3}
SOCK=$(mktemp -d /tmp/darkroom.XXXX)/s
trap 'kill $FF 2>/dev/null; rm -rf ${SOCK:h}' EXIT
SIM=${SIM:-booted}
if [[ -z $SKIP_BUILD ]]; then
  LOG=$(flutter build ios --simulator --debug --no-pub 2>&1) || { print -r -- "$LOG" | grep -E "rror" | head -20; exit 1; }
fi
APP=build/ios/iphonesimulator/Runner.app
ID=$(plutil -extract CFBundleIdentifier raw $APP/Info.plist)
xcrun simctl terminate $SIM $ID 2>/dev/null || true
xcrun simctl install $SIM $APP
# Design size of the frame: an iPhone 18 Pro.
W=$(( int(402 * SCALE) & ~1 )); H=$(( int(874 * SCALE) & ~1 ))
ffmpeg -v error -y -f rawvideo -pix_fmt rgba -s ${W}x${H} -r $FPS \
  -listen 1 -i "unix:$SOCK" \
  -vf scale=out_color_matrix=bt709:out_range=tv -c:v libx264 -preset medium -crf ${CRF:-15} -pix_fmt yuv420p \
  -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv -movflags +faststart $OUT &
FF=$!
until [[ -S $SOCK ]]; do sleep 0.05; done
TMP=$(xcrun simctl get_app_container $SIM $ID data)/tmp; mkdir -p $TMP
print -r -- "{\"socket\":\"$SOCK\",\"fps\":\"$FPS\",\"scale\":\"$SCALE\",\"from\":\"${FROM:-0}\",\"to\":\"${TO:-20}\"}" > $TMP/take.json
xcrun simctl launch $SIM $ID >/dev/null
wait $FF
xcrun simctl terminate $SIM $ID
