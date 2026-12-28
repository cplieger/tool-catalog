#!/bin/bash
# Install a 28th of the published catalog's tools for real, the one whose turn is
# today, and those the open issue names. Writes tries.json.
#
# Environment:
#   TOOLCATALOG_VERSION  (required) toolbelt tag whose toolcatalog runs
#   PART                 (optional) which part, 1 to 28, instead of today's
#   ALSO                 (optional) more tools, separated by commas
#   GH_TOKEN             reads the issue, and raises GitHub's limit for the lookups
set -euo pipefail

TOOLCATALOG_VERSION="${TOOLCATALOG_VERSION:?set TOOLCATALOG_VERSION (toolbelt tag, e.g. v3.0.1)}"
REPO="${GITHUB_REPOSITORY:-cplieger/tool-catalog}"
PART="${PART:-$((10#$(date -u +%d)))}"
ALSO="${ALSO:-}"

if ! [[ "$PART" =~ ^[0-9]+$ ]] || [ "$PART" -gt 28 ]; then
  echo "try-tools: nothing to do on day ${PART}, the catalog has 28 parts"
  jq -n '{catalog: "", tools: []}' >tries.json
  exit 0
fi
# The tools that failed before are tried every day, until they install.
open=$(gh issue list --repo "$REPO" --label broken-tools --state open --limit 1 --json body --jq '.[0].body // ""')
named=$(sed -n 's/^<!-- tries: \(.*\) -->\r\{0,1\}$/\1/p' <<<"$open" | jq -r '[.[].name | select(test("^[A-Za-z0-9@][A-Za-z0-9@._/-]*$"))] | join(",")' 2>/dev/null || true)

curl --fail --silent --show-error --location --retry 5 --retry-all-errors --output tool-catalog.json \
  "https://github.com/${REPO}/releases/latest/download/tool-catalog.json"
GITHUB_TOKEN="${GH_TOKEN:-}" go run "github.com/cplieger/toolbelt/${TOOLCATALOG_VERSION%%.*}/cmd/toolcatalog@${TOOLCATALOG_VERSION}" \
  try -catalog tool-catalog.json -part "$PART" -parts 28 -also "${ALSO},${named}" -out tries.json
