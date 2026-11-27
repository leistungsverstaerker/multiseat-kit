#!/bin/bash
# Build Linux Mint's slick-greeter with idle reporting to logind.
# Usage: build/build-slick-greeter.sh [mint-version]   (default: newest version in your apt sources, e.g. 2.2.6+zena)
set -euo pipefail
source "$(dirname "$0")/common.sh"
need git dpkg-buildpackage dpkg-parsechangelog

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
fi

mkdir -p "$OUT_DIR"
WORK=$(mktemp -d "$OUT_DIR/slick-greeter.XXXX")
info "slick-greeter $VERSION (tag $TAG) -> $VERSION$SUFFIX in $WORK"

git -c advice.detachedHead=false clone -q --depth 1 --branch "$TAG" https://github.com/linuxmint/slick-greeter.git "$WORK/src" \
    || die "tag $TAG not found upstream"
SRC="$WORK/src"
for p in "$PATCH_DIR"/*.patch; do
    patch -d "$SRC" -p1 -s < "$p" || die "$(basename "$p") does not apply to $TAG"
done

add_changelog_entry "$SRC" "$VERSION$SUFFIX" \
    "multiseat-kit: report idle state to logind (idle-hint-timeout), so IdleAction= works while a seat shows the greeter."
check_build_deps "$SRC"
info "building"
build_binary "$SRC"

mv "$WORK"/*.deb "$OUT_DIR"/
info "done:"
ls -1 "$OUT_DIR"/slick-greeter*"$SUFFIX"*.deb
echo "Install: sudo apt install $OUT_DIR/slick-greeter_$VERSION${SUFFIX}_$(dpkg --print-architecture).deb"
