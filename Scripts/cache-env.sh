# Sourced by validation scripts after env.sh; keeps compiler and SwiftPM caches in this checkout.
# Explicit SwiftPM options are shared as an array so paths containing spaces stay intact.
_loudible_cache_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/.build/caches"
export CLANG_MODULE_CACHE_PATH="$_loudible_cache_root/modules"
export SWIFTPM_MODULECACHE_OVERRIDE="$CLANG_MODULE_CACHE_PATH"
LOUDIBLE_SWIFTPM_FLAGS=(
    --cache-path "$_loudible_cache_root/swiftpm"
    --config-path "$_loudible_cache_root/swiftpm-config"
    --security-path "$_loudible_cache_root/swiftpm-security"
)
# Unwritable user-level configuration/security directories disable SwiftPM cache features.
# Keep fresh project-local settings and trust state; never copy global account configuration.
mkdir -p "$CLANG_MODULE_CACHE_PATH" "$_loudible_cache_root/swiftpm" \
    "$_loudible_cache_root/swiftpm-config" "$_loudible_cache_root/swiftpm-security"
unset _loudible_cache_root
