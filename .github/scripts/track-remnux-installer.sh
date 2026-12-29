#!/bin/bash
# Propose an update of files/remnux-installer when upstream has a new version.
# Run by .github/workflows/remnux-installer.yml. Every step checks if it's
# already done, so if a run fails halfway the next one continues.

set -euo pipefail

INSTALLER_URL="https://REMnux.org/remnux"
INSTALLER_FILE="files/remnux-installer"
COMMON_SH="bin/common.sh"
REMOTE="${REMOTE:-https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git}"

cd "$(dirname "$0")/../.."

function error-exit() {
    echo "::error::$*"
    exit 1
}

function cast-version() {
    sed -n 's/^CAST_VERSION="\(.*\)"$/\1/p' "$1"
}

# A PR created with GITHUB_TOKEN doesn't start any workflows, but the token can
# start them with workflow_dispatch. Without the linter the required check
# "Checks passed" never runs. install-remnux.yml tests the new installer. Does
# nothing for a workflow that has run for the branch.
function start-workflows() {
    local workflow runs
    for workflow in linter.yml install-remnux.yml; do
        runs=$(gh run list --workflow "$workflow" --branch "$branch" --json databaseId --jq length)
        if [[ "$runs" == 0 ]]; then
            gh workflow run "$workflow" --ref "$branch"
            echo "Started $workflow for $branch."
        fi
    done
}

new_file=$(mktemp)
curl --fail --silent --show-error --location --retry 3 \
    --output "$new_file" "$INSTALLER_URL"

# Guard against error pages being served with HTTP 200.
if [[ "$(head -n 1 "$new_file")" != "#!/usr/bin/env bash" ]]; then
    head -c 300 "$new_file"
    error-exit "Downloaded file does not look like the REMnux installer."
fi

new_sha=$(sha256sum "$new_file" | cut -d ' ' -f 1)
old_sha=$(sed -n 's/^REMNUX_INSTALLER_SHA256="\([0-9a-f]\{64\}\)"$/\1/p' "$COMMON_SH")
if [[ -z "$old_sha" ]]; then
    error-exit "Could not find REMNUX_INSTALLER_SHA256 in $COMMON_SH."
fi
if [[ "$new_sha" == "$old_sha" ]]; then
    echo "REMnux installer unchanged ($old_sha)."
    exit 0
fi

branch="remnux-installer/${new_sha:0:12}"
pr_state=$(gh pr list --head "$branch" --state all --json state --jq '.[0].state // ""')
if [[ -n "$pr_state" ]]; then
    echo "Update to $new_sha already proposed on branch $branch ($pr_state)."
    [[ "$pr_state" != "OPEN" ]] || start-workflows
    exit 0
fi

old_cast=$(cast-version "$INSTALLER_FILE")
new_cast=$(cast-version "$new_file")
cp "$new_file" "$INSTALLER_FILE"
chmod 755 "$INSTALLER_FILE"
sed -i "s/^REMNUX_INSTALLER_SHA256=\"$old_sha\"$/REMNUX_INSTALLER_SHA256=\"$new_sha\"/" "$COMMON_SH"
diff_stat=$(git diff --stat -- "$INSTALLER_FILE")

if [[ -z "$(git ls-remote --heads "$REMOTE" "$branch")" ]]; then
    git config user.name "github-actions[bot]"
    git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
    git checkout -b "$branch"
    git add "$INSTALLER_FILE" "$COMMON_SH"
    git commit -m "Update REMnux installer to ${new_sha:0:12}"
    git push "$REMOTE" "$branch"
fi

summary=$(printf '%s\n' \
    "The REMnux installer at $INSTALLER_URL has changed." \
    "" \
    "| | Old | New |" \
    "|---|---|---|" \
    "| SHA256 | \`$old_sha\` | \`$new_sha\` |" \
    "| Cast version | \`${old_cast:-unknown}\` | \`${new_cast:-unknown}\` |" \
    "" \
    '```' \
    "$diff_stat" \
    '```')

issue_title="REMnux installer changed (${new_sha:0:12})"
issue_url=$(gh issue list --state open --limit 200 --json title,url \
    --jq "[.[] | select(.title == \"$issue_title\")][0].url // \"\"")
if [[ -z "$issue_url" ]]; then
    issue_url=$(gh issue create \
        --title "$issue_title" \
        --body "$(printf '%s\n\n%s\n' "$summary" \
            "Until the PR is merged, \`install-remnux\` uses the old installer.")")
fi

gh pr create \
    --base "$DEFAULT_BRANCH" \
    --head "$branch" \
    --title "Update REMnux installer to ${new_sha:0:12}" \
    --body "$(printf '%s\n\n%s\n\n%s\n' "$summary" \
        "Review the full diff of \`$INSTALLER_FILE\` (download URLs, Cast version and checksums) before merging. Also wait for \"Install and test REMnux\", which installs REMnux with the new installer. It isn't a part of the required check." \
        "Closes #${issue_url##*/}")"
start-workflows
