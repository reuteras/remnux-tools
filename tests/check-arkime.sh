#!/bin/bash
# Check that the files in the Arkime package for Ubuntu 24.04 still look like
# bin/common.sh expects. Nothing is installed.

set -e

# shellcheck source=/dev/null
. "$(dirname "$0")/../bin/common.sh"
trap-errors

# The files are extracted by this user.
function sudo() {
    "$@"
}

tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT

deb="arkime_${ARKIME_VERSION}-1.ubuntu2404_amd64.deb"
info-message "Download $deb."
curl -fsSL --retry 3 -o "$tmp_dir/$deb" \
    "https://github.com/arkime/arkime/releases/download/v${ARKIME_VERSION}/${deb}"
(cd "$tmp_dir" && grep -F "  $deb" "$ARKIME_CHECKSUMS" | sha256sum --check)

info-message "Check that the package has the files that are used."
dpkg-deb --fsys-tarfile "$tmp_dir/$deb" | tar -x -C "$tmp_dir" \
    ./opt/arkime/bin/Configure \
    ./opt/arkime/bin/arkime_add_user.sh \
    ./opt/arkime/bin/arkime_update_geo.sh \
    ./opt/arkime/bin/capture \
    ./opt/arkime/db/db.pl \
    ./opt/arkime/etc/arkimecapture.systemd.service \
    ./opt/arkime/etc/arkimeviewer.systemd.service \
    ./opt/arkime/etc/arkimewise.systemd.service \
    ./opt/arkime/etc/config.ini.sample

info-message "Check the changes of Configure and config.ini."
patch-arkime-configure "$tmp_dir/opt/arkime/bin/Configure"
bash -n "$tmp_dir/opt/arkime/bin/Configure"
patch-arkime-config "$tmp_dir/opt/arkime/etc/config.ini.sample"

info-message "Arkime $ARKIME_VERSION looks as expected."
