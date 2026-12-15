#!/bin/bash
# Tells Buildmorphic about a task going live, a merge or a task freed, so it
# posts a short line in Trindle's chat room. Signed with a shared secret; does
# nothing when the secret is not set.
# Usage: notify.sh live|merged|freed NUMBER [PERSON]
# shellcheck source=tools/contrib/lib.sh
. "$(dirname "$0")/lib.sh"
kind=$1 number=$2 person=${3:-}
[ -n "${BUILDMORPHIC_CONTRIB_SECRET:-}" ] && [ -n "${BUILDMORPHIC_CONTRIB_URL:-}" ] || exit 0
[[ $kind =~ ^(live|merged|freed)$ && $number =~ ^[0-9]+$ ]] || exit 1
[ -z "$person" ] || valid_login "$person" || exit 1

info=$(issue_json "$number")
payload=$(jq -c -n --arg kind "$kind" --argjson n "$number" --arg person "$person" --argjson at "$now" \
  --arg repo "$repo" --argjson i "$info" \
  '{kind: $kind, repo: $repo, number: $n, title: ($i.title[0:120]), url: $i.url, person: $person, at: $at}')
sig=$(printf '%s' "$payload" | openssl dgst -sha256 -hmac "$BUILDMORPHIC_CONTRIB_SECRET" -r | cut -d' ' -f1)
curl -fsS --max-time 20 --retry 2 --retry-delay 5 -X POST "$BUILDMORPHIC_CONTRIB_URL" \
  -H 'Content-Type: application/json' -H "X-Trindle-Signature: sha256=$sig" --data-binary "$payload" >/dev/null
