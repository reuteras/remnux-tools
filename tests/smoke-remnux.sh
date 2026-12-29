#!/bin/bash
# Check a new installation from bin/setup-remnux.sh. Runs every check, and
# lists the ones that failed at the end.

set -e

# shellcheck source=/dev/null
. "$(dirname "$0")/../bin/common.sh"

failed=()

# check <description> <command>
function check() {
    local name="$1"
    shift
    if "$@" >> "$LOG" 2>&1 < /dev/null; then
        info-message "OK: $name"
    else
        error-message "Failed: $name"
        failed+=("$name")
    fi
}

check "REMnux is installed" test -e ~/.config/.remnux
check "aliases" test -e ~/.remnux-tools_aliases
check "/cases" test -e /cases/not-mounted

# Installed by setup-remnux.sh.
check "chaosreader" perl -c ~/src/bin/chaosreader
check "testssl.sh" ~/src/bin/testssl.sh --version
check "pcodedmp" ~/.virtualenvs/pcodedmp/bin/python \
    ~/src/python/pcodedmp/pcodedmp/pcodedmp.py --help
check "Just-Metadata packages" ~/.virtualenvs/just-metadata/bin/python -c \
    "import ipwhois, netaddr, requests, shodan"
check "hfind" command -v hfind

# A few of the tools in REMnux.
check "olevba" olevba --help
check "radare2" r2 -v
check "yara" yara --version
check "docker" docker --version

if [[ "${#failed[@]}" != 0 ]]; then
    error-exit-message "${#failed[@]} checks failed, see $LOG."
fi
info-message "REMnux works."
