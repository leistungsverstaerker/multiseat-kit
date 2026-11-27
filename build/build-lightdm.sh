#!/bin/bash
# Build Ubuntu's lightdm with the desired-display-number seat option.
# Usage: build/build-lightdm.sh [ubuntu-version]   (default: newest version in your apt sources)
set -euo pipefail
SUFFIX=${SUFFIX:-+ms1}
source "$(dirname "$0")/common.sh"
need curl dpkg-source dpkg-buildpackage dpkg-parsechangelog quilt

VERSION=${1:-$(distro_version lightdm)}
[ -n "$VERSION" ] || die "no lightdm version found in apt sources"
UPSTREAM=${VERSION%%-*}
PATCH_DIR="$KIT_DIR/patches/lightdm/${UPSTREAM%.*}"
[ -d "$PATCH_DIR" ] || die "no patch for lightdm $UPSTREAM (looked in $PATCH_DIR)"

mkdir -p "$OUT_DIR"
WORK=$(mktemp -d "$OUT_DIR/lightdm.XXXX")
info "lightdm $VERSION -> $VERSION$SUFFIX"

fetch_launchpad_source lightdm "$VERSION" "$WORK"
SRC="$WORK/src"
add_quilt_patches "$SRC" "$PATCH_DIR"
add_changelog_entry "$SRC" "$VERSION$SUFFIX" \
    "multiseat-kit: add seat option desired-display-number, so each seat keeps its X display number regardless of start order."
check_build_deps "$SRC"
info "building (takes a few minutes)"
build_packages "$SRC"
collect_results "$WORK" lightdm "$VERSION$SUFFIX"

info "done. Install:"
echo "  sudo apt install $OUT_DIR/lightdm_${VERSION#*:}${SUFFIX}_$(dpkg --print-architecture).deb"
