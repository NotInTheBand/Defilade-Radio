#!/bin/sh
# Makes the test tones anew: sh dev/tones/make.sh (needs ffmpeg). Each is a plain tone, so that it is clear which one plays.
set -eu
cd "$(dirname "$0")"
mkdir -p ambience
tone() { ffmpeg -nostdin -v error -y -f lavfi -i "sine=frequency=$1:duration=$2:sample_rate=44100,volume=-14dB" -map_metadata -1 -fflags +bitexact -flags:a +bitexact $4 "$3"; }
OGG="-c:a libvorbis -q:a 0"
tone 220 40 ambience/low-sun.ogg "$OGG"
tone 262 40 ambience/first-frost.ogg "$OGG"
tone 330 40 ambience/sallow-bridge.ogg "$OGG"
tone 392 40 ambience/the-chapel.ogg "$OGG"
tone 440 60 mine.mp3 "-c:a libmp3lame -b:a 48k"
tone 523 9 short.mp3 "-c:a libmp3lame -b:a 48k"
ffmpeg -nostdin -v error -y -f lavfi -i "anoisesrc=color=pink:duration=4:seed=1:amplitude=0.2:sample_rate=44100" -map_metadata -1 -fflags +bitexact -flags:a +bitexact $OGG noise.ogg
