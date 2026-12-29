#!/bin/bash

set -e

if [[ -e ~/.config/.remnux ]]; then
    echo "You have installed Remnux!"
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

update-ubuntu
update-chaosreader
update-arkime
update-geoip
update-arkime-data
sudo docker pull reuteras/container-wise

info-message "update-arkime.sh done."
