#!/bin/bash
# Check a new installation from bin/setup-arkime.sh. Imports a small pcap file,
# so only run it on a disposable machine. Needs ARKIME_ADMIN_PASSWORD.

set -e

# shellcheck source=/dev/null
. "$(dirname "$0")/../bin/common.sh"
trap-errors

VIEWER="http://127.0.0.1:8005"

# retry <command>: run it until it succeeds, for at most a minute.
function retry() {
    for _ in $(seq 20); do
        if "$@" > /dev/null 2>&1; then
            return 0
        fi
        sleep 3
    done
    error-exit-message "Gave up after a minute: $*"
}

# viewer <user> <password> <path>
function viewer() {
    curl -fsS --max-time 10 --digest --config - "$VIEWER$3" <<< "user = \"$1:$2\""
}

function admin-can-log-in() {
    viewer admin "$ARKIME_ADMIN_PASSWORD" /api/user | jq -e '.userId == "admin"'
}

function pcap-is-imported() {
    viewer admin "$ARKIME_ADMIN_PASSWORD" "/api/sessions?date=-1&expression=tags%3D%3Dimport" |
        jq -e '.recordsFiltered > 0'
}

info-message "Run start-arkime.sh."
~/bin/start-arkime.sh >> "$LOG" 2>&1

info-message "Check the services."
for service in elasticsearch arkimeviewer arkimewise arkimecont3xt suricata; do
    retry systemctl is-active "$service.service"
done
retry curl -fsS http://127.0.0.1:8081/

info-message "Check nfa."
retry curl -fsS http://127.0.0.1:5001/

info-message "Check the users."
retry admin-can-log-in
viewer api "$(arkime-api-password)" /api/user | jq -e '.userId == "api"' > /dev/null
if viewer admin wrong-password /api/user > /dev/null 2>&1; then
    error-exit-message "The viewer accepts a wrong password."
fi

info-message "Import a pcap file."
tmp_dir=$(mktemp -d)
trap 'sudo rm -rf "$tmp_dir"' EXIT
# Arkime and Suricata read the file as other users.
chmod 755 "$tmp_dir"
# shellcheck disable=SC2024
sudo tshark -q -i lo -f "tcp port 8081" -a duration:8 -w - > "$tmp_dir/test.pcap" 2>> "$LOG" &
sleep 4
curl -fsS http://127.0.0.1:8081/ > /dev/null
wait "$!"
~/bin/add-pcaps.sh "$tmp_dir/test.pcap" >> "$LOG" 2>&1
retry pcap-is-imported

info-message "Arkime works."
