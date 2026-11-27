#!/bin/bash
# Build Ubuntu's gvfs with the multiseat fix from gvfs 1.62 backported:
# the udisks2 volume monitor only shows drives of the user's own seats.
# Usage: build/build-gvfs.sh [ubuntu-version]   (default: newest version in your apt sources)
set -euo pipefail
source "$(dirname "$0")/common.sh"
need curl dpkg-source dpkg-buildpackage dpkg-parsechangelog quilt

VERSION=${1:-$(distro_version gvfs)}
[ -n "$VERSION" ] || die "no gvfs version found in apt sources"
UPSTREAM=${VERSION%%-*}
PATCH_DIR="$KIT_DIR/patches/gvfs/${UPSTREAM%.*}"
[ -d "$PATCH_DIR" ] || die "no patch for gvfs $UPSTREAM (looked in $PATCH_DIR); gvfs 1.61.1 and later already have the fix"

mkdir -p "$OUT_DIR"
WORK=$(mktemp -d "$OUT_DIR/gvfs.XXXX")
info "gvfs $VERSION -> $VERSION$SUFFIX in $WORK"

fetch_launchpad_source gvfs "$VERSION" "$WORK"
SRC="$WORK/src"
add_quilt_patches "$SRC" "$PATCH_DIR"

add_changelog_entry "$SRC" "$VERSION$SUFFIX" \
    "multiseat-kit: backport upstream commits cd1d321e (udisks2 volume monitor: identify the user's seats when run outside a session) and ee1b0ddf (do not show mounts of other users under /media), plus restore the seat lookup inside a session."
check_build_deps "$SRC"
info "building (takes several minutes)"
build_binary "$SRC"

mv "$WORK"/*.deb "$OUT_DIR"/
info "done:"
ls -1 "$OUT_DIR"/gvfs*"$SUFFIX"*.deb
echo "The fix is in gvfs-daemons; install all gvfs packages of the same version together:"
echo "  sudo apt install $OUT_DIR/gvfs*_${VERSION}${SUFFIX}_*.deb"
