#!/bin/bash
# Check that all APT packages in bin/common.sh can be installed on this OS. Runs
# the real install functions, but apt-get only simulates the installation.
#
# Changes the APT sources, so only run it as root in a disposable container:
# docker run --rm -v "$PWD:/repo:ro" debian:13 /repo/tests/check-packages.sh

set -e

if [[ ! -e /.dockerenv && -z "${CHECK_PACKAGES_FORCE:-}" ]]; then
    echo "Run this in a disposable container, see the comment in $0." >&2
    exit 1
fi

# shellcheck source=/dev/null
. "$(dirname "$0")/../bin/common.sh"
trap-errors

function apt-noninteractive() {
    local arg
    for arg in "$@"; do
        if [[ "$arg" == "install" ]]; then
            apt-get --simulate "$@"
            return
        fi
    done
    apt-get "$@"
}

# Only change the APT sources. Everything else needs the installed packages.
function sudo() {
    case "$1" in
    add-apt-repository | sed | tee) "$@" ;;
    esac
}

# Called by the loop below, to check the other functions if one fails.
if [[ $# != 0 ]]; then
    # install-geoip waits for enter.
    "$1" <<< ""
    exit 0
fi

apt-get update > /dev/null
functions=(
    install-general-tools
    install-vmware-tools
    install-apt-arkime
    install-arkime-dependencies
    install-geoip
    install-suricata
)
if [[ "$(os-id)" == "ubuntu" ]]; then
    # Has add-apt-repository, installed by default outside containers.
    DEBIAN_FRONTEND=noninteractive apt-get -y install software-properties-common > /dev/null
fi
# REMnux only supports Ubuntu 24.04.
if [[ "$(os-codename)" == "noble" ]]; then
    functions+=(install-apt-remnux)
fi
# Google Chrome on amd64 is downloaded and not from an APT repository.
if [[ "$(uname -m)" == "aarch64" ]]; then
    functions+=(install-google-chrome)
fi

failed=()
for name in "${functions[@]}"; do
    "$0" "$name" || failed+=("$name")
done
if [[ "${#failed[@]}" != 0 ]]; then
    error-exit-message "Failed on $(os-id) $(os-codename) $(uname -m): ${failed[*]}"
fi
info-message "All packages can be installed on $(os-id) $(os-codename) $(uname -m)."
