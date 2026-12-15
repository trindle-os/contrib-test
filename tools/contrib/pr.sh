#!/bin/bash
# Acts on a pull request event: checks a new pull request links a task its
# author holds, takes "ready for Charlie" off on new commits, and on a merge
# counts the author towards trusted. Never fetches or runs the pull request's code.
# Usage: pr.sh opened|reopened|synchronize|closed NUMBER
# shellcheck source=tools/contrib/lib.sh
. "$(dirname "$0")/lib.sh"
action=$1 pr=$2
[[ $pr =~ ^[0-9]+$ ]] || exit 1

info=$(pr_facts "$pr")
author=$(jq -r .author <<<"$info")
valid_login "$author" || exit 0

case $action in
  opened|reopened)
    [ "$(jq -r .state <<<"$info")" = OPEN ] || exit 0
    standing=$(standing_of "$author" "$pr")
    decision=$(rule pr_decision "$(jq -c --arg m "$maintainer" --argjson s "$standing" '. + {maintainer: $m, standing: $s}' <<<"$info")" | jq -r .)
    case $decision in
      no-task) close_rubbish "$pr" "$author" "@$author, thank you, but every pull request must link a task you have claimed, with a line like \"Fixes #123\" in its description. This one links none, so it is closed. See START-HERE.md." ;;
      not-claimed) close_rubbish "$pr" "$author" "@$author, thank you, but the task this pull request links is not claimed by you. Claim a task first by commenting /claim on it. See START-HERE.md." ;;
      blocked) close_pr "$pr" "$(label blocked)" "@$author, pull requests from this account are paused because of $(conf .rubbish_limit) pull requests closed by the rules within $(conf .rubbish_window_days) days. See START-HERE.md." ;;
    esac ;;
  synchronize)
    remove_label "$pr" "$(label charlie)" ;;
  closed)
    [ "$(jq -r .merged <<<"$info")" = true ] || exit 0
    before=$(standing_of "$author" "$pr")
    after=$(standing_of "$author" "$pr" merged)
    if [ "$(jq -r .trusted <<<"$after")" = true ] && [ "$(jq -r .trusted <<<"$before")" = false ]; then
      comment "$pr" "$(marker "trusted:$author")
@$author, that is $(conf .trusted_merges) merged pull requests: you are now a trusted contributor and may hold $(conf .tasks_trusted) tasks at a time, including high-priority ones. Thank you."
    fi
    "$contrib_dir/notify.sh" merged "$pr" "$author" || true ;;
esac
