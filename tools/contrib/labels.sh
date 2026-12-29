#!/bin/bash
# Creates or updates the task board's labels from rules.json. Safe to run again.
# shellcheck source=tools/contrib/lib.sh
. "$(dirname "$0")/lib.sh"
while IFS=$'\t' read -r key colour words; do
  l=$(label "$key")
  gh api -X PATCH "repos/$repo/labels/$(jq -rn --arg l "$l" '$l|@uri')" -f color="$colour" -f description="$words" >/dev/null 2>&1 ||
    gh api "repos/$repo/labels" -f name="$l" -f color="$colour" -f description="$words" >/dev/null
done <<'LABELS'
ready	0e8a16	Free to claim: comment /claim
taken	6e7781	Claimed by the person assigned
first	1d76db	A good first task
high	b60205	Trusted contributors only
charlie	5319e7	Checks passed and reviewed: waiting for the maintainer
report	fbca04	A problem report: cannot be claimed
idea	c5def5	An idea: cannot be claimed
closed	57606a	Closed by the contributor rules
blocked	000000	Closed: the author is paused
LABELS
