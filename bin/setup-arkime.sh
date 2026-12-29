#!/bin/bash

set -e

# If an earlier run failed, continue with the parts that are missing.
if [[ -e ~/.config/.arkime && -e ~/.config/.nfa && -e ~/.config/.suricata ]]; then
    echo "You have already installed Arkime!"
    exit 1
fi

# shellcheck source=/dev/null
. "$(dirname "$0")/common.sh"
trap-errors
require-arkime-os
# Ask now, not after the system has been upgraded.
[[ -e ~/.config/.arkime ]] || read-arkime-admin-password

# Ask for the sudo password before any output.
sudo -v

info-message "Starting installation of Arkime with remnux-tools."
info-message "Details logged to $LOG."

update-ubuntu

install-general-tools
install-vmware-tools
install-vmbin
install-apt-arkime

install-geoip
install-arkime

install-suricata

create-common-directories
create-cases-not-mounted

install-google-chrome

# Install aliases for arkime. This way we can update them without
# affecting .bash_aliases.
cp "$REPO_DIR/.arkime_aliases" ~/.remnux-tools_aliases

if [[ ! -e ~/.config/.manual_conf ]]; then
    echo "##################################################################"
    echo "Remember to change the following things:"
    echo "1. Change desktop resolution to be able to do the other steps."
    echo "2. Security & Privacy -> Search -> Turn off online search results."
    echo "3. -> Diagnostics -> Turn off error reports."
    echo "4. Run 'make dotfiles' in $REPO_DIR for .bashrc etc."
    echo "##################################################################"
    touch ~/.config/.manual_conf
fi
info-message "Setup with setup-arkime.sh done."
