#!/bin/bash
# Remove cached packages and fill free space with zeros so the virtual disk
# can be shrunk.

sudo apt-get -y autoremove
sudo apt-get autoclean
sudo apt-get clean
rm -f ~/.cache/remnux-tools.log /tmp/remnux-tools.log

# dd stops with "No space left on device", which is expected.
dd if=/dev/zero of="$HOME/zero" bs=1M conv=fsync 2> /dev/null || true
sync
rm -f "$HOME/zero"
