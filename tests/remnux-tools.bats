#!/usr/bin/env bats
# Unit tests. Every test has its own $HOME and fake commands first in $PATH,
# so nothing is downloaded or installed. The fakes log their arguments to
# $CALLS.

# Every test runs in a subshell, and code for the fakes is in single quotes.
# shellcheck disable=SC2016,SC2030,SC2031

bats_require_minimum_version 1.5.0

setup() {
    REPO=$(cd "$BATS_TEST_DIRNAME/.." && pwd)
    export REPO
    export HOME="$BATS_TEST_TMPDIR/home"
    export CALLS="$BATS_TEST_TMPDIR/calls"
    export FAKES="$BATS_TEST_TMPDIR/fakes"
    export PATH="$FAKES:$PATH"
    export USER="${USER:-tester}"
    unset LOG WORKON_HOME ARKIME_ADMIN_PASSWORD
    mkdir -p "$HOME" "$FAKES"
    touch "$CALLS"

    # Commands that must never run for real.
    local command
    for command in apt-get curl git systemctl wget; do
        fake "$command" ''
    done
    # sudo runs the command, but only if it is a fake or harmless.
    fake sudo '
        while [[ "$1" == *=* || "$1" == --* ]]; do shift; done
        case "$1" in
        grep | sed) exec "$@" ;;
        *) [[ ! -x "$FAKES/${1##*/}" ]] || exec "$FAKES/${1##*/}" "${@:2}" ;;
        esac'
}

# fake <command> <script>
fake() {
    printf '#!/bin/bash\necho "%s $*" >> "$CALLS"\n%s\n' "$1" "$2" > "$FAKES/$1"
    chmod +x "$FAKES/$1"
}

# Run code the way the scripts do: common.sh, set -e and the error trap.
run-common() {
    run bash -c 'set -e; . "$REPO/bin/common.sh"; trap-errors; eval "$1"' _ "$1"
}

# git clone creates the directory, python3 -m virtualenv creates a pip that
# fails while $BATS_TEST_TMPDIR/pip-fails exists.
fake-python-tools() {
    fake git '[[ "$1" != clone ]] || mkdir -p "${@: -1}"'
    fake python3 '
        mkdir -p "$3/bin"
        printf "%s\n" "#!/bin/bash" "echo \"venv-pip \$*\" >> \"$CALLS\"" \
            "[[ ! -e \"'"$BATS_TEST_TMPDIR"'/pip-fails\" ]] || { echo no network; exit 1; }" \
            > "$3/bin/pip"
        chmod +x "$3/bin/pip"'
    fake pip ''
}

@test "python tools are installed in a virtualenv by run-one.sh" {
    fake-python-tools
    run "$REPO/bin/run-one.sh" install-pcodedmp
    [ "$status" -eq 0 ]
    grep -q "^python3 -m virtualenv $HOME/.virtualenvs/pcodedmp$" "$CALLS"
    grep -q "^venv-pip install oletools==" "$CALLS"
    run ! grep "^pip " "$CALLS"
}

@test "a failed python tool install is reported and retried" {
    fake-python-tools
    touch "$BATS_TEST_TMPDIR/pip-fails"
    run "$REPO/bin/run-one.sh" install-just-metadata
    [ "$status" -ne 0 ]
    [[ "$output" == *"no network"* ]]

    rm "$BATS_TEST_TMPDIR/pip-fails"
    run "$REPO/bin/run-one.sh" install-just-metadata
    [ "$status" -eq 0 ]
    [[ "$output" == *"Installed just-metadata."* ]]

    # And not installed again when it has succeeded.
    : > "$CALLS"
    run "$REPO/bin/run-one.sh" install-just-metadata
    [ "$status" -eq 0 ]
    [ ! -s "$CALLS" ]
}

@test "errors in redirected groups are shown to the user once" {
    run-common 'function f() { { echo details; false; } >> "$LOG" 2>&1; }; f; echo not reached'
    [ "$status" -eq 1 ]
    [[ "$output" == *'"false" failed with status 1 in f.'* ]]
    [[ "$output" == *"details"* ]]
    [[ "$output" != *"not reached"* ]]
    [ "$(grep -c "failed with status" <<< "$output")" -eq 1 ]
}

@test "handled errors are not reported" {
    run-common 'false || true; if false; then :; fi; echo done'
    [ "$status" -eq 0 ]
    [ "$output" = "done" ]
}

@test "chaosreader with the wrong checksum is not installed" {
    fake curl 'echo tampered > "$3"'
    run-common install-chaosreader
    [ "$status" -eq 1 ]
    [[ "$output" == *"SHA256 mismatch for chaosreader."* ]]
    [ ! -e "$HOME/src/bin/chaosreader" ]
}

@test "an Arkime package with the wrong checksum is not installed" {
    fake curl 'echo tampered > "$3"'
    run-common 'function arkime-deb-name() { echo "arkime_${ARKIME_VERSION}-1.ubuntu2404_amd64.deb"; }; install-arkime-deb'
    [ "$status" -eq 1 ]
    [[ "$output" == *"SHA256 mismatch for arkime_"* ]]
    run ! grep "^apt-get" "$CALLS"
}

@test "an OS without an Arkime package is refused" {
    run-common 'function arkime-deb-name() { echo arkime_unknown.deb; }; install-arkime-deb'
    [ "$status" -eq 1 ]
    [[ "$output" == *"No checksum for arkime_unknown.deb"* ]]
    run ! grep "^curl" "$CALLS"
}

@test "update-arkime only installs newer versions" {
    local installed expected
    for installed in 0.0.1-1:yes same:no 999.0.0-1:no; do
        expected="${installed#*:}"
        INSTALLED="${installed%:*}" run-common '
            [[ "$INSTALLED" != same ]] || INSTALLED="${ARKIME_VERSION}-1"
            function dpkg-query() { echo "$INSTALLED"; }
            function install-arkime-deb() { echo upgraded; }
            update-arkime'
        [ "$status" -eq 0 ]
        if [ "$expected" = yes ]; then
            [[ "$output" == *upgraded* ]]
        else
            [[ "$output" != *upgraded* ]]
        fi
    done
}

@test "update-geoip continues without a Maxmind key" {
    fake geoipupdate 'exit 1'
    run-common 'update-geoip; echo continued'
    [ "$status" -eq 0 ]
    [[ "$output" == *"geoipupdate failed"* ]]
    [[ "$output" == *"continued"* ]]
}

# install-remnux with a fake installer. $1 is the exit status of the
# installer, $2 the status of "systemctl is-active".
run-install-remnux() {
    fake systemctl "[[ \$1 != is-active ]] || exit $2"
    fake remnux "exit $1"
    run-common install-remnux
}

@test "ssh is started again when the REMnux installer fails" {
    run-install-remnux 3 0
    [ "$status" -eq 1 ]
    [[ "$output" == *"installer failed with status 3"* ]]
    grep -q "^systemctl stop ssh.service" "$CALLS"
    grep -q "^systemctl start ssh.service" "$CALLS"
    [ ! -e "$HOME/.config/.remnux" ]
}

@test "REMnux is installed on machines without ssh" {
    run-install-remnux 0 3
    [ "$status" -eq 0 ]
    run ! grep -E "^systemctl (stop|start)" "$CALLS"
    [ -e "$HOME/.config/.remnux" ]
    run ! grep "^curl" "$CALLS"
}

@test "a REMnux installer with the wrong checksum is not run" {
    fake remnux ''
    run-common 'REMNUX_INSTALLER_SHA256=0; install-remnux'
    [ "$status" -eq 1 ]
    [[ "$output" == *"SHA256 mismatch"* ]]
    [ ! -s "$CALLS" ]
}

@test "replace-in-file can run twice and stops if the text is gone" {
    export FILE="$BATS_TEST_TMPDIR/config.ini"
    echo "#uploadCommand=capture" > "$FILE"
    run-common 'for _ in 1 2; do replace-in-file "$FILE" "^#uploadCommand=" "uploadCommand="; done'
    [ "$status" -eq 0 ]
    [ "$(cat "$FILE")" = "uploadCommand=capture" ]

    echo "somethingElse=capture" > "$FILE"
    run-common 'replace-in-file "$FILE" "^#uploadCommand=" "uploadCommand="'
    [ "$status" -eq 1 ]
    [[ "$output" == *"Can't find"* ]]
}

@test "contrib is enabled once in Debian sources" {
    local apt="$BATS_TEST_TMPDIR/apt"
    mkdir -p "$apt/sources.list.d"
    printf '%s\n' "deb http://deb.debian.org/debian bookworm main non-free-firmware" \
        "deb http://security.debian.org/debian-security bookworm-security main" \
        "deb https://example.com/apt stable main" > "$apt/sources.list"
    printf '%s\n' "Suites: trixie" "Components: main" > "$apt/sources.list.d/debian.sources"
    export APT="$apt"
    run-common 'function os-codename() { echo bookworm; }
        apt-enable-contrib "$APT"; apt-enable-contrib "$APT"'
    [ "$status" -eq 0 ]
    [ "$(cat "$apt/sources.list")" = "deb http://deb.debian.org/debian bookworm main contrib non-free-firmware
deb http://security.debian.org/debian-security bookworm-security main contrib
deb https://example.com/apt stable main" ]
    [ "$(tail -n 1 "$apt/sources.list.d/debian.sources")" = "Components: main contrib" ]
}

@test "download-test-pcaps.sh uses the date in the URL and keeps other files" {
    mkdir -p "$HOME/Downloads"
    touch "$HOME/Downloads/mine.pcap.zip"
    fake wget 'touch "$2"'
    # The file name of this one doesn't have the day.
    fake unzip '[[ "$*" != *2021-07-traffic* ]]'
    run "$REPO/files/download-test-pcaps.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Couldn't unzip 2021-07-traffic-analysis-exercise.pcap.zip"* ]]
    grep -q -- "-P infected_20210714 .*/2021-07-traffic" "$CALLS"
    [ "$(grep -c "^unzip" "$CALLS")" -eq 10 ]
    [ -e "$HOME/Downloads/mine.pcap.zip" ]
}

@test "hex functions in .bashrc accept lower case" {
    command -v bc > /dev/null || skip "bc is not installed"
    # .bashrc returns early in non-interactive shells.
    run bash -c 'eval "$(sed -n "/^function/,/^}/p" "$REPO/.bashrc")"; hex-to-dec ff; hex-to-dec FF; hex-to-bin a'
    [ "$status" -eq 0 ]
    [ "$output" = "255
255
1010" ]
}

@test "setup scripts stop on an unsupported OS before using sudo" {
    local name
    for name in remnux arkime; do
        cp -R "$REPO/bin" "$REPO/files" "$BATS_TEST_TMPDIR"
        printf '%s\n' 'function os-id() { echo debian; }' 'function os-version() { echo 11; }' \
            'function arkime-deb-name() { echo arkime_unknown.deb; }' >> "$BATS_TEST_TMPDIR/bin/common.sh"
        run "$BATS_TEST_TMPDIR/bin/setup-$name.sh"
        [ "$status" -eq 1 ]
        [[ "$output" == *"REMnux only supports Ubuntu 24.04, this is debian 11."* ||
            "$output" == *"No checksum for arkime_unknown.deb"* ]]
        [ ! -s "$CALLS" ]
    done
}

# A copy of the repository with a real git remote. gh is fake: it keeps its
# state in files and "gh pr create" fails while pr-fails exists.
setup-tracker() {
    rm "$FAKES/git"
    export WORK="$BATS_TEST_TMPDIR/work" STATE="$BATS_TEST_TMPDIR/state"
    export REMOTE="$BATS_TEST_TMPDIR/remote.git" DEFAULT_BRANCH=main
    mkdir -p "$WORK/.github" "$STATE"
    cp -R "$REPO/bin" "$REPO/files" "$WORK"
    cp -R "$REPO/.github/scripts" "$WORK/.github"
    git init -q --bare "$REMOTE"
    git -C "$WORK" init -q -b main
    git -C "$WORK" add .
    git -C "$WORK" -c user.name=t -c user.email=t@example.com commit -q -m start
    printf '%s\n' '#!/usr/bin/env bash' 'CAST_VERSION="v9"' > "$STATE/installer"
    fake curl 'cp "$STATE/installer" "${@: -2:1}"'
    fake gh '
        case "$1 $2" in
        "pr list") cat "$STATE/pr" 2> /dev/null || true ;;
        "pr create")
            [[ ! -e "$STATE/pr-fails" ]] || exit 1
            echo OPEN > "$STATE/pr"
            ;;
        "issue list") cat "$STATE/issue" 2> /dev/null || true ;;
        "issue create") echo https://example.com/issues/7 | tee "$STATE/issue" ;;
        "run list") if [[ -e "$STATE/$4" ]]; then echo 1; else echo 0; fi ;;
        "workflow run")
            [[ ! -e "$STATE/$3-fails" ]] || exit 1
            touch "$STATE/$3"
            ;;
        esac'
}

# Every scheduled run has a new checkout.
run-tracker() {
    git -C "$WORK" checkout -q -f main
    git -C "$WORK" branch --list "remnux-installer/*" | xargs -r git -C "$WORK" branch -q -D
    : > "$CALLS"
    run "$WORK/.github/scripts/track-remnux-installer.sh"
}

@test "the installer tracker proposes a new installer and starts the tests" {
    setup-tracker
    run-tracker
    [ "$status" -eq 0 ]
    local sha branch
    sha=$(sha256sum "$STATE/installer" | cut -d ' ' -f 1)
    branch="remnux-installer/${sha:0:12}"
    git -C "$REMOTE" show "$branch:files/remnux-installer" | cmp - "$STATE/installer"
    git -C "$REMOTE" show "$branch:bin/common.sh" | grep -q "^REMNUX_INSTALLER_SHA256=\"$sha\"$"
    grep -q "^Closes #7$" "$CALLS"
    grep -q "^gh workflow run linter.yml --ref $branch$" "$CALLS"
    grep -q "^gh workflow run install-remnux.yml --ref $branch$" "$CALLS"

    # The next day there is nothing to do.
    run-tracker
    [ "$status" -eq 0 ]
    run ! grep -E "^gh (pr create|issue create|workflow run)" "$CALLS"
}

@test "the installer tracker continues after a failed run" {
    setup-tracker
    touch "$STATE/pr-fails"
    run-tracker
    [ "$status" -ne 0 ]
    [ ! -e "$STATE/linter.yml" ]

    rm "$STATE/pr-fails"
    run-tracker
    [ "$status" -eq 0 ]
    grep -q "^gh pr create" "$CALLS"
    grep -q "^gh workflow run" "$CALLS"
    run ! grep "^gh issue create" "$CALLS"
}

@test "the installer tracker starts a test that couldn't be started before" {
    setup-tracker
    touch "$STATE/install-remnux.yml-fails"
    run-tracker
    [ "$status" -ne 0 ]
    [ -e "$STATE/linter.yml" ]

    rm "$STATE/install-remnux.yml-fails"
    run-tracker
    [ "$status" -eq 0 ]
    [ "$(grep -c "^gh workflow run" "$CALLS")" -eq 1 ]
    grep -q "^gh workflow run install-remnux.yml" "$CALLS"
}

@test "the installer tracker doesn't propose a closed update again" {
    setup-tracker
    echo CLOSED > "$STATE/pr"
    run-tracker
    [ "$status" -eq 0 ]
    run ! grep -E "^gh (pr create|issue create|workflow run)" "$CALLS"
}

@test "the installer tracker does nothing if the installer is unchanged" {
    setup-tracker
    cp "$REPO/files/remnux-installer" "$STATE/installer"
    run-tracker
    [ "$status" -eq 0 ]
    [[ "$output" == *"unchanged"* ]]
    run ! grep "^gh" "$CALLS"
}

@test "setup-arkime.sh without a terminal needs ARKIME_ADMIN_PASSWORD" {
    cp -R "$REPO/bin" "$REPO/files" "$BATS_TEST_TMPDIR"
    echo 'function require-arkime-os() { :; }' >> "$BATS_TEST_TMPDIR/bin/common.sh"
    run "$BATS_TEST_TMPDIR/bin/setup-arkime.sh" < /dev/null
    [ "$status" -eq 1 ]
    [[ "$output" == *"Set ARKIME_ADMIN_PASSWORD"* ]]
    [ ! -s "$CALLS" ]
}

@test "install-geoip doesn't open an editor without a terminal" {
    fake vim ''
    fake geoipupdate ''
    fake dpkg 'exit 1'
    run-common 'function os-id() { echo ubuntu; }; install-geoip < /dev/null'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Add your Maxmind key"* ]]
    run ! grep -E "^(vim|geoipupdate)" "$CALLS"
}
