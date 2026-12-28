#!/bin/bash
# Keep one issue that names the tools which could not be installed. The report it
# reads comes from a job that ran other people's programs, so nothing in it is
# trusted. Without a report of the right form the run broke off, and the issue says
# so and keeps what it named.
#
# Environment:
#   GH_TOKEN   (required) may write issues
#   TRIES      (optional) the report, tries.json when empty
#   RUN_URL    (optional) the run, for the line about one that broke off
#   DRY_RUN=1  (optional) print the issue instead
set -euo pipefail

REPO="${GITHUB_REPOSITORY:-cplieger/tool-catalog}"
DRY_RUN="${DRY_RUN:-0}"
TRIES="${TRIES:-tries.json}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TITLE="Tools that cannot be installed"
LABEL="broken-tools"

issue=$(gh issue list --repo "$REPO" --label "$LABEL" --state open --limit 1 --json number,body --jq '.[0] // {}')
number=$(jq -r '.number // ""' <<<"$issue")
before=$(jq -r '.body // ""' <<<"$issue" | sed -n 's/^<!-- tries: \(.*\) -->\r\{0,1\}$/\1/p')
jq -e 'type == "array"' >/dev/null 2>&1 <<<"$before" || before='[]'
broken=""
report='{"tools": []}'
if [ -f "$TRIES" ] && [ ! -L "$TRIES" ] && [ "$(stat -c %s "$TRIES")" -le 1000000 ] && jq -e '
    def text: . == null or type == "string";
    (.tools | type) == "array" and (.tools | length) <= 300 and all(.tools[];
      (.name | type == "string" and test("^[A-Za-z0-9@][A-Za-z0-9@._/-]{0,99}$"))
      and (.source | text) and (.version | text) and (.error | text))' >/dev/null 2>&1 <"$TRIES"; then
  report=$(cat "$TRIES")
else
  broken="**The run of $(date -u +%F) broke off, so nothing was tried.** ${RUN_URL:-}"
fi
known=$(sed -e '/^#/d' -e 's/:.*//' "$ROOT/not-installable.txt" | jq -R . | jq -s .)

# What was tried today replaces what is known of it, and the day it began stays.
after=$(jq -n --argjson before "$before" --argjson known "$known" --arg today "$(date -u +%F)" --argjson tries "$report" '
  def words: gsub("[\\p{Cc}\\p{Cf}]"; " ") | gsub("[`|<>]"; "'"'"'") | gsub(" +"; " ") | .[0:200];
  ($before | map({key: .name, value: .}) | from_entries) as $was
  | ($tries.tools | map(.name)) as $tried
  | ($before | map(select(.name as $n | $tried | index($n) | not)))
    + ($tries.tools | map(select(.error != null) | {
        name, source: (.source // "" | words), version: (.version // "" | words), error: (.error | words),
        since: ($was[.name].since // $today)
      }))
  | map(select(.name as $n | $known | index($n) | not)) | sort_by(.name)')
count=$(jq length <<<"$after")

if [ "$count" = 0 ] && [ -z "$broken" ]; then
  echo "report-tries: every tool that was tried can be installed"
  if [ -n "$number" ] && [ "$DRY_RUN" != 1 ]; then
    gh issue close "$number" --repo "$REPO" --comment "Every tool named here can be installed again."
  fi
  exit 0
fi

body=$(jq -r --arg broken "$broken" '
  (if $broken == "" then empty else $broken, "" end),
  "toolbelt could not install these tools of the catalog, or did not get to them. A run every day tries a 28th of the catalog and each tool named here, and takes a tool off the list as soon as it installs.",
  "",
  "| Tool | Source | Version | Since | Why |",
  "| --- | --- | --- | --- | --- |",
  (.[] | "| `\(.name)` | `\(.source)` | `\(.version | if . == "" then "none" else . end)` | \(.since) | `\(.error)` |"),
  "",
  "A tool that cannot be installed for good goes into `not-installable.txt` with its reason.",
  "",
  "<!-- tries: \(tojson) -->"' <<<"$after")

if [ "$DRY_RUN" = 1 ]; then
  printf '%s\n' "$body"
elif [ -n "$number" ]; then
  gh issue edit "$number" --repo "$REPO" --body-file - <<<"$body"
else
  gh label create "$LABEL" --repo "$REPO" --description "Tools of the catalog that toolbelt cannot install" --force
  gh issue create --repo "$REPO" --title "$TITLE" --label "$LABEL" --body-file - <<<"$body"
fi
