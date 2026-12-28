#!/bin/bash
# Keep one issue that names the tools which could not be installed. The report it
# reads comes from a job that ran other people's programs, so nothing in it is
# trusted. Without a report of the right form it fails and leaves the issue alone.
#
# Environment:
#   GH_TOKEN   (required) may write issues
#   TRIES      (optional) the report, tries.json when empty
#   DRY_RUN=1  (optional) print the issue instead
set -euo pipefail

REPO="${GITHUB_REPOSITORY:-cplieger/tool-catalog}"
DRY_RUN="${DRY_RUN:-0}"
TRIES="${TRIES:-tries.json}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TITLE="Tools that cannot be installed"
LABEL="broken-tools"

if ! [ -f "$TRIES" ] || [ -L "$TRIES" ] || [ "$(stat -c %s "$TRIES")" -gt 1000000 ] || ! jq -e '
    def text: . == null or type == "string";
    (.tools | type) == "array" and (.tools | length) <= 300 and all(.tools[];
      (.name | type == "string" and test("^[A-Za-z0-9@][A-Za-z0-9@._/-]{0,99}\\z"))
      and (.source | text) and (.version | text) and (.error | text))' >/dev/null 2>&1 <"$TRIES"; then
  echo "report-tries: ${TRIES} is no report of a trial, so the issue stays as it is" >&2
  exit 1
fi

issue=$(gh api -X GET "repos/${REPO}/issues" -f state=open -f labels="$LABEL" -f creator='github-actions[bot]' --jq '.[0] // {}')
number=$(jq -r '.number // ""' <<<"$issue")
before=$(jq -r '.body // ""' <<<"$issue" | sed -n 's/^<!-- tries: \(.*\) -->\r\{0,1\}$/\1/p')
jq -e 'type == "array"' >/dev/null 2>&1 <<<"$before" || before='[]'
known=$(sed -e '/^#/d' -e 's/:.*//' "$ROOT/not-installable.txt" | jq -R . | jq -s .)

# When most of today's tools fail, the machine or the network is at fault and no tool
# is: once GitHub's own API could not be reached from the machine the run was given.
# The tools the issue names already are left out, since they fail every day.
today=$(jq --argjson before "$before" '[.tools[] | select(.name as $n | $before | any(.name == $n) | not)]' "$TRIES")
read -r tried broken < <(jq -r '[length, ([.[] | select(.error != null)] | length)] | @tsv' <<<"$today")
if [ "$broken" -ge 5 ] && [ $((broken * 2)) -gt "$tried" ]; then
  why=$(jq -r 'first(.[].error // empty) | gsub("[\\p{Cc}\\p{Cf}]"; " ") | .[0:300]' <<<"$today")
  echo "report-tries: ${broken} of ${tried} tools failed, the first with \"${why}\". The run is at fault, so the issue stays as it is" >&2
  exit 1
fi

# Every tool the issue names was tried again, so what failed now is the whole list.
failed=$(jq -n --argjson before "$before" --argjson known "$known" --arg today "$(date -u +%F)" --slurpfile tries "$TRIES" '
  def words: gsub("[\\p{Cc}\\p{Cf}]"; " ") | gsub("[`|<>]"; "'"'"'") | gsub(" +"; " ") | .[0:120];
  ($before | map({key: .name, value: .since}) | from_entries) as $since
  | [$tries[0].tools[] | select(.error != null) | select(.name as $n | $known | index($n) | not) | {
      name, source: (.source // "" | words), version: (.version // "" | words), error: (.error | words),
      since: ($since[.name] // $today)
    }] | sort_by(.name)')

if [ "$(jq length <<<"$failed")" = 0 ]; then
  echo "report-tries: every tool that was tried can be installed"
  if [ -n "$number" ] && [ "$DRY_RUN" != 1 ]; then
    gh issue close "$number" --repo "$REPO" --comment "No tool is on this list any more."
  fi
  exit 0
fi

body=$(jq -r '
  "toolbelt could not install these tools of the catalog, or did not get to them. A run every day tries a 28th of the catalog and each tool named here, and takes a tool off the list as soon as it installs.",
  "",
  "| Tool | Source | Version | Since | Why |",
  "| --- | --- | --- | --- | --- |",
  (.[] | "| `\(.name)` | `\(.source)` | `\(.version | if . == "" then "none" else . end)` | \(.since) | `\(.error)` |"),
  "",
  "A tool that cannot be installed for good goes into `not-installable.txt` with its reason.",
  "",
  "<!-- tries: \(map({name, since}) | tojson) -->"' <<<"$failed")

if [ "$DRY_RUN" = 1 ]; then
  printf '%s\n' "$body"
elif [ -n "$number" ]; then
  gh issue edit "$number" --repo "$REPO" --body-file - <<<"$body"
else
  gh label create "$LABEL" --repo "$REPO" --description "Tools of the catalog that toolbelt cannot install" --force
  gh issue create --repo "$REPO" --title "$TITLE" --label "$LABEL" --body-file - <<<"$body"
fi
