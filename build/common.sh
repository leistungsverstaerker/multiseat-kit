# Shared helpers for the build scripts. Sourced, not run.

KIT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SUFFIX=${SUFFIX:-+ms1}
OUT_DIR=${OUT_DIR:-$PWD/out}

die() { echo "error: $*" >&2; exit 1; }
info() { echo "==> $*"; }

need() {
    for cmd in "$@"; do
        command -v "$cmd" >/dev/null || die "missing command '$cmd' (sudo apt install dpkg-dev devscripts quilt git curl)"
    done
}

# Newest version of a package in the configured apt sources, ignoring our own builds.
distro_version() {
    apt-cache madison "$1" | awk -v s="$SUFFIX" '{v=$3} index(v, s)==0 {print v}' | sort -uV | tail -1
}

# Prepend a changelog entry with our version.
add_changelog_entry() { # <src dir> <new version> <text>
    local dir=$1 version=$2 text=$3 pkg dist
    pkg=$(dpkg-parsechangelog -l "$dir/debian/changelog" -S Source)
    dist=$(dpkg-parsechangelog -l "$dir/debian/changelog" -S Distribution)
    {
        echo "$pkg ($version) $dist; urgency=medium"
        echo
        echo "$text" | fold -s -w 72 | sed 's/ *$//; s/^/  /; 1s/^  /  * /; 2,$s/^  /    /'
        echo
        echo " -- multiseat-kit local build <339530609+leistungsverstaerker@users.noreply.github.com>  $(date -R)"
        echo
        cat "$dir/debian/changelog"
    } > "$dir/debian/changelog.new"
    mv "$dir/debian/changelog.new" "$dir/debian/changelog"
}

check_build_deps() { # <src dir>
    local missing
    missing=$(cd "$1" && LC_ALL=C dpkg-checkbuilddeps 2>&1 | sed -n 's/.*Unmet build dependencies: //p')
    if [ -n "$missing" ]; then
        echo "Missing build dependencies. Install them with:" >&2
        echo "  sudo apt install $(echo "$missing" | sed 's/([^)]*)//g; s/|[^ ]*//g' | tr -s ' ')" >&2
        exit 1
    fi
}

build_binary() { # <src dir>
    (cd "$1" && DEB_BUILD_OPTIONS="nocheck ${DEB_BUILD_OPTIONS:-}" dpkg-buildpackage -us -uc -b) > "$1.build.log" 2>&1 \
        || die "build failed, see $1.build.log"
}

# Download and unpack an Ubuntu source package from Launchpad (no deb-src entry needed).
fetch_launchpad_source() { # <source package> <version> <work dir>  -> unpacked in <work dir>/src
    local pkg=$1 version=$2 work=$3 base dsc f
    base="https://launchpad.net/ubuntu/+archive/primary/+sourcefiles/$pkg/$version"
    dsc="${pkg}_${version#*:}.dsc"
    curl -fsSL -o "$work/$dsc" "$base/$dsc" || die "could not download $base/$dsc"
    for f in $(awk '/^Files:/{f=1;next} /^[^ ]/{f=0} f{print $3}' "$work/$dsc"); do
        curl -fsSL -o "$work/$f" "$base/$f" || die "could not download $f"
    done
    (cd "$work" && dpkg-source -x "$dsc" src) >/dev/null 2>&1 || die "dpkg-source failed (checksums?)"
}

# Add our patches to a quilt series and check that they apply.
add_quilt_patches() { # <src dir> <patch dir>
    local src=$1 p
    for p in "$2"/*.patch; do
        cp "$p" "$src/debian/patches/"
        basename "$p" >> "$src/debian/patches/series"
    done
    (cd "$src" && QUILT_PATCHES=debian/patches quilt push -a -q >/dev/null) || die "patches do not apply"
    (cd "$src" && QUILT_PATCHES=debian/patches quilt pop -a -q >/dev/null)
}
