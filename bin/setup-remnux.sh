#!/bin/bash

set -e

# shellcheck source=/dev/null
. "$(dirname "$0")/common.sh"

# Ask for the sudo password before any output.
sudo -v

info-message "Starting installation of Remnux with remnux-tools."
info-message "Details logged to $LOG."

update-ubuntu

install-general-tools
install-vmbin

install-remnux
cleanup-remnux

create-common-directories
create-docker-directories
create-cases-not-mounted

install-google-chrome

info-message "Setup virtualenvwrapper."
# Use virtualenvwrapper for python tools
export PROJECT_HOME="$HOME"/src/python
# shellcheck source=/dev/null
source /usr/share/virtualenvwrapper/virtualenvwrapper.sh

install-chaosreader
install-just-metadata
install-pcodedmp
install-testssl

# Install APT packages for REMnux
install-apt-remnux

# Install aliases
cp "$REPO_DIR/.remnux_aliases" ~/.remnux-tools_aliases

# Info manual config
if [[ ! -e ~/.config/.manual_conf ]]; then
    echo "##################################################################"
    echo "Remember to change the following things:"
    echo "1. Change desktop resolution to be able to do the other steps."
    echo "2. Change Desktop Background :)"
    echo "3. Run 'make dotfiles' in $REPO_DIR for .bashrc etc."
    echo "##################################################################"
    mkdir -p ~/.config
    touch ~/.config/.manual_conf
else
    info-message "Update with setup-remnux.sh done."
fi
