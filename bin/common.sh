#!/bin/bash

# Tracked by Renovate (renovate.json), which also updates files/arkime.sha256.
# If that fails, run bin/update-arkime-checksums.sh; CI fails until
# they match the version.
ARKIME_VERSION="6.9.3"

# REMnux installer (https://docs.remnux.org/install-distro/install-from-scratch).
# Installed from files/remnux-installer, a copy of https://REMnux.org/remnux.
# Tracked by .github/workflows/remnux-installer.yml - review the diff in the
# generated PR before merging.
REMNUX_INSTALLER_SHA256="c1e2dbc7191c4c3382deea2c5ecc40d729c271b7d6b8897caa5cbeb7e3e7d203"

# https://github.com/testssl/testssl.sh - tag and the commit it points to.
# Renovate updates both, so keep them on lines next to each other.
TESTSSL_VERSION="3.2.5"
TESTSSL_COMMIT="4f17be931a9d60f3f987975aea8221f1a8eaf7aa"

# https://github.com/brendangregg/Chaosreader - last upstream commit (2014).
CHAOSREADER_COMMIT="027a5e24abf399f4c1ebf199c0cd95d5888bebec"
CHAOSREADER_SHA256="feec8cbe2b570b6feac17eb25ec32ff92c46b37f294d01b8f87eada55bb15653"

# Python packages installed in the virtualenvs.
PCODEDMP_PIP=(oletools==0.60.2)
JUST_METADATA_PIP=(ipwhois==1.3.0 requests==2.34.2 shodan==1.31.0 netaddr==1.3.0)

# https://github.com/astral-sh/uv - used to install nfa.
UV_VERSION="0.14.0"

# The repository, wherever it is cloned.
REPO_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
ARKIME_CHECKSUMS="$REPO_DIR/files/arkime.sha256"

LOG="${LOG:-$HOME/.cache/remnux-tools.log}"
mkdir -p "$(dirname "$LOG")"
touch "$LOG"

function info-message() {
    echo "**** INFO: $*"
}

function error-message() {
    (>&2 echo "**** ERROR: $*")
}

function error-exit-message() {
    (>&2 echo "**** ERROR: $*")
    exit 1
}

# Used by trap-errors. Prints the failed command and the end of the log.
function on-error() {
    # The parent shell reports errors in subshells.
    [[ "$BASH_SUBSHELL" == 0 ]] || return 0
    {
        echo "**** ERROR: \"$2\" failed with status $1 in ${FUNCNAME[1]}."
        echo "**** ERROR: The last lines in $LOG:"
        tail -n 15 "$LOG"
    } >&"$ERROR_FD"
}

# Tell the user when "set -e" stops a script. Commands are often run with
# their output redirected to the log, so keep a copy of the real stderr.
function trap-errors() {
    exec {ERROR_FD}>&2
    set -E
    trap 'on-error "$?" "$BASH_COMMAND"' ERR
}

# False if there is no terminal or REMNUX_TOOLS_NONINTERACTIVE is set.
function is-interactive() {
    [[ -t 0 && -z "${REMNUX_TOOLS_NONINTERACTIVE:-}" ]]
}

# apt-get without questions. sudo resets the environment, so the variables
# must be set after sudo. Waits up to 10 minutes for the dpkg lock (for
# example unattended-upgrades) instead of failing.
function apt-noninteractive() {
    sudo DEBIAN_FRONTEND=noninteractive APT_LISTCHANGES_FRONTEND=none apt-get \
        -o DPkg::Lock::Timeout=600 \
        -o Dpkg::Options::=--force-confold \
        -o Dpkg::Options::=--force-confdef \
        "$@"
}

# ID from /etc/os-release, for example ubuntu or debian.
function os-id() {
    # shellcheck source=/dev/null
    (. /etc/os-release && echo "$ID")
}

# VERSION_CODENAME from /etc/os-release, for example noble or bookworm.
function os-codename() {
    # shellcheck source=/dev/null
    (. /etc/os-release && echo "$VERSION_CODENAME")
}

# VERSION_ID from /etc/os-release, for example 24.04.
function os-version() {
    # shellcheck source=/dev/null
    (. /etc/os-release && echo "$VERSION_ID")
}

# Stop before anything is changed if the REMnux installer won't run here. It has
# the same check, but runs after the system has been upgraded.
function require-remnux-os() {
    if [[ ! -e ~/.config/.remnux && "$(os-id) $(os-version)" != "ubuntu 24.04" ]]; then
        error-exit-message "REMnux only supports Ubuntu 24.04, this is $(os-id) $(os-version)."
    fi
}

# Enable contrib (geoipupdate) in the Debian sources, both in the old format
# and in deb822 format. Not done with apt-add-repository since Debian 13
# doesn't have software-properties-common.
function apt-enable-contrib() {
    local dir="${1:-/etc/apt}"
    if [[ -e "$dir/sources.list" ]]; then
        sudo sed -i -E -e "/^deb.*[[:space:]]$(os-codename)[^[:space:]]*[[:space:]]+main/{/[[:space:]]contrib([[:space:]]|\$)/!s/[[:space:]]main/ main contrib/}" \
            "$dir/sources.list"
    fi
    if [[ -e "$dir/sources.list.d/debian.sources" ]]; then
        sudo sed -i -E -e "/^Components:.*[[:space:]]main/{/[[:space:]]contrib([[:space:]]|\$)/!s/[[:space:]]main/ main contrib/}" \
            "$dir/sources.list.d/debian.sources"
    fi
    apt-noninteractive update >> "$LOG" 2>&1
}

function random-password() {
    head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n'
}

# Fetch and hard reset a git checkout to the default branch of origin.
function git-reset-to-default() {
    {
        git -C "$1" fetch --all &&
            git -C "$1" remote set-head origin --auto &&
            git -C "$1" reset --hard origin/HEAD
    } >> "$LOG" 2>&1
}

function update-ubuntu() {
    info-message "Updating Ubuntu."
    info-message "Running apt-get update."
    apt-noninteractive update >> "$LOG" 2>&1
    info-message "Running apt-get dist-upgrade."
    apt-noninteractive -y dist-upgrade >> "$LOG" 2>&1
}

# General tools
function install-general-tools() {
    info-message "Installing general tools."
    apt-noninteractive -y -qq install \
        ascii \
        bsdgames \
        build-essential \
        curl \
        dos2unix \
        exfat-fuse \
        git \
        htop \
        jq \
        libffi-dev \
        libimage-exiftool-perl \
        libncurses-dev \
        libssl-dev \
        p7zip \
        python3-dev \
        python3-virtualenv \
        screen \
        sharutils \
        sqlite3 \
        sqlitebrowser \
        strace \
        tmux \
        tshark \
        vim \
        vim-doc \
        vim-scripts \
        virtualenvwrapper \
        wget \
        whois \
        wswedish \
        zip >> "$LOG" 2>&1
    apt-noninteractive -y -qq install unrar >> "$LOG" 2>&1 ||
        apt-noninteractive -y -qq install unrar-free >> "$LOG" 2>&1
}

# Tools for Vmware
function install-vmware-tools() {
    info-message "Installing tools for VMware."
    apt-noninteractive -y -qq install open-vm-tools-desktop >> "$LOG" 2>&1
}

function install-apt-remnux() {
    info-message "Installing apt-packages for REMnux."
    # sleuthkit provides hfind(1)
    apt-noninteractive -y -qq install \
        mpack \
        sleuthkit \
        testdisk \
        tree >> "$LOG" 2>&1
}

function install-apt-arkime() {
    info-message "Installing apt-packages for Arkime."
    echo "wireshark-common wireshark-common/install-setuid boolean true" | sudo debconf-set-selections
    apt-noninteractive -y -qq install \
        bash-completion \
        cifs-utils \
        docker.io \
        nfs-common \
        ngrep \
        python3-yara \
        samba-common \
        samba-common-bin \
        tcpslice \
        tshark \
        yara \
        yara-doc \
        wireshark >> "$LOG" 2>&1
}

# Install Google Chrome (only available for x86_64), Chromium on arm64.
function install-google-chrome() {
    if [[ "$(uname -m)" == "aarch64" ]]; then
        local package="chromium-browser"
        [[ "$(os-id)" != "debian" ]] || package="chromium"
        if ! dpkg --status "$package" > /dev/null 2>&1; then
            info-message "Installing chromium."
            apt-noninteractive -y -qq install "$package" >> "$LOG" 2>&1
        fi
    elif ! dpkg --status google-chrome-stable > /dev/null 2>&1; then
        info-message "Installing Google Chrome."
        local tmp_dir
        tmp_dir=$(mktemp -d)
        curl -fsSL -o "$tmp_dir/google-chrome-stable_current_amd64.deb" \
            https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb
        apt-noninteractive -y -qq install "$tmp_dir/google-chrome-stable_current_amd64.deb" >> "$LOG" 2>&1
        rm -rf "$tmp_dir"
    fi
}

# Install geoip
function install-geoip() {
    if ! dpkg --status geoip-bin > /dev/null 2>&1; then
        if [[ "$(os-id)" == "debian" ]]; then
            apt-enable-contrib
        fi
        info-message "Installing geoip."
        apt-noninteractive -y -qq install \
            geoip-bin \
            geoip-database \
            geoipupdate \
            mmdb-bin \
            python3-geoip \
            python3-geoip2 >> "$LOG" 2>&1
        if is-interactive; then
            info-message "Update geoip database."
            read -r -p "Update your Maxmind key. Click enter to open the configuration file in vim."
            sudo vim /etc/GeoIP.conf
            run-geoipupdate
        else
            info-message "Add your Maxmind key to /etc/GeoIP.conf and run: bin/run-one.sh update-geoip"
        fi
    fi
}

# Not fatal, it always fails until there is a key in /etc/GeoIP.conf.
function run-geoipupdate() {
    # shellcheck disable=SC2024
    sudo /usr/bin/geoipupdate >> "$LOG" 2>&1 ||
        error-message "geoipupdate failed, check the key in /etc/GeoIP.conf."
}

function update-geoip() {
    info-message "Update geoip database."
    run-geoipupdate
}

# Create common directories
function create-common-directories() {
    info-message "Create basic directory structure."
    mkdir -p ~/src/bin ~/src/git ~/src/python
}

# Create docker directories used by the aliases in .remnux_aliases. The
# containers run as another user, so the directories are world writable.
function create-docker-directories() {
    local dir
    for dir in radare2 thug; do
        if [[ ! -d ~/docker/$dir ]]; then
            mkdir -p ~/docker/$dir
            chmod 777 ~/docker/$dir
        fi
    done
}

# Create /cases/not-mounted
function create-cases-not-mounted() {
    if [[ ! -e /cases/not-mounted ]]; then
        # Check if already mounted
        if ! mount | grep /cases | grep ^.host > /dev/null; then
            info-message "Create /cases/not-mounted."
            [[ -d /cases ]] || sudo mkdir /cases
            sudo chown "$USER" /cases
            touch /cases/not-mounted
        fi
    fi
}

# Cleanup functions
function cleanup-remnux() {
    if [[ -e ~/Desktop/REMnux\ Cheat\ Sheet ]]; then
        info-message "Clean Desktop."
        mkdir -p ~/Documents/Remnux
        [[ ! -e ~/Desktop/REMnux\ Docs ]] || mv -f ~/Desktop/REMnux\ Docs ~/Documents/Remnux/
        [[ ! -e ~/Desktop/REMnux\ Tools\ Sheet ]] || mv -f ~/Desktop/REMnux\ Tools\ Sheet ~/Documents/Remnux/
        [[ ! -e ~/Desktop/REMnux\ Cheat\ Sheet ]] || mv -f ~/Desktop/REMnux\ Cheat\ Sheet ~/Documents/Remnux/
        if [[ ! -e ~/Desktop/cases ]]; then
            ln -s /cases ~/Desktop/cases || true
        fi
        if [[ ! -e ~/Desktop/Remnux ]]; then
            ln -s ~/Documents/Remnux ~/Desktop/Remnux || true
        fi
    fi
}

# Install single file scripts

# https://testssl.sh/ - a checkout of the pinned tag, since testssl.sh needs
# the files in etc/ next to it.
function install-testssl() {
    local dir=~/src/testssl.sh
    if [[ -d "$dir" && "$(git -C "$dir" rev-parse HEAD 2> /dev/null)" == "$TESTSSL_COMMIT" ]]; then
        return
    fi
    rm -rf "$dir"
    git clone --quiet --depth 1 --branch "v${TESTSSL_VERSION}" \
        https://github.com/testssl/testssl.sh.git "$dir" >> "$LOG" 2>&1
    if [[ "$(git -C "$dir" rev-parse HEAD)" != "$TESTSSL_COMMIT" ]]; then
        rm -rf "$dir"
        error-exit-message "Tag v${TESTSSL_VERSION} of testssl.sh doesn't point to $TESTSSL_COMMIT."
    fi
    mkdir -p ~/src/bin
    ln -sf "$dir/testssl.sh" ~/src/bin/testssl.sh
    info-message "Installed testssl.sh $TESTSSL_VERSION."
}

function update-testssl() {
    install-testssl
}

# https://github.com/brendangregg/Chaosreader
function install-chaosreader() {
    local target=~/src/bin/chaosreader
    if [[ -e "$target" ]] && echo "$CHAOSREADER_SHA256  $target" | sha256sum --check --status; then
        return
    fi
    local tmp_dir
    tmp_dir=$(mktemp -d)
    curl -fsSL -o "$tmp_dir/chaosreader" \
        "https://raw.githubusercontent.com/brendangregg/Chaosreader/${CHAOSREADER_COMMIT}/chaosreader"
    if ! echo "$CHAOSREADER_SHA256  $tmp_dir/chaosreader" | sha256sum --check --status; then
        rm -rf "$tmp_dir"
        error-exit-message "SHA256 mismatch for chaosreader."
    fi
    mkdir -p ~/src/bin
    install -m 755 "$tmp_dir/chaosreader" "$target"
    rm -rf "$tmp_dir"
    info-message "Installed chaosreader."
}

function update-chaosreader() {
    install-chaosreader
}

# Clone a Python tool to ~/src/python/<name> and install its requirements in
# the virtualenv <name> (use it with workon). The requirements are saved in the
# virtualenv when everything has succeeded, so a failed install is retried.
function python-tool-setup() {
    local name="$1" url="$2"
    shift 2
    local src="$HOME/src/python/$name"
    local venv="${WORKON_HOME:-$HOME/.virtualenvs}/$name"
    if [[ ! -d "$src" ]]; then
        git clone --quiet "$url" "$src" >> "$LOG" 2>&1
    fi
    if [[ ! -x "$venv/bin/pip" ]]; then
        python3 -m virtualenv "$venv" >> "$LOG" 2>&1
    fi
    "$venv/bin/pip" install "$@" >> "$LOG" 2>&1
    echo "$*" > "$venv/.remnux-tools"
}

# True if python-tool-setup has finished for <name> with these requirements.
function python-tool-installed() {
    local name="$1"
    shift
    local stamp="${WORKON_HOME:-$HOME/.virtualenvs}/$name/.remnux-tools"
    [[ -d "$HOME/src/python/$name" && -e "$stamp" && "$(cat "$stamp")" == "$*" ]]
}

# https://github.com/bontchev/pcodedmp
function install-pcodedmp() {
    if ! python-tool-installed pcodedmp "${PCODEDMP_PIP[@]}"; then
        python-tool-setup pcodedmp https://github.com/bontchev/pcodedmp.git "${PCODEDMP_PIP[@]}"
        info-message "Installed pcodedmp."
    fi
}

function update-pcodedmp() {
    if [[ -d ~/src/python/pcodedmp ]]; then
        git-reset-to-default ~/src/python/pcodedmp ||
            error-message "Couldn't update the pcodedmp checkout."
        python-tool-setup pcodedmp https://github.com/bontchev/pcodedmp.git "${PCODEDMP_PIP[@]}"
        info-message "Updated pcodedmp."
    fi
}

# https://github.com/ChrisTruncer/Just-Metadata
function install-just-metadata() {
    if ! python-tool-installed just-metadata "${JUST_METADATA_PIP[@]}"; then
        python-tool-setup just-metadata https://github.com/ChrisTruncer/Just-Metadata.git "${JUST_METADATA_PIP[@]}"
        info-message "Installed just-metadata."
    fi
}

function update-just-metadata() {
    if [[ -d ~/src/python/just-metadata ]]; then
        git-reset-to-default ~/src/python/just-metadata ||
            error-message "Couldn't update the just-metadata checkout."
        python-tool-setup just-metadata https://github.com/ChrisTruncer/Just-Metadata.git "${JUST_METADATA_PIP[@]}"
        info-message "Updated just-metadata."
    fi
}

# Update git repositories
function update-git-repositories() {
    local repo
    info-message "Update git repositories."
    shopt -s nullglob
    for repo in ~/src/git/*/; do
        info-message "Updating $(basename "$repo")."
        git-reset-to-default "$repo" || error-message "Couldn't update $repo."
    done
    shopt -u nullglob
    info-message "Updated git repositories."
}

# Main install and update functions
# REMnux
function install-remnux() {
    if [[ ! -e ~/.config/.remnux ]]; then
        info-message "Start installation of Remnux."
        local installer="$REPO_DIR/files/remnux-installer"
        if ! echo "$REMNUX_INSTALLER_SHA256  $installer" | sha256sum --check --status; then
            error-exit-message "SHA256 mismatch for $installer."
        fi
        sudo install -m 755 "$installer" /usr/local/bin/remnux
        apt-noninteractive -y install gnupg >> "$LOG" 2>&1
        # Stop ssh during the installation, if it's used, and always start it
        # again.
        local ssh_active="" status=0
        if systemctl is-active --quiet ssh.service; then
            ssh_active="yes"
            sudo systemctl stop ssh.service
        fi
        # The installer uses GITHUB_TOKEN, if it's set, for GitHub's API.
        sudo --preserve-env=GITHUB_TOKEN /usr/local/bin/remnux install --user="$USER" || status=$?
        [[ -z "$ssh_active" ]] || sudo systemctl start ssh.service
        if [[ "$status" != 0 ]]; then
            error-exit-message "The REMnux installer failed with status $status."
        fi
        mkdir -p ~/.config
        touch ~/.config/.remnux
        info-message "Remnux installation finished."
    fi
}

# Arkime
function install-arkime() {
    install-arkime-common
    install-nfa
}

# Random password for the Arkime api user, used by nfa. Created on first use.
function arkime-api-password() {
    local file="$HOME/.config/arkime-api-password"
    if [[ ! -s "$file" ]]; then
        mkdir -p "$HOME/.config"
        (umask 077 && random-password > "$file")
    fi
    cat "$file"
}

# Set ARKIME_ADMIN_PASSWORD from the environment or by asking for it.
function read-arkime-admin-password() {
    if [[ -n "${ARKIME_ADMIN_PASSWORD:-}" ]]; then
        return
    fi
    if ! is-interactive; then
        error-exit-message "Set ARKIME_ADMIN_PASSWORD, there is no terminal to ask for it."
    fi
    local again
    while true; do
        read -r -s -p "Password for the Arkime admin user: " ARKIME_ADMIN_PASSWORD
        echo
        read -r -s -p "Repeat the password: " again
        echo
        if [[ -n "$ARKIME_ADMIN_PASSWORD" && "$ARKIME_ADMIN_PASSWORD" == "$again" ]]; then
            return
        fi
        echo "The passwords are empty or don't match, try again."
    done
}

# uv isn't packaged for Ubuntu or Debian. Installed in its own virtualenv.
function install-uv() {
    local venv="${WORKON_HOME:-$HOME/.virtualenvs}/uv"
    if [[ "$("$venv/bin/uv" --version 2> /dev/null)" != "uv $UV_VERSION"* ]]; then
        python3 -m virtualenv "$venv" >> "$LOG" 2>&1
        "$venv/bin/pip" install "uv==$UV_VERSION" >> "$LOG" 2>&1
        info-message "Installed uv $UV_VERSION."
    fi
    mkdir -p ~/src/bin
    ln -sf "$venv/bin/uv" ~/src/bin/uv
}

function install-nfa() {
    if [[ ! -e ~/.config/.nfa ]]; then
        info-message "Start installation of nfa for Arkime."

        install-uv
        [[ -d ~/nfa ]] || git clone --quiet https://github.com/reuteras/nfa.git ~/nfa >> "$LOG" 2>&1
        cd ~/nfa || error-exit-message "Couldn't cd to ~/nfa."
        make apt-install >> "$LOG" 2>&1
        PATH="$HOME/src/bin:$PATH" make install >> "$LOG" 2>&1
        cp "$REPO_DIR/files/nfa-config.ini" ~/nfa/config.ini
        sed -i -e "s/^password = .*/password = $(arkime-api-password)/" ~/nfa/config.ini

        info-message "Start nfa for Arkime."
        screen -dm -S nfa bash -c "make run"
        info-message "Add automatic start of nfa for Arkime to current user crontab."
        local entry="@reboot cd $HOME/nfa && screen -dm -S nfa bash -c 'make run'"
        {
            crontab -l 2> /dev/null | grep -vF "$entry" || true
            echo "$entry"
        } | crontab -

        mkdir -p ~/.config
        touch ~/.config/.nfa
        info-message "Installation of nfa for Arkime finished."
        cd || exit
    fi
}

# Name of the Arkime package for this OS and architecture, for example
# arkime_6.9.2-1.ubuntu2404_amd64.deb.
function arkime-deb-name() {
    local arch dist
    case "$(uname -m)" in
    aarch64) arch="arm64" ;;
    *) arch="amd64" ;;
    esac
    # shellcheck source=/dev/null
    dist=$(. /etc/os-release && echo "${ID}${VERSION_ID//./}")
    echo "arkime_${ARKIME_VERSION}-1.${dist}_${arch}.deb"
}

# Stop before anything is changed if there is no Arkime package for this OS.
function require-arkime-os() {
    local deb
    deb=$(arkime-deb-name)
    if ! grep -qF "  $deb" "$ARKIME_CHECKSUMS"; then
        error-exit-message "No checksum for $deb in $ARKIME_CHECKSUMS (unsupported OS?)."
    fi
}

# Download the pinned Arkime package, check it against files/arkime.sha256
# and install it with its dependencies.
function install-arkime-deb() {
    local deb tmp_dir checksum
    deb=$(arkime-deb-name)
    require-arkime-os
    checksum=$(awk -v f="$deb" '$2 == f' "$ARKIME_CHECKSUMS")
    tmp_dir=$(mktemp -d)
    curl -fsSL -o "$tmp_dir/$deb" \
        "https://github.com/arkime/arkime/releases/download/v${ARKIME_VERSION}/${deb}" ||
        error-exit-message "Couldn't download $deb."
    if ! (cd "$tmp_dir" && echo "$checksum" | sha256sum --check --status); then
        rm -rf "$tmp_dir"
        error-exit-message "SHA256 mismatch for $deb."
    fi
    apt-noninteractive -y install "$tmp_dir/$deb" >> "$LOG" 2>&1
    rm -rf "$tmp_dir"
}

# Packages needed by Arkime itself and to run nfa.
function install-arkime-dependencies() {
    apt-noninteractive -y -qq install default-jre screen >> "$LOG" 2>&1
}

# Replace the regular expression $2 with the text $3 in file $1. Stop if
# there is nothing to replace, unless it's already done, since sed ignores that.
function replace-in-file() {
    if sudo grep -q -e "$2" "$1"; then
        sudo sed -i -e "s,$2,$3," "$1"
    elif ! sudo grep -qF -e "$3" "$1"; then
        error-exit-message "Can't find \"$2\" in $1. Has it changed in Arkime $ARKIME_VERSION?"
    fi
}

# Answer the questions in Arkime's Configure script.
function patch-arkime-configure() {
    replace-in-file "$1" "ARKIME_INET=not-set" "ARKIME_INET=no"
    replace-in-file "$1" "ARKIME_INSTALLELASTICSEARCH=not-set" "ARKIME_INSTALLELASTICSEARCH=yes"
    replace-in-file "$1" "^ *read -r ARKIME_ELASTICSEARCH_" "echo | read -r ARKIME_ELASTICSEARCH_"
}

# Change the config.ini created by Configure.
function patch-arkime-config() {
    replace-in-file "$1" "^#includes=" "includes=/opt/arkime/etc/config-local.ini"
    replace-in-file "$1" "^# plugins=tagger.so; netflow.so" "plugins=suricata.so; wise.so; tagger.so"
    replace-in-file "$1" "^# viewerPlugins=wise.js" "viewerPlugins=wise.js"
    replace-in-file "$1" "^#uploadCommand=" "uploadCommand="
    replace-in-file "$1" "^#geoLite2" "geoLite2"
}

# Download the files with MAC vendors and IP registries. Capture doesn't start
# without oui.txt. The script also runs geoipupdate and fails if there is no
# Maxmind key, so check for the file instead of the exit status.
function update-arkime-data() {
    info-message "Download data files for Arkime."
    # shellcheck disable=SC2024
    sudo /opt/arkime/bin/arkime_update_geo.sh >> "$LOG" 2>&1 || true
    if [[ ! -s /opt/arkime/etc/oui.txt ]]; then
        error-exit-message "Couldn't download /opt/arkime/etc/oui.txt, needed by Arkime capture."
    fi
}

function wait-for-elasticsearch() {
    for _ in $(seq 60); do
        if curl -fsS http://127.0.0.1:9200/_cluster/health > /dev/null 2>&1; then
            return 0
        fi
        sleep 5
    done
    error-exit-message "Elasticsearch didn't start within 5 minutes."
}

function install-arkime-common() {
    if [[ ! -e ~/.config/.arkime ]]; then
        info-message "Start installation of Arkime."
        read-arkime-admin-password

        install-arkime-dependencies
        install-arkime-deb

        {
            echo '[default]'
            echo "caTrustFile=/etc/ssl/certs/ca-certificates.crt"
            echo "cronQueries=true"
            echo "magicMode=both"
            echo "maxReqBody=0"
            echo "parseCookieValue=true"
            echo "parseDNSRecordAll=true"
            echo "parseHTTPHeaderRequestAll=true"
            echo "parseHTTPHeaderResponseAll=true"
            echo "parseHTTPHeaderValueMaxLen=1048576"
            echo "parseQSValue=true"
            echo "parseSMB=true"
            echo "parseSMTP=true"
            echo "parseSMTPHeaderAll=true"
            echo "queryAllIndices=true"
            echo "readTruncatedPackets=true"
            echo "spiDataMaxIndices=1048576"
            echo "supportSha256=true"
            echo "suricataAlertFile=/var/log/suricata/eve.json"
            echo "suricataExpireMinutes=10512000"
            echo "turnOffGraphDays=36500"
            echo "wiseHost=127.0.0.1"
            echo ""
            echo "[headers-http-request]"
            echo "referer=type:string;count:true;unique:true"
            echo ""
            echo "[headers-http-response]"
            echo "location=type:string"
            echo "server=type:string"
        } | sudo tee /opt/arkime/etc/config-local.ini > /dev/null
        sudo chown "$USER:$(id -gn)" /opt/arkime/etc/config-local.ini

        info-message "Change defaults for Configure script for Arkime"
        ARKIME_INTERFACE=$(ip route show default | awk '{print $5; exit}')
        # Used by Arkime to encrypt passwords and S2S traffic, never typed.
        ARKIME_PASSWORD=$(random-password)
        ARKIME_ELASTICSEARCH="http://localhost:9200"
        export ARKIME_INTERFACE ARKIME_PASSWORD ARKIME_ELASTICSEARCH
        patch-arkime-configure /opt/arkime/bin/Configure
        {
            info-message "Run Configure for Arkime"
            echo "$ARKIME_INTERFACE" | sudo -E /opt/arkime/bin/Configure
            info-message "Run Configure for Arkime --wise"
            sudo -E /opt/arkime/bin/Configure --wise
            info-message "Run Configure for Arkime --cont3xt"
            sudo -E /opt/arkime/bin/Configure --cont3xt
        } >> "$LOG" 2>&1
        patch-arkime-config /opt/arkime/etc/config.ini
        update-arkime-data

        info-message "Start elasticsearch.service"
        # shellcheck disable=SC2024
        sudo systemctl enable --now elasticsearch.service >> "$LOG" 2>&1
        wait-for-elasticsearch
        info-message "Init elasticsearch.service"
        echo "INIT" | /opt/arkime/db/db.pl http://127.0.0.1:9200 init
        info-message "Add users admin and api to arkime"
        /opt/arkime/bin/arkime_add_user.sh admin "Admin User" "$ARKIME_ADMIN_PASSWORD" --admin --email >> "$LOG" 2>&1
        /opt/arkime/bin/arkime_add_user.sh api "API account" "$(arkime-api-password)" --email >> "$LOG" 2>&1
        info-message "The api user's password is in ~/.config/arkime-api-password."

        info-message "Create bin directory and add start-arkime.sh script."
        mkdir -p ~/bin
        cp "$REPO_DIR/files/start-arkime.sh" ~/bin/start-arkime.sh
        cp "$REPO_DIR/files/download-test-pcaps.sh" ~/bin/download-test-pcaps.sh
        cp "$REPO_DIR/files/add-pcaps.sh" ~/bin/add-pcaps.sh
        sudo cp "$REPO_DIR/files/wise.ini" /opt/arkime/etc/wise.ini
        # shellcheck disable=SC2024
        sudo systemctl restart arkimewise.service >> "$LOG" 2>&1
        local file
        for file in valueactions-nfa.ini valueactions-otx.ini valueactions-spur.ini valueactions-virustotal.ini; do
            sudo cp "$REPO_DIR/files/$file" "/opt/arkime/etc/$file"
        done

        info-message "Enable and start arkimeviewer."
        # shellcheck disable=SC2024
        sudo systemctl enable --now arkimeviewer.service >> "$LOG" 2>&1
        # Configure starts it before Elasticsearch, and then it just exits.
        # shellcheck disable=SC2024
        sudo systemctl restart arkimecont3xt.service >> "$LOG" 2>&1

        mkdir -p ~/.config
        touch ~/.config/.arkime
        info-message "Arkime installation finished."
        cd || exit
    fi
}

# Upgrade Arkime when ARKIME_VERSION is newer than the installed package.
function update-arkime() {
    local installed
    # shellcheck disable=SC2016
    installed=$(dpkg-query -W -f='${Version}' arkime 2> /dev/null || true)
    if [[ -n "$installed" ]] && dpkg --compare-versions "$installed" ge "${ARKIME_VERSION}-1"; then
        info-message "Arkime $installed is already installed."
        return
    fi
    info-message "Upgrade Arkime from ${installed:-nothing} to $ARKIME_VERSION."
    install-arkime-deb
    # shellcheck disable=SC2024
    sudo systemctl restart arkimewise.service arkimeviewer.service >> "$LOG" 2>&1
    if systemctl is-active --quiet arkimecapture.service; then
        sudo systemctl restart arkimecapture.service
    fi
    info-message "If the release notes ask for a database upgrade, run:"
    info-message "/opt/arkime/db/db.pl http://127.0.0.1:9200 upgrade"
}

# Suricata
function install-suricata() {
    if [[ ! -e ~/.config/.suricata ]]; then
        info-message "Start installation of Suricata."
        {
            # The OISF PPA only exists for Ubuntu, Debian uses its own package.
            # Debian 12 only has it in backports.
            if [[ "$(os-id)" == "ubuntu" ]]; then
                # Has add-apt-repository, missing in minimal installations.
                apt-noninteractive -y -qq install software-properties-common
                sudo add-apt-repository -y -u ppa:oisf/suricata-stable
                apt-noninteractive -y -qq install suricata
            elif [[ "$(os-codename)" == "bookworm" ]]; then
                echo "deb http://deb.debian.org/debian bookworm-backports main" |
                    sudo tee /etc/apt/sources.list.d/remnux-tools-backports.list
                apt-noninteractive update
                apt-noninteractive -y -qq -t bookworm-backports install suricata
            else
                apt-noninteractive -y -qq install suricata
            fi
            # First, since one invalid rule stops suricata-update.
            sudo cp "$REPO_DIR/files/disable.conf" /etc/suricata/disable.conf
            sudo cp "$REPO_DIR/files/suricata.yaml" /etc/suricata/suricata.yaml
            sudo cp "$REPO_DIR/files/update.yaml" /etc/suricata/update.yaml
            sudo suricata-update update-sources
            sudo suricata-update enable-source oisf/trafficid
            sudo suricata-update enable-source abuse.ch/sslbl-ja3
            sudo suricata-update enable-source abuse.ch/sslbl-blacklist
            sudo suricata-update enable-source et/open
            sudo suricata-update enable-source stamus/lateral
            sudo suricata-update enable-source tgreen/hunting
            sudo suricata-update enable-source etnetera/aggressive
            sudo suricata-update enable-source pawpatrules
            sudo suricata-update
        } >> "$LOG" 2>&1
        mkdir -p ~/.config
        touch ~/.config/.suricata
        info-message "Suricata installation finished."
    fi
}

function install-vmbin() {
    if [[ ! -d ~/src/vmbin ]]; then
        info-message "Installing vmbin"
        mkdir -p ~/src
        git clone --quiet https://github.com/reuteras/vmbin.git ~/src/vmbin >> "$LOG" 2>&1
        info-message "Done installing vmbin"
    fi
}
