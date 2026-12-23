#!/bin/zsh
# Makes the three posting videos from darkroom.mp4: the demo in a phone, in
# front of the portfolio hero's background,
# with a title and the handles (see tool/social.py).
#   tool/social.sh [python]    python: an interpreter with Pillow
# Also needs node and Google Chrome, and reads the live portfolio.
#
# Each file is built at the exact size its network shows, so the platform
# never rescales it, and is encoded the way the platforms ask: H.264 High,
# 4:2:0, closed GOP, BT.709, constant frame rate, AAC 48 kHz stereo (silent),
# moov atom at the front.
set -e
cd ${0:A:h}/..
PY=${1:-python3}
OUT=social; LAYERS=$(mktemp -d); trap 'rm -rf $LAYERS' EXIT
mkdir -p $OUT
$PY tool/social.py $LAYERS >/dev/null

geo() { plutil -extract $1.$2 raw $LAYERS/layout.json; }

# name  fps  max Mb/s  file
make_one() {
  local n=$1 fps=$2 rate=$3 file=$4
  local sx=$(geo $n sx) sy=$(geo $n sy) sw=$(geo $n sw) sh=$(geo $n sh)
  # From 60 fps, 30 fps blends frame pairs, a shutter's worth of motion blur,
  # so fast throws stay smooth instead of strobing.
  local motion="null"; [[ $fps == 30 ]] && motion="tmix=frames=2,fps=30"
  ffmpeg -v error -y \
    -loop 1 -framerate $fps -i $LAYERS/${n}_bg.png \
    -i darkroom.mp4 \
    -loop 1 -framerate $fps -i $LAYERS/${n}_mask.png \
    -loop 1 -framerate $fps -i $LAYERS/${n}_fg.png \
    -f lavfi -i anullsrc=r=48000:cl=stereo \
    -filter_complex "
      [1:v]$motion,scale=${sw}:${sh}:flags=lanczos+accurate_rnd+full_chroma_int:in_color_matrix=bt709:in_range=tv,format=rgba[app];
      [2:v]format=gray[m];
      [app][m]alphamerge[screen];
      [0:v]format=rgba[bg];
      [bg][screen]overlay=$sx:$sy:format=rgb:shortest=1[a];
      [a][3:v]overlay=0:0:format=rgb:shortest=1,
        scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int,format=yuv420p[v]" \
    -map "[v]" -map 4:a -t 20 -r $fps \
    -c:v libx264 -profile:v high -preset slow -tune film -crf ${CRF:-9} \
    -maxrate ${rate}M -bufsize $((rate * 2))M \
    -x264-params "keyint=$((fps * 2)):min-keyint=$fps:scenecut=0:open-gop=0" \
    -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv \
    -c:a aac -b:a 128k -ar 48000 -ac 2 \
    -movflags +faststart -tag:v avc1 $OUT/$file
  print "$OUT/$file"
}

make_one instagram 30 14 darkroom-instagram-reel-1080x1920.mp4 &
make_one x         60 20 darkroom-x-1080x1350.mp4 &
make_one linkedin  30 14 darkroom-linkedin-1080x1350.mp4 &
wait
