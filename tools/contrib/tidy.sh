#!/bin/bash
# The hourly round. Every step compares dates, so a late or missed run only
# catches up: answers claims a dropped run missed, warns and frees quiet tasks,
# closes pull requests still failing after the limit, refreshes "ready for
# Charlie", and writes the morning summary once a day.
# shellcheck source=tools/contrib/lib.sh
. "$(dirname "$0")/lib.sh"

answer_missed_claims() {
  local since
  since=$(date -u -d "@$((now - $(conf .answer_within_hours) * 3600))" +%Y-%m-%dT%H:%M:%SZ)
  gh api -X GET "repos/$repo/issues/comments" -f since="$since" -f per_page=100 --paginate \
    --jq '.[] | select(.user.type != "Bot") | select(.body | test("^\\s*/(un)?claim\\s*$"; "i")) | .issue_url | split("/") | last' |
    sort -un | while read -r n; do "$contrib_dir/claim.sh" "$n"; done
}

# The task's quiet time, from the GitHub record: when it was assigned, the
# claimer's comments, and their linked pull requests' opening and pushes.
task_timer() { # issue json, open pull request facts
  local n who all claimed warned
  n=$(jq -r .number <<<"$1"); who=$(jq -r '.assignees[0]' <<<"$1")
  claimed=$(gh api --paginate "repos/$repo/issues/$n/events?per_page=100" \
    --jq ".[] | select(.event == \"assigned\" and .assignee.login == \"$who\") | .created_at" | tail -n1)
  all=$(comments_of "$n")
  warned=$(jq --arg bot "$bot" --arg m "$(marker "warned:$who")" \
    '[.[] | select(.user == $bot and (.body | contains($m))) | .at | fromdateiso8601] | max' <<<"$all")
  jq -c -n --argjson now "$now" --argjson claimed "$(epoch "${claimed:-@0}")" --argjson warned "$warned" \
    --arg who "$who" --argjson all "$all" --argjson prs "$2" --argjson n "$n" --arg charlie "$(label charlie)" \
    '{now: $now, claimed_at: $claimed, warned_at: $warned,
      comments: [$all[] | select(.user == $who) | .at | fromdateiso8601],
      prs: [$prs[] | select(.author == $who and any(.linked[]; .number == $n))
            | {created, pushes, waiting: (.labels | index($charlie) != null)}]}' | rule timer_decision
}

free_task() { # number, login
  gh api -X DELETE "repos/$repo/issues/$1/assignees" -f "assignees[]=$2" >/dev/null
  remove_label "$1" "$(label taken)"
  add_labels "$1" "$(label ready)"
  comment "$1" "$(marker "freed:$2")
This task is free to claim again: $(conf .free_days) days passed with no comment from @$2, no linked pull request and no new commit."
  "$contrib_dir/notify.sh" freed "$1" || true
}

run_timers() { # open pull request facts
  local n who verdict
  gh api -X GET "repos/$repo/issues" -f labels="$(label taken)" -f state=open -f per_page=100 --paginate \
    --jq '.[] | select(.pull_request == null and (.assignees | length) > 0) | {number, title, url: .html_url, assignees: [.assignees[].login]}' |
  while read -r t; do
    n=$(jq -r .number <<<"$t"); who=$(jq -r '.assignees[0]' <<<"$t")
    valid_login "$who" || continue
    verdict=$(task_timer "$t" "$1")
    case $(jq -r .action <<<"$verdict") in
      warn) comment "$n" "$(marker "warned:$who")
@$who, a reminder: this task has been quiet for $(conf .warn_days) days. Comment here, link a pull request or push a commit, or it is freed for someone else after $(conf .free_days) days." ;;
      free) free_task "$n" "$who" ;;
    esac
    jq -c --argjson v "$verdict" '. + {soon: $v.soon, action: $v.action}' <<<"$t"
  done | jq -s -c .
}

check_prs() { # open pull request facts
  local n p
  jq -c '.[]' <<<"$1" | while read -r p; do
    n=$(jq -r .number <<<"$p")
    if [ "$(jq -r .author <<<"$p")" != "$maintainer" ] && [ "$(jq -r .author_type <<<"$p")" != Bot ] &&
       [ "$(rule failing_decision "$(jq -c --argjson now "$now" '. + {now: $now}' <<<"$p")" | jq -r .)" = close ]; then
      close_rubbish "$n" "$(jq -r .author <<<"$p")" "@$(jq -r .author <<<"$p"), thank you, but this pull request's checks were still failing $(conf .fail_close_days) days after it was opened, so it is closed. Fix them and open a new one while the task is still yours."
    else
      enforce_open_pr "$n" "$p"
    fi
  done
}

answer_missed_claims
prs=$(gh api -X GET "repos/$repo/pulls" -f state=open -f per_page=100 --paginate --jq '.[].number' |
  while read -r n; do pr_facts "$n"; done | jq -s -c .)
check_prs "$prs"
tasks=$(run_timers "$prs")
"$contrib_dir/summary.sh" "$tasks"
