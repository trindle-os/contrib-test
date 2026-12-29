#!/bin/bash
# Rewrites the pinned "Waiting for Charlie" issue once a day, after the hour in
# rules.json, and posts the same text as a comment so GitHub emails it; the
# previous day's comment is deleted so the issue stays short.
# Usage: summary.sh TASKS_JSON   (CONTRIB_SUMMARY_NOW=1 writes it at once)
# shellcheck source=tools/contrib/lib.sh
. "$(dirname "$0")/lib.sh"
tasks=${1:-[]}
today=$(date -u -d "@$now" +%F)
hour=$(date -u -d "@$now" +%-H)
title=$(conf .summary_title)

current=$(gh api -X GET "repos/$repo/issues" -f creator="$bot" -f state=open -f per_page=100 --paginate \
  --jq ".[] | select(.body // \"\" | contains(\"$(marker summary)\")) | {number, body}" | jq -c -s ".[0] // empty")
written=""
[ -z "$current" ] || written=$(jq -r '(.body | capture("contrib:summary-date:(?<d>[0-9-]+)").d)? // ""' <<<"$current")
if [ "${CONTRIB_SUMMARY_NOW:-}" != 1 ]; then
  [ "$written" != "$today" ] && [ "$hour" -ge "$(conf .summary_hour_utc)" ] || exit 0
fi

since=$(date -u -d "@$((now - 86400))" +%Y-%m-%dT%H:%M:%SZ)
recent=$(gh api -X GET "repos/$repo/issues/comments" -f since="$since" -f per_page=100 --paginate \
  --jq ".[] | select(.user.login == \"$bot\") | .body" | jq -R -s -c 'split("\n")')
ready=$(gh api -X GET "repos/$repo/issues" -f labels="$(label charlie)" -f state=open -f per_page=100 --paginate \
  --jq '.[] | select(.pull_request != null) | "- [#\(.number)](\(.html_url)) \(.title), from @\(.user.login)"')
reports=$(for kind in report idea; do
  gh api -X GET "repos/$repo/issues" -f labels="$(label $kind)" -f state=open -f since="$since" -f per_page=100 --paginate \
    --jq ".[] | select((.created_at | fromdateiso8601) >= $((now - 86400))) | \"- [#\\(.number)](\\(.html_url)) \\(.title)\""
done)
soon=$(jq -r '.[] | select(.soon and .action != "free" and .action != "hold") | "- [#\(.number)](\(.url)) \(.title), held by @\(.assignees[0])"' <<<"$tasks")
trusted=$(jq -r '.[] | capture("contrib:trusted:(?<w>[^ ]+) -->") | "- @\(.w)"' <<<"$recent" | sort -u)
blocked=$(jq -r '.[] | capture("contrib:blocked:(?<w>[^:]+):(?<how>[^ ]+) -->")
  | if .how == "permanent" then "- @\(.w), for good: [block on GitHub](https://github.com/\(.w))"
    else "- @\(.w), for \(.how) days" end' <<<"$recent" | sort -u)

text=""
section() { text+="### $1"$'\n\n'"${2:-None}"$'\n\n'; }
section "Ready for a yes or no" "$ready"
section "New reports and ideas" "$reports"
section "Tasks about to be freed" "$soon"
section "Newly trusted" "$trusted"
section "Newly blocked" "$blocked"
body="$(marker summary) $(marker "summary-date:$today")
$text"

if [ -z "$current" ]; then
  number=$(gh api "repos/$repo/issues" -f title="$title" -f body="$body" --jq .number)
  node=$(gh api "repos/$repo/issues/$number" --jq .node_id)
  gql -f id="$node" -f query='mutation($id: ID!) { pinIssue(input: {issueId: $id}) { issue { number } } }' >/dev/null 2>&1 ||
    echo "Pin issue #$number by hand: the token may not pin."
else
  number=$(jq -r .number <<<"$current")
  gh api -X PATCH "repos/$repo/issues/$number" -f body="$body" >/dev/null
fi
gh api --paginate "repos/$repo/issues/$number/comments?per_page=100" \
  --jq ".[] | select(.user.login == \"$bot\") | .id" | while read -r id; do
  gh api -X DELETE "repos/$repo/issues/comments/$id" >/dev/null
done
comment "$number" "Summary for $today

$text"
