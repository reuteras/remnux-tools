#!/bin/bash
# Run one function from common.sh, for example: run-one.sh install-suricata

set -e

COMMON="$(dirname "$0")/common.sh"
# shellcheck source=/dev/null
. "$COMMON"

if [[ $# == 0 ]]; then
    error-message "Need one argument, use --list for the available functions."
    exit 1
fi

if [[ $1 == "-h" || $1 == "--help" || $1 == "-l" || $1 == "--list" ]]; then
    info-message "Available functions:"
    grep -oE '^function (install|update|create|cleanup)-[a-z0-9-]+' "$COMMON" |
        awk '{print $2}' |
        grep -vxE 'install-(apt-remnux|arkime-deb|general-tools|google-chrome|remnux|vmware-tools)|create-common-directories' |
        sort
    exit 0
fi

info-message "Executing function $1."
deactivate 2> /dev/null || true
export PROJECT_HOME="$HOME"/src/python
"$@"
info-message "Done."
