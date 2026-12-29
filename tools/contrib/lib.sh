# shellcheck shell=bash
# Shared by the contributor bots. Sourced, never run.
# Everything a stranger wrote is passed to gh and jq as data, never as shell.
set -euo pipefail
contrib_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo=${GITHUB_REPOSITORY:?}
owner=${repo%%/*}
name=${repo#*/}
# shellcheck disable=SC2034 # used by the scripts that source this
maintainer=${CONTRIB_MAINTAINER:-$owner}
now=${CONTRIB_NOW:-$(date -u +%s)}
cfg=$(jq -c --arg day "${CONTRIB_DAY_SECONDS:-}" \
  'if $day == "" then . else .day_seconds = ($day | tonumber) end' "$contrib_dir/rules.json")
# shellcheck disable=SC2034
bot="github-actions[bot]"

conf() { jq -r "$1" <<<"$cfg"; }
label() { conf ".labels[\"$1\"]"; }

# Runs a rule from rules.jq on the JSON given, or on standard input.
rule() { jq -c -L "$contrib_dir" --argjson cfg "$cfg" "include \"rules\"; $1" <<<"${2:-$(cat)}"; }

epoch() { date -u -d "$1" +%s; }

# GitHub logins are letters, digits and single dashes; bots end in [bot].
valid_login() { [[ $1 =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,38})(\[bot\])?$ ]]; }

gql() { gh api graphql "$@"; }

comment() { # issue-or-pr number, body
  gh api "repos/$repo/issues/$1/comments" -f body="$2" >/dev/null
}

add_labels() { # number, label...
  local n=$1; shift
  local args=()
  for l in "$@"; do args+=(-f "labels[]=$l"); done
  gh api "repos/$repo/issues/$n/labels" "${args[@]}" >/dev/null
}

remove_label() { # number, label; a label that is not there is not an error
  gh api -X DELETE "repos/$repo/issues/$1/labels/$(jq -rn --arg l "$2" '$l|@uri')" >/dev/null 2>&1 || true
}

close_pr() { # number, label, note
  comment "$1" "$3"
  add_labels "$1" "$2"
  gh api -X PATCH "repos/$repo/pulls/$1" -f state=closed >/dev/null
}

# Closes a pull request that broke the rules, and says so when that closing
# starts a block. The label is what counts it: contributors cannot remove it.
close_rubbish() { # number, author, note
  local before after how
  before=$(standing_of "$2" "$1")
  close_pr "$1" "$(label closed)" "$3"
  after=$(standing_of "$2" "$1" closed)
  [ "$(jq -r .blocked_until <<<"$after")" != null ] && [ "$(jq -r .blocked_until <<<"$before")" = null ] || return 0
  if [ "$(jq -r .permanent <<<"$after")" = true ]; then how=permanent; else how=$(conf .block_days); fi
  comment "$1" "$(marker "blocked:$2:$how")
@$2, that makes $(conf .rubbish_limit) pull requests closed by the rules within $(conf .rubbish_window_days) days, so pull requests and claims from this account are paused $([ "$how" = permanent ] && echo "for good" || echo "for $how days")."
}

# The rules for an open pull request: it must link a task its author holds,
# and its author must not be paused. One that passes gets its "ready for
# Charlie" label refreshed.
enforce_open_pr() { # number, facts from pr_facts
  local pr=$1 author standing decision
  author=$(jq -r .author <<<"$2")
  standing=$(standing_of "$author" "$pr")
  decision=$(rule pr_decision "$(jq -c --arg m "$maintainer" --argjson s "$standing" '. + {maintainer: $m, standing: $s}' <<<"$2")" | jq -r .)
  case $decision in
    no-task) close_rubbish "$pr" "$author" "@$author, thank you, but every pull request must link a task you have claimed, with a line like \"Fixes #123\" in its description. This one links none, so it is closed. See START-HERE.md." ;;
    not-claimed) close_rubbish "$pr" "$author" "@$author, thank you, but the task this pull request links is not claimed by you. Claim a task first by commenting /claim on it. See START-HERE.md." ;;
    blocked) close_pr "$pr" "$(label blocked)" "@$author, pull requests from this account are paused because of $(conf .rubbish_limit) pull requests closed by the rules within $(conf .rubbish_window_days) days. See START-HERE.md." ;;
    ok) "$contrib_dir/ready.sh" "$pr" >/dev/null ;;
  esac
}

# Bot comments carry a hidden marker so they are found again; only the bot's
# own comments are trusted, as anyone can paste a marker.
marker() { printf '<!-- contrib:%s -->' "$1"; }

# All comments on an issue, as [{id, user, type, body, at}].
comments_of() {
  gh api --paginate "repos/$repo/issues/$1/comments?per_page=100" \
    --jq '.[] | {id, user: .user.login, type: .user.type, body, at: .created_at}' | jq -s -c .
}

# A person's standing, worked out from their pull requests closed by the rules
# and their merged ones. With a pull request number, that one is left out,
# then counted as closed now (mode "closed") or merged (mode "merged").
standing_of() { # login [pr] [closed|merged]
  local who=$1 pr=${2:-0} mode=${3:-} closed
  valid_login "$who" || { rule 'standing([]; 0; 0)' null; return; }
  # The issue list, not search: search lags behind by up to a minute.
  closed=$(gh api -X GET "repos/$repo/issues" -f creator="$who" -f state=closed -f per_page=100 --paginate \
    --jq ".[] | select(.pull_request != null and .number != $pr)
      | {at: (.closed_at | fromdateiso8601), merged: (.pull_request.merged_at != null),
         rubbish: ([.labels[].name] | index(\"$(label closed)\") != null)}" | jq -s -c .)
  jq -c -n -L "$contrib_dir" --argjson cfg "$cfg" --argjson all "$closed" --arg mode "$mode" --argjson now "$now" \
    'include "rules"; standing([$all[] | select(.rubbish) | .at] + (if $mode == "closed" then [$now] else [] end);
      ([$all[] | select(.merged)] | length) + (if $mode == "merged" then 1 else 0 end); $now)'
}

# Open tasks a person holds, apart from one issue.
open_tasks_of() { # login, issue to leave out
  gh api -X GET "repos/$repo/issues" -f assignee="$1" -f state=open -f per_page=100 --paginate \
    --jq "[.[] | select(.pull_request == null and .number != $2)] | length" | jq -s add
}

issue_json() { # number -> {state, labels, assignees, is_pr, title, author}
  gh api "repos/$repo/issues/$1" --jq '{state, labels: [.labels[].name], assignees: [.assignees[].login],
    is_pr: (.pull_request != null), title, author: .user.login, url: .html_url}'
}

# Every path a pull request touches, the old one of a renamed file too, or
# null when the list cannot be read whole.
files_of() { # number, how many files GitHub says changed
  local list
  list=$(gh api --paginate "repos/$repo/pulls/$1/files?per_page=100" --jq '.[] | [.filename, .previous_filename]' | jq -s -c .) ||
    { echo null; return; }
  jq -c --argjson n "$2" 'if length == $n then [.[][] | select(. != null)] else null end' <<<"$list"
}

# Everything the rules need to know about one pull request, read through the
# API only: [{number, draft, created, head, author, author_type, labels, linked,
# checks: {name: conclusion}, serious_open, pushes}]. Logins from GraphQL have no [bot].
pr_facts() { # number
  gql -F owner="$owner" -F name="$name" -F n="$1" -f query='
query($owner: String!, $name: String!, $n: Int!) { repository(owner: $owner, name: $name) { pullRequest(number: $n) {
  number state merged isDraft createdAt headRefOid changedFiles author { login __typename } labels(first: 30) { nodes { name } }
  closingIssuesReferences(first: 10) { nodes { number state assignees(first: 10) { nodes { login } } labels(first: 20) { nodes { name } } } }
  commits(last: 1) { nodes { commit { oid statusCheckRollup { contexts(first: 50) { nodes { __typename
    ... on CheckRun { name conclusion checkSuite { createdAt app { slug } } }
    ... on StatusContext { context state description creator { login } } } } } } } }
  reviewThreads(first: 100) { nodes { isResolved comments(first: 1) { nodes { author { login } body } } } }
} } }' | jq -c --argjson cfg "$cfg" '.data.repository.pullRequest as $p
  | ($p.commits.nodes[0].commit.statusCheckRollup.contexts.nodes // []) as $ctx
  | {number: $p.number, state: $p.state, merged: $p.merged, draft: $p.isDraft, created: ($p.createdAt | fromdateiso8601), head: $p.headRefOid,
     author: $p.author.login, author_type: $p.author.__typename, labels: [$p.labels.nodes[].name],
     linked: [$p.closingIssuesReferences.nodes[] | {number, state, assignees: [.assignees.nodes[].login], labels: [.labels.nodes[].name]}],
     checks: ([$ctx[] | if .__typename == "CheckRun" then {key: .name, value: .conclusion}
               else {key: .context, value: (if .state == "PENDING" or .state == "EXPECTED" then null else .state end)} end] | from_entries),
     changed: $p.changedFiles,
     runs: [$ctx[] | if .__typename == "CheckRun" then {name, app: .checkSuite.app.slug, conclusion}
            else {name: .context, app: (.creator.login // "" | sub("\\[bot\\]$"; "")), conclusion: .state} end],
     pushes: [$ctx[] | .checkSuite.createdAt? // empty | fromdateiso8601] | unique,
     serious_open: ([$p.reviewThreads.nodes[] | select(.isResolved | not) | .comments.nodes[0] // empty
       | select(.author.login == $cfg.review_bot) | select(.body as $b | any($cfg.serious_marks[]; . as $m | $b | contains($m)))] | length)
}'
}
