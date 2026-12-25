#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM
for color in blue red; do
  ffmpeg -nostdin -v error -f lavfi -i "color=c=$color:s=128x96:r=24" \
    -t 3 -c:v mpeg4 "$test_dir/$color.mp4"
done
clang $(gnustep-config --objc-flags) -I. Tests/TransportControls.m AppController.m \
  -o "$test_dir/transport-controls" $(gnustep-config --gui-libs)
xvfb-run -a "$test_dir/transport-controls" "$test_dir/blue.mp4" "$test_dir/red.mp4"
clang $(gnustep-config --objc-flags) -I. Tests/Playlists.m AppController.m \
  -o "$test_dir/playlists" $(gnustep-config --gui-libs)
xvfb-run -a "$test_dir/playlists" "$test_dir/blue.mp4" "$test_dir/red.mp4"
