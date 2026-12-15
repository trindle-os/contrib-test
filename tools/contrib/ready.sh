#!/bin/bash
# Puts "ready for Charlie" on a pull request only when every required check
# passed on its latest commit and the code review bot reviewed that commit with
# nothing serious left open; takes it off otherwise.
# Usage: ready.sh NUMBER
# shellcheck source=tools/contrib/lib.sh
. "$(dirname "$0")/lib.sh"
pr=$1
[[ $pr =~ ^[0-9]+$ ]] || exit 1
facts=$(pr_facts "$pr")
[ "$(jq -r .state <<<"$facts")" = OPEN ] || exit 0
task=$(rule pr_decision "$(jq -c --arg m "$maintainer" '. + {maintainer: $m, standing: {blocked_until: null}}' <<<"$facts")" | jq -r .)
verdict=$(rule ready_decision "$(jq -c --argjson ok "$([ "$task" = ok ] && echo true || echo false)" '. + {task_ok: $ok}' <<<"$facts")")
want=$(label charlie)
has=$(jq --arg l "$want" '.labels | index($l) != null' <<<"$facts")
if [ "$(jq -r .ready <<<"$verdict")" = true ]; then
  [ "$has" = true ] || add_labels "$pr" "$want"
else
  [ "$has" = false ] || remove_label "$pr" "$want"
fi
jq -c --argjson n "$pr" '{pr: $n} + .' <<<"$verdict"
