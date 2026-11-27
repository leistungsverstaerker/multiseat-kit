#!/bin/bash
# Build Ubuntu's gvfs 1.54 with two upstream fixes backported, so the udisks2 volume monitor
# only shows drives and mounts of the user's own seat:
#   cd1d321e (gvfs 1.61.1): find the user's seats when the monitor runs as a systemd user service
#   ee1b0ddf (gvfs 1.55.1): don't show other users' mounts under /media/<user>/
# plus our own fix for a monitor running inside a session (empty branch in cd1d321e).
# Usage: build/build-gvfs.sh [ubuntu-version]   (default: newest version in your apt sources)
set -euo pipefail
SUFFIX=${SUFFIX:-+ms2}
source "$(dirname "$0")/common.sh"
need curl dpkg-source dpkg-buildpackage dpkg-parsechangelog quilt

VERSION=${1:-$(distro_version gvfs)}
[ -n "$VERSION" ] || die "no gvfs version found in apt sources"
UPSTREAM=${VERSION%%-*}
PATCH_DIR="$KIT_DIR/patches/gvfs/${UPSTREAM%.*}"
[ -d "$PATCH_DIR" ] || die "no patch for gvfs $UPSTREAM (looked in $PATCH_DIR). gvfs 1.61.1 and later have both fixes; for 1.55-1.60 there is no patch here yet"

mkdir -p "$OUT_DIR"
WORK=$(mktemp -d "$OUT_DIR/gvfs.XXXX")
info "gvfs $VERSION -> $VERSION$SUFFIX"

fetch_launchpad_source gvfs "$VERSION" "$WORK"
SRC="$WORK/src"
add_quilt_patches "$SRC" "$PATCH_DIR"
add_changelog_entry "$SRC" "$VERSION$SUFFIX" \
    "multiseat-kit: backport upstream commits cd1d321e (udisks2 volume monitor: identify the user's seats when run outside a session) and ee1b0ddf (do not show mounts of other users under /media), plus restore the seat lookup inside a session."
check_build_deps "$SRC"
info "building (takes several minutes)"
build_packages "$SRC"
collect_results "$WORK" gvfs "$VERSION$SUFFIX"

V=${VERSION#*:}
info "done. The fix is in gvfs-daemons; install all gvfs packages of this version together:"
echo "  sudo apt install $(cd "$OUT_DIR" && ls gvfs*_"$V$SUFFIX"_*.deb | sed "s#^#$OUT_DIR/#" | tr '\n' ' ')"
