#!/bin/bash
# Compatibility entry point for the FFmpeg package's pinned build.
set -euo pipefail
cd "$(dirname "$0")/.."
exec Packages/LoudibleFFmpeg/Scripts/build-ffmpeg.sh "$@"
