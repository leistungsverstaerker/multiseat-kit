# Shared helpers for the build scripts. Sourced, not run.
# Each build script sets its default SUFFIX (our revision, e.g. +ms2) before sourcing this file.

KIT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SUFFIX=${SUFFIX:-+ms1}
OUT_DIR=${OUT_DIR:-$PWD/out}
KEEP_WORK=${KEEP_WORK:-0}

die() { echo "error: $*" >&2; exit 1; }
info() { echo "==> $*"; }

need() {
    for cmd in "$@"; do
        command -v "$cmd" >/dev/null || die "missing command '$cmd' (sudo apt install dpkg-dev quilt git curl)"
    done
}

# Newest version of a package in the configured apt sources (dpkg version order), ignoring
# our own builds (anything with +ms in it).
distro_version() {
    local best="" v
    for v in $(apt-cache madison "$1" | awk '{print $3}' | grep -v '+ms' | sort -u); do
        if [ -z "$best" ] || dpkg --compare-versions "$v" gt "$best"; then best=$v; fi
    done
    echo "$best"
}

# Prepend a changelog entry with our version.
add_changelog_entry() { # <src dir> <new version> <text>
    local dir=$1 version=$2 text=$3 pkg
    pkg=$(dpkg-parsechangelog -l "$dir/debian/changelog" -S Source)
    {
        echo "$pkg ($version) UNRELEASED; urgency=medium"
        echo
        echo "$text" | fold -s -w 72 | sed 's/ *$//; s/^/  /; 1s/^  /  * /; 2,$s/^  /    /'
        echo
        echo " -- multiseat-kit build <339530609+leistungsverstaerker@users.noreply.github.com>  $(date -R)"
        echo
        cat "$dir/debian/changelog"
    } > "$dir/debian/changelog.new"
    mv "$dir/debian/changelog.new" "$dir/debian/changelog"
}

check_build_deps() { # <src dir>
    local missing
    missing=$(cd "$1" && LC_ALL=C dpkg-checkbuilddeps 2>&1 | sed -n 's/.*Unmet build dependencies: //p') || true
    if [ -n "$missing" ]; then
        echo "Missing build dependencies. Install them with:" >&2
        echo "  sudo apt install $(echo "$missing" | sed 's/([^)]*)//g; s/|[^ ]*//g' | tr -s ' ')" >&2
        exit 1
    fi
}

# Build source and binary packages; the source package (.dsc + tarballs) is the
# corresponding source for the binaries.
build_packages() { # <src dir>
    (cd "$1" && DEB_BUILD_OPTIONS="nocheck ${DEB_BUILD_OPTIONS:-}" dpkg-buildpackage -us -uc) > "$1.build.log" 2>&1 \
        || die "build failed, see $1.build.log"
}

# Move results to OUT_DIR, remove the work directory unless KEEP_WORK=1.
collect_results() { # <work dir> <source package> <version>
    local work=$1 pkg=$2 version=$3 v
    v=${version#*:}
    mkdir -p "$OUT_DIR/source"
    mv "$work"/*.deb "$OUT_DIR"/
    mv "$work/${pkg}_${v}.dsc" "$work/${pkg}_${v}".*tar.* "$OUT_DIR/source"/ 2>/dev/null || true
    cp -n "$work/${pkg}_${v%%-*}.orig.tar".* "$OUT_DIR/source"/ 2>/dev/null || true
    if [ "$KEEP_WORK" = 1 ]; then info "work directory kept: $work"; else rm -rf -- "$work"; fi
}

# Download and unpack an Ubuntu source package from Launchpad (no deb-src entry needed).
# dpkg-source checks the file checksums against the .dsc. The .dsc signature is only
# checked if you have the uploader's key; otherwise trust rests on HTTPS to Launchpad.
fetch_launchpad_source() { # <source package> <version> <work dir>  -> unpacked in <work dir>/src
    local pkg=$1 version=$2 work=$3 base dsc f
    base="https://launchpad.net/ubuntu/+archive/primary/+sourcefiles/$pkg/$version"
    dsc="${pkg}_${version#*:}.dsc"
    curl -fsSL -o "$work/$dsc" "$base/$dsc" || die "could not download $base/$dsc"
    for f in $(awk '/^Files:/{f=1;next} /^[^ ]/{f=0} f{print $3}' "$work/$dsc"); do
        curl -fsSL -o "$work/$f" "$base/$f" || die "could not download $f"
    done
    (cd "$work" && LC_ALL=C dpkg-source -x "$dsc" src) > "$work/dpkg-source.log" 2>&1 \
        || die "dpkg-source failed, see $work/dpkg-source.log"
    grep -q 'gpgv: Good signature' "$work/dpkg-source.log" || info "note: .dsc signature not verified (no key), checksums OK"
}

# Add our patches to a quilt series and check that they apply without fuzz.
add_quilt_patches() { # <src dir> <patch dir>
    local src=$1 p
    for p in "$2"/*.patch; do
        cp "$p" "$src/debian/patches/"
        basename "$p" >> "$src/debian/patches/series"
    done
    (cd "$src" && QUILT_PATCHES=debian/patches quilt push -a -q --fuzz=0 >/dev/null) || die "patches do not apply"
    (cd "$src" && QUILT_PATCHES=debian/patches quilt pop -a -q >/dev/null)
}
