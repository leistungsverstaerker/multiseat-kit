#!/bin/bash
# Build Linux Mint's slick-greeter with idle reporting to logind.
# Usage: build/build-slick-greeter.sh [mint-version]   (default: newest version in your apt sources, e.g. 2.2.6+zena)
set -euo pipefail
SUFFIX=${SUFFIX:-+ms1}
source "$(dirname "$0")/common.sh"
need git patch dpkg-buildpackage dpkg-parsechangelog

VERSION=${1:-$(distro_version slick-greeter)}
[ -n "$VERSION" ] || die "no slick-greeter version found in apt sources"
case "$VERSION" in
    *+*) TAG=${VERSION%%+*} ;;
    *) die "$VERSION looks like Debian/Ubuntu's slick-greeter, this script builds Linux Mint's (version like 2.2.6+zena)" ;;
esac

if [ -d "$KIT_DIR/patches/slick-greeter/$TAG" ]; then
    PATCH_DIR="$KIT_DIR/patches/slick-greeter/$TAG"
else
    PATCH_DIR="$KIT_DIR/patches/slick-greeter/master"
    info "no patch made for $TAG, trying the one for master"
fi

mkdir -p "$OUT_DIR"
WORK=$(mktemp -d "$OUT_DIR/slick-greeter.XXXX")
info "slick-greeter $VERSION (git tag $TAG) -> $VERSION$SUFFIX"

git -c advice.detachedHead=false clone -q --depth 1 --branch "$TAG" https://github.com/linuxmint/slick-greeter.git "$WORK/src" \
    || die "tag $TAG not found upstream"
SRC="$WORK/src"
for p in "$PATCH_DIR"/*.patch; do
    patch -d "$SRC" -p1 -s --fuzz=0 < "$p" || die "$(basename "$p") does not apply to $TAG"
done
rm -rf "$SRC/.git"

add_changelog_entry "$SRC" "$VERSION$SUFFIX" \
    "multiseat-kit: report idle state to logind (idle-hint-timeout, default 300 s, 0 disables), so IdleAction= works while a seat shows the greeter."
check_build_deps "$SRC"
info "building"
build_packages "$SRC"
collect_results "$WORK" slick-greeter "$VERSION$SUFFIX"

info "done. Install:"
echo "  sudo apt install $OUT_DIR/slick-greeter_${VERSION}${SUFFIX}_$(dpkg --print-architecture).deb"
