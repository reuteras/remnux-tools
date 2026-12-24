#!/bin/bash
# Regenerate files/arkime.sha256 for ARKIME_VERSION in bin/common.sh from the
# SHA256 digests GitHub publishes for the release assets. Renovate normally
# does this itself (scripts/arkime-checksums.js in renovate-config-github);
# run this after changing ARKIME_VERSION by hand or if Renovate failed.
# Needs the GitHub CLI (gh).

set -euo pipefail

REPO_DIR=$(cd "$(dirname "$0")/.." && pwd)
version=$(sed -n 's/^ARKIME_VERSION="\(.*\)"$/\1/p' "$REPO_DIR/bin/common.sh")
if [[ -z "$version" ]]; then
    echo "Could not find ARKIME_VERSION in bin/common.sh." >&2
    exit 1
fi

checksums=$(gh api "repos/arkime/arkime/releases/tags/v${version}" \
    --jq '.assets[] | select(.name | test("^arkime_.*\\.deb$")) | select(.digest != null)
        | "\(.digest | ltrimstr("sha256:"))  \(.name)"' | sort -k 2)
if [[ -z "$checksums" ]]; then
    echo "No Arkime packages with digests found for v${version}." >&2
    exit 1
fi

echo "$checksums" > "$REPO_DIR/files/arkime.sha256"
echo "Updated files/arkime.sha256 for Arkime ${version}."
