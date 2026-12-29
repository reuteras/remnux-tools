# remnux-tools

<img src="assets/logo.png" alt="remnux-tools icon" width="96">

[![Linter](https://github.com/reuteras/remnux-tools/actions/workflows/linter.yml/badge.svg)](https://github.com/reuteras/remnux-tools/actions/workflows/linter.yml)

This repository contains my scripts to install [REMnux](https://remnux.org) with some added tools. I started this repository to be able to quickly install a new virtual machine with the tools I use or would like to use more often. This way it is easy to maintain the same images on many computers.
To make it even easier to install I use [packer.io](https://www.packer.io/) to automate process. My repository for this is called [packer](https://github.com/reuteras/packer).

The following scripts are available for installs:

- `setup-remnux.sh` - install [REMnux](https://remnux.org) and tools.
- `setup-arkime.sh` - install [Arkime](https://arkime.com/).

## setup-remnux.sh

This script installs [REMnux](https://remnux.org) and some other tools.

The additions are:

- [Ubuntu](https://www.ubuntu.com/) is updated
- Some general packages are installed. This includes bsdgames (some useful tools for CTFs), vim, tshark, exfat and more. Also a basic development environment is installed
- Installs open-vm-tools for VMware
- Create a basic directory structure
- Run the REMnux install script (the reviewed copy in _files/remnux-installer_)
- Install Google Chrome
- Install chaosreader, Just-Metadata, pcodedmp and testssl.sh. chaosreader and testssl.sh are pinned and checked against SHA256 or the tagged commit. Just-Metadata and pcodedmp use the latest commit, with pinned Python packages

If you run `make dotfiles` my version of `.bashrc`, `.vimrc` are installed. There are a couple of aliases for Docker images from REMnux. They use directories under `~/docker/<tool name>`.

## setup-arkime.sh

This script installs [Arkime](https://arkime.com/) together with Suricata and [nfa](https://github.com/reuteras/nfa). It supports the Ubuntu and Debian versions that Arkime publishes packages for (see _files/arkime.sha256_).

The script asks for a password for the Arkime `admin` user, or reads it from `ARKIME_ADMIN_PASSWORD`. The `api` user, used by nfa, gets a random password that is saved in _~/.config/arkime-api-password_.

To install without questions, for example with packer, set the password and `REMNUX_TOOLS_NONINTERACTIVE`. The MaxMind key is then not asked for. Add it to _/etc/GeoIP.conf_ later and run `./bin/run-one.sh update-geoip`.

```bash
ARKIME_ADMIN_PASSWORD="<password>" REMNUX_TOOLS_NONINTERACTIVE=1 ./bin/setup-arkime.sh
```

Update with `make update-arkime`. It installs the version in `ARKIME_VERSION` in _bin/common.sh_ if it is newer than the installed one.

The Arkime package is checked against _files/arkime.sha256_. Renovate opens a PR with the new version and checksums when a new Arkime release is available. If CI fails because the checksums weren't updated, run `bin/update-arkime-checksums.sh` on that branch and commit the result.

Test Suricata functionality with:

```bash
curl testmynids.org/uid/index.html
```

## Initial setup

First install Git and clone the repository. Run all commands as a regular user and only use `sudo` when needed. Details from the scripts are logged to _~/.cache/remnux-tools.log_.

```bash
sudo apt-get install -y git
git clone https://github.com/reuteras/remnux-tools.git
cd remnux-tools
```

### Install

Choose if you would like to install REMnux. Don't try to run both scripts in the same VM since it will not work. To install REMnux with my extra packages listed above:

```bash
./bin/setup-remnux.sh      # or make install
```

If the installer fails with "API rate limit exceeded", set `GITHUB_TOKEN` to a GitHub token without any permissions and run it again.

### Update

To update REMnux and tools run:

```bash
./bin/update-remnux.sh     # or make update
```

### Clean

This command will clean apt and write zeros to free space. Use this command if you like to shrink the size of your virtual machine.

```bash
./bin/clean.sh      # or make clean
```

If you use VMware remember to run the following command to shrink the image:

```bash
vmware-vdiskmanager -k Virtual\ Disk.vmdk
```

## Tests

Run the linter and the unit tests with `make test`. It needs `shellcheck` and `bats` (`sudo apt-get install -y bats shellcheck`). The tests use a temporary home directory and fake versions of commands like `sudo` and `curl`, so nothing is installed.

Two more checks run in CI every week and when the scripts change (_.github/workflows/upstream.yml_). They download from upstream, so they aren't part of `make test`:

- `tests/check-packages.sh` - check that all APT packages can be installed. Run it as root in a disposable container, since it changes the APT sources: `docker run --rm -v "$PWD:/repo:ro" debian:13 /repo/tests/check-packages.sh`
- `tests/check-arkime.sh` - check that the files in the Arkime package still look like _bin/common.sh_ expects.

_.github/workflows/install-arkime.yml_ runs `setup-arkime.sh` on a disposable machine when the scripts change or there is a new version of Arkime. `tests/smoke-arkime.sh` then checks that the services work and that a pcap file can be imported.

_.github/workflows/install-remnux.yml_ does the same for `setup-remnux.sh` with `tests/smoke-remnux.sh`. It takes about 35 minutes, so it doesn't run when only _bin/common.sh_ changes. It also tests new versions of the REMnux installer, in the PRs from _remnux-installer.yml_.

## Extra utilities

There are some extra utilities in the bin directory.

- `api.sh` - configures the Shodan API key and Git settings from _config.cfg_ (copy _config.cfg-default_).
- `run-one.sh` - Run one function from _common.sh_. Use `-l` or `--list` for list of functions.
- `update-arkime-checksums.sh` - Regenerate _files/arkime.sha256_ after a change of `ARKIME_VERSION`.
