#!/bin/bash
# Build Ubuntu's lightdm with the desired-display-number seat option.
# Usage: build/build-lightdm.sh [ubuntu-version]   (default: newest version in your apt sources)
set -euo pipefail
source "$(dirname "$0")/common.sh"
need curl dpkg-source dpkg-buildpackage dpkg-parsechangelog quilt

VERSION=${1:-$(distro_version lightdm)}
[ -n "$VERSION" ] || die "no lightdm version found in apt sources"
UPSTREAM=${VERSION%%-*}
PATCH_DIR="$KIT_DIR/patches/lightdm/${UPSTREAM%.*}"
[ -d "$PATCH_DIR" ] || die "no patch for lightdm $UPSTREAM (looked in $PATCH_DIR)"

mkdir -p "$OUT_DIR"
WORK=$(mktemp -d "$OUT_DIR/lightdm.XXXX")
info "lightdm $VERSION -> $VERSION$SUFFIX in $WORK"

# Source package from Launchpad (no deb-src entry needed).
BASE="https://launchpad.net/ubuntu/+archive/primary/+sourcefiles/lightdm/$VERSION"
DSC="lightdm_$VERSION.dsc"
curl -fsSL -o "$WORK/$DSC" "$BASE/$DSC" || die "could not download $BASE/$DSC"
for f in $(awk '/^Files:/{f=1;next} /^[^ ]/{f=0} f{print $3}' "$WORK/$DSC"); do
    curl -fsSL -o "$WORK/$f" "$BASE/$f" || die "could not download $f"
done
(cd "$WORK" && dpkg-source -x "$DSC" src) >/dev/null   # verifies the checksums from the .dsc
SRC="$WORK/src"

for p in "$PATCH_DIR"/*.patch; do
    cp "$p" "$SRC/debian/patches/"
    echo "$(basename "$p")" >> "$SRC/debian/patches/series"
done
(cd "$SRC" && QUILT_PATCHES=debian/patches quilt push -a -q >/dev/null) || die "patch does not apply to $VERSION"
(cd "$SRC" && QUILT_PATCHES=debian/patches quilt pop -a -q >/dev/null)

add_changelog_entry "$SRC" "$VERSION$SUFFIX" \
    "multiseat-kit: add seat option desired-display-number, so each seat keeps its X display number regardless of start order."
check_build_deps "$SRC"
info "building (takes a few minutes)"
build_binary "$SRC"

mv "$WORK"/*.deb "$OUT_DIR"/
info "done:"
ls -1 "$OUT_DIR"/*lightdm*"$SUFFIX"*.deb
echo "Install: sudo apt install $OUT_DIR/lightdm_$VERSION${SUFFIX}_$(dpkg --print-architecture).deb"
