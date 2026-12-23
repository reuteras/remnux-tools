#!/bin/bash
# Configure tools and git from config.cfg (copy config.cfg-default).

CONFIG="$(cd "$(dirname "$0")/.." && pwd)/config.cfg"

if [[ ! -e "$CONFIG" ]]; then
    echo "Can't find $CONFIG."
    exit 1
fi

# shellcheck source=/dev/null
. "$CONFIG"

if [[ ! -e ~/.shodan/api_key && -n "${SHODAN_API_KEY:-}" ]]; then
    if type shodan > /dev/null 2>&1; then
        echo -n "Initialize Shodan API (access via command shodan): "
        shodan init "$SHODAN_API_KEY"
    fi
fi

# Configure git
function set-git-config() {
    if [[ -n "$2" && $(git config --global --get "$1") != "$2" ]]; then
        git config --global "$1" "$2"
    fi
}

set-git-config core.editor "${REMNUX_EDITOR:-}"
set-git-config user.email "${REMNUX_EMAIL:-}"
set-git-config user.name "${REMNUX_NAME:-}"
