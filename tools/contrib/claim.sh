#!/bin/bash
# Answers every /claim and /unclaim on one task that has no answer yet, oldest
# first, so a run that GitHub dropped is made up by the next one.
# Usage: claim.sh ISSUE_NUMBER
# shellcheck source=tools/contrib/lib.sh
. "$(dirname "$0")/lib.sh"
issue=$1
[[ $issue =~ ^[0-9]+$ ]] || exit 1

reply() { # comment id, words
  comment "$issue" "$(marker "reply:$1")
$2"
}

answer_claim() { # comment id, login
  local id=$1 who=$2 info standing tasks decision
  info=$(issue_json "$issue")
  standing=$(standing_of "$who")
  tasks=$(open_tasks_of "$who" "$issue")
  decision=$(rule claim_decision "$(jq -c -n --arg who "$who" --arg m "$maintainer" --argjson i "$info" \
    --argjson t "$tasks" --argjson s "$standing" '{who: $who, maintainer: $m, issue: $i, open_tasks: $t, standing: $s}')" | jq -r .)
  echo "claim #$issue by $who: $decision (standing $standing, tasks $tasks)"
  case $decision in
    assign)
      gh api "repos/$repo/issues/$issue/assignees" -f "assignees[]=$who" >/dev/null
      add_labels "$issue" "$(label taken)"
      remove_label "$issue" "$(label ready)"
      reply "$id" "$(marker "claimed:$who")
@$who, this task is yours. Keep it moving: after $(conf .warn_days) days with no comment from you here, no linked pull request and no new commit, a reminder is posted; after $(conf .free_days) days it is freed for someone else. To give it back, comment /unclaim." ;;
    yours) reply "$id" "@$who, this task is already yours." ;;
    taken) reply "$id" "@$who, thank you, but this task is already taken. Tasks labelled \"$(label ready)\" are free to claim." ;;
    not-ready) reply "$id" "@$who, this issue is not open for claiming. Tasks labelled \"$(label ready)\" are free to claim." ;;
    report) reply "$id" "@$who, reports and ideas cannot be claimed. Once one is turned into a task it is labelled \"$(label ready)\"." ;;
    closed) reply "$id" "@$who, this task is closed." ;;
    high-priority) reply "$id" "@$who, high-priority tasks are for trusted contributors. A contributor becomes trusted after $(conf .trusted_merges) merged pull requests. Tasks labelled \"$(label first)\" are a good start." ;;
    limit) reply "$id" "@$who, each contributor holds $(conf .tasks_new) task at a time, or $(conf .tasks_trusted) once trusted after $(conf .trusted_merges) merged pull requests. Finish or /unclaim the one held first." ;;
    blocked) reply "$id" "@$who, claims are paused for this account because of $(conf .rubbish_limit) pull requests closed by the rules within $(conf .rubbish_window_days) days. See START-HERE.md." ;;
  esac
}

answer_unclaim() { # comment id, login
  local id=$1 who=$2 info
  info=$(issue_json "$issue")
  if [ "$(rule unclaim_decision "$(jq -c -n --arg who "$who" --argjson i "$info" '{who: $who, issue: $i}')" | jq -r .)" = unassign ]; then
    gh api -X DELETE "repos/$repo/issues/$issue/assignees" -f "assignees[]=$who" >/dev/null
    remove_label "$issue" "$(label taken)"
    add_labels "$issue" "$(label ready)"
    reply "$id" "Task given back by @$who. It is free to claim again."
    "$contrib_dir/notify.sh" freed "$issue" || true
  else
    reply "$id" "@$who, this task is not held by you."
  fi
}

[ "$(issue_json "$issue" | jq -r .is_pr)" = false ] || exit 0
all=$(comments_of "$issue")
answered=$(jq -c --arg bot "$bot" '[.[] | select(.user == $bot) | .body | scan("contrib:reply:([0-9]+)") | .[0] | tonumber]' <<<"$all")
jq -c --argjson answered "$answered" --argjson since "$((now - $(conf .answer_within_hours) * 3600))" -L "$contrib_dir" --argjson cfg "$cfg" 'include "rules";
  .[] | select(.type != "Bot" and (.at | fromdateiso8601) > $since and (.id as $i | $answered | index($i) | not))
      | select((.body | command("/claim")) or (.body | command("/unclaim")))
      | {id, user, cmd: (if .body | command("/claim") then "claim" else "unclaim" end)}' <<<"$all" |
while read -r c; do
  id=$(jq -r .id <<<"$c"); who=$(jq -r .user <<<"$c")
  valid_login "$who" || continue
  if [ "$(jq -r .cmd <<<"$c")" = claim ]; then answer_claim "$id" "$who"; else answer_unclaim "$id" "$who"; fi
done
