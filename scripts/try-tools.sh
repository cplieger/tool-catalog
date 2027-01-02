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
REPO="${GITHUB_REPOSITORY:-escarcelle/tool-catalog}"
PART="${PART:-$(($(date -u +%s) / 86400 % 28 + 1))}"
ALSO="${ALSO:-}"

# The tools that failed before are tried every day, until they install.
open=$(curl --fail --silent --show-error --retry 5 --retry-all-errors --header @- \
  "https://api.github.com/repos/${REPO}/issues?state=open&labels=broken-tools&creator=github-actions%5Bbot%5D" \
  <<<"Authorization: Bearer ${GH_TOKEN:-}" | jq -r '.[0].body // ""')
named=$(sed -n 's/^<!-- tries: \(.*\) -->\r\{0,1\}$/\1/p' <<<"$open" | jq -r '[.[].name | select(test("^[A-Za-z0-9@][A-Za-z0-9@._/-]*$"))] | join(",")' 2>/dev/null || true)

curl --fail --silent --show-error --location --retry 5 --retry-all-errors --output tool-catalog.json \
  "https://github.com/${REPO}/releases/latest/download/tool-catalog.json"
GITHUB_TOKEN="${GH_TOKEN:-}" go run "github.com/cplieger/toolbelt/${TOOLCATALOG_VERSION%%.*}/cmd/toolcatalog@${TOOLCATALOG_VERSION}" \
  try -catalog tool-catalog.json -part "$PART" -parts 28 -also "${ALSO},${named}" -for 200m -out tries.json
