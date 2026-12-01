# Compatibility entry point for the FFmpeg package's pinned release settings.
_ffmpeg_version_root="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
source "$_ffmpeg_version_root/Packages/LoudibleFFmpeg/Scripts/ffmpeg-version.sh"
unset _ffmpeg_version_root
