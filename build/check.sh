#!/bin/bash
# Are our patched packages still installed and current? Run after system updates.
# Exit code 0 = all fine, 1 = something to rebuild.
set -uo pipefail
source "$(dirname "$0")/common.sh"

rc=0
for pkg in lightdm slick-greeter gvfs-daemons; do
    installed=$(dpkg-query -W -f='${Version}' "$pkg" 2>/dev/null) || { echo "$pkg: not installed"; continue; }
    newest=$(distro_version "$pkg")
    case "$installed" in
        *+ms*)
            base=${installed%%+ms*}
            if [ -n "$newest" ] && dpkg --compare-versions "$newest" gt "$base"; then
                echo "$pkg: REBUILD — ours is based on $base, the distribution has $newest (apt keeps ours, so that update is missing)"
                rc=1
            else
                echo "$pkg: ok ($installed)"
            fi ;;
        *)
            echo "$pkg: stock package $installed, patch not active — rebuild if you use it"
            rc=1 ;;
    esac
done
exit $rc
