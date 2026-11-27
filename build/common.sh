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
    missing=$(cd "$1" && dpkg-checkbuilddeps 2>&1 | sed -n 's/.*Unmet build dependencies: //p')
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
