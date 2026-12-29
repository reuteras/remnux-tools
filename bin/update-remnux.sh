#!/bin/bash

set -e

if [[ -e ~/.config/.arkime ]]; then
    echo "You have installed Arkime!"
    exit 1
fi

# shellcheck source=/dev/null
. "$(dirname "$0")/common.sh"
trap-errors

# Ask for the sudo password before any output.
sudo -v

info-message "Start update."
info-message "Make sure we're not in a virtualenv."
deactivate 2> /dev/null || true

info-message "Update clamav database."
sudo /usr/bin/freshclam || true

info-message "Run upgrade for REMnux."
sudo --preserve-env=GITHUB_TOKEN remnux upgrade --user="$USER"

update-ubuntu

# Update git repositories
update-git-repositories

update-chaosreader
update-just-metadata
update-pcodedmp
update-testssl
info-message "update-remnux.sh done."
