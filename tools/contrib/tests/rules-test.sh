#!/bin/bash
# Checks every contributor rule against fixed cases. No network, no clock.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cfg=$(jq -c . "$here/rules.json")
d=86400
fails=0

check() {
  local name=$1 filter=$2 input=$3 want=$4 got
  got=$(jq -c -n -L "$here" --argjson cfg "$cfg" --argjson in "$input" "include \"rules\"; \$in | $filter")
  if [ "$got" != "$want" ]; then
    echo "FAIL $name: want $want, got $got"
    fails=$((fails + 1))
  fi
}

st() { # standing as JSON: closings array, merged, now
  jq -c -n -L "$here" --argjson cfg "$cfg" --argjson c "$1" "include \"rules\"; standing(\$c; $2; $3)"
}

free=$(st '[]' 0 100)
trusted=$(st '[]' 3 100)
blocked=$(st "[1,2,3]" 0 100)
issue() { echo "{\"state\":\"open\",\"labels\":$1,\"assignees\":$2}"; }
claim() { echo "{\"who\":\"ann\",\"maintainer\":\"boss\",\"issue\":$1,\"open_tasks\":$2,\"standing\":$3}"; }

check "claim free task" claim_decision "$(claim "$(issue '["ready"]' '[]')" 0 "$free")" '"assign"'
check "claim taken task" claim_decision "$(claim "$(issue '["taken"]' '["bob"]')" 0 "$free")" '"taken"'
check "claim own task" claim_decision "$(claim "$(issue '["taken"]' '["ann"]')" 0 "$free")" '"yours"'
check "claim unready" claim_decision "$(claim "$(issue '[]' '[]')" 0 "$free")" '"not-ready"'
check "claim report" claim_decision "$(claim "$(issue '["report"]' '[]')" 0 "$free")" '"report"'
check "claim idea" claim_decision "$(claim "$(issue '["idea","ready"]' '[]')" 0 "$free")" '"report"'
check "claim high new" claim_decision "$(claim "$(issue '["ready","high priority"]' '[]')" 0 "$free")" '"high-priority"'
check "claim high trusted" claim_decision "$(claim "$(issue '["ready","high priority"]' '[]')" 0 "$trusted")" '"assign"'
check "claim over limit" claim_decision "$(claim "$(issue '["ready"]' '[]')" 1 "$free")" '"limit"'
check "trusted second" claim_decision "$(claim "$(issue '["ready"]' '[]')" 1 "$trusted")" '"assign"'
check "trusted third" claim_decision "$(claim "$(issue '["ready"]' '[]')" 2 "$trusted")" '"limit"'
check "claim blocked" claim_decision "$(claim "$(issue '["ready"]' '[]')" 0 "$blocked")" '"blocked"'
check "claim closed" claim_decision "$(claim '{"state":"closed","labels":["ready"],"assignees":[]}' 0 "$free")" '"closed"'
check "maintainer high" claim_decision '{"who":"boss","maintainer":"boss","issue":{"state":"open","labels":["ready","high priority"],"assignees":[]},"open_tasks":9,"standing":'"$free"'}' '"assign"'

check "unclaim own" unclaim_decision '{"who":"ann","issue":{"assignees":["ann"]}}' '"unassign"'
check "unclaim other" unclaim_decision '{"who":"ann","issue":{"assignees":["bob"]}}' '"not-yours"'

check "two closings" ".blocked_until" "$(st "[0,$d,$((2*d))]" 0 $((3*d)))" "$((2*d + 30*d))"
check "spread closings" ".blocked_until" "$(st "[0,$((20*d)),$((40*d))]" 0 $((41*d)))" 'null'
check "block ends" ".blocked_until" "$(st "[0,$d,$((2*d))]" 0 $((40*d)))" 'null'
check "closing during block ignored" ".blocks|length" "$(st "[0,$d,$((2*d)),$((3*d)),$((4*d)),$((5*d))]" 0 $((6*d)))" '1'
check "second block forever" ".blocked_until" "$(st "[0,$d,$((2*d)),$((40*d)),$((41*d)),$((42*d))]" 0 $((500*d)))" '"never"'
check "old closings reset by block" ".blocks|length" "$(st "[0,$d,$((2*d)),$((33*d)),$((40*d))]" 0 $((41*d)))" '1'
check "trusted at three" ".trusted" "$(st '[]' 3 0)" 'true'
check "not trusted at two" ".trusted" "$(st '[]' 2 0)" 'false'

timer() { echo "{\"now\":$1,\"claimed_at\":0,\"warned_at\":$2,\"comments\":$3,\"prs\":$4}"; }
check "quiet 4 days" "timer_decision|.action" "$(timer $((4*d)) null '[]' '[]')" '"wait"'
check "quiet 5 days" "timer_decision|.action" "$(timer $((5*d)) null '[]' '[]')" '"warn"'
check "warned once" "timer_decision|.action" "$(timer $((6*d)) $((5*d)) '[]' '[]')" '"wait"'
check "quiet 7 days" "timer_decision|.action" "$(timer $((7*d)) $((5*d)) '[]' '[]')" '"free"'
check "missed runs free" "timer_decision|.action" "$(timer $((9*d)) null '[]' '[]')" '"free"'
check "comment resets" "timer_decision|.action" "$(timer $((7*d)) $((5*d)) "[$((6*d))]" '[]')" '"wait"'
check "warn again after activity" "timer_decision|.action" "$(timer $((12*d)) $((5*d)) "[$((6*d))]" '[]')" '"warn"'
check "push resets" "timer_decision|.action" "$(timer $((7*d)) null '[]' "[{\"created\":$d,\"pushes\":[$((4*d))],\"waiting\":false}]")" '"wait"'
check "waiting on maintainer" "timer_decision|.action" "$(timer $((30*d)) null '[]' '[{"created":0,"pushes":[],"waiting":true}]')" '"hold"'
check "about to be freed" "timer_decision|.soon" "$(timer $((6*d)) $((5*d)) '[]' '[]')" 'true'

linked() { echo "[{\"state\":\"$1\",\"labels\":$2,\"assignees\":$3}]"; }
pr() { echo "{\"author\":\"ann\",\"author_type\":\"User\",\"maintainer\":\"boss\",\"standing\":$1,\"linked\":$2}"; }
check "pr no task" pr_decision "$(pr "$free" '[]')" '"no-task"'
check "pr claimed" pr_decision "$(pr "$free" "$(linked OPEN '["taken"]' '["ann"]')")" '"ok"'
check "pr someone else" pr_decision "$(pr "$free" "$(linked OPEN '["taken"]' '["bob"]')")" '"not-claimed"'
check "pr unclaimed" pr_decision "$(pr "$free" "$(linked OPEN '["ready"]' '[]')")" '"not-claimed"'
check "pr blocked" pr_decision "$(pr "$blocked" "$(linked OPEN '["taken"]' '["ann"]')")" '"blocked"'
check "pr maintainer" pr_decision '{"author":"boss","author_type":"User","maintainer":"boss","standing":'"$free"',"linked":[]}' '"ok"'
check "pr bot" pr_decision '{"author":"x[bot]","author_type":"Bot","maintainer":"boss","standing":'"$free"',"linked":[]}' '"ok"'

check "failing young" failing_decision "{\"now\":$((2*d)),\"created\":0,\"checks\":{\"build\":\"FAILURE\"}}" '"keep"'
check "failing old" failing_decision "{\"now\":$((3*d)),\"created\":0,\"checks\":{\"build\":\"FAILURE\"}}" '"close"'
check "pending old" failing_decision "{\"now\":$((9*d)),\"created\":0,\"checks\":{\"build\":null}}" '"keep"'
check "passing old" failing_decision "{\"now\":$((9*d)),\"created\":0,\"checks\":{\"build\":\"SUCCESS\",\"cla\":\"SUCCESS\"}}" '"keep"'

run() { echo "{\"name\":\"$1\",\"app\":\"$2\",\"conclusion\":\"$3\"}"; }
b=$(run build github-actions SUCCESS)
c=$(run cla github-actions SUCCESS)
r=$(run CodeRabbit coderabbitai SUCCESS)
all="[$b,$c,$r]"
ready() { echo "{\"draft\":false,\"task_ok\":true,\"runs\":$1,\"serious_open\":$2,\"author\":\"ann\",\"maintainer\":\"boss\",\"files\":[\"src/a.rs\"]}"; }
check "ready all good" "ready_decision|.ready" "$(ready "$all" 0)" 'true'
check "check missing" "ready_decision|.ready" "$(ready "[$b,$r]" 0)" 'false'
check "check failed" "ready_decision|.ready" "$(ready "[$(run build github-actions FAILURE),$c,$r]" 0)" 'false'
check "same name once failed" "ready_decision|.ready" "$(ready "[$(run build github-actions FAILURE),$b,$c,$r]" 0)" 'false'
check "same name still running" "ready_decision|.ready" "$(ready "[$b,{\"name\":\"build\",\"app\":\"github-actions\",\"conclusion\":null},$c,$r]" 0)" 'false'
check "no review" "ready_decision|.ready" "$(ready "[$b,$c]" 0)" 'false'
check "review faked by a job" "ready_decision|.ready" "$(ready "[$b,$c,$(run CodeRabbit github-actions SUCCESS)]" 0)" 'false'
check "review skipped" "ready_decision|.ready" "$(ready "[$b,$c,$(run CodeRabbit coderabbitai SKIPPED)]" 0)" 'false'
check "review neutral" "ready_decision|.ready" "$(ready "[$b,$c,$(run CodeRabbit coderabbitai NEUTRAL)]" 0)" 'false'
check "serious open" "ready_decision|.ready" "$(ready "$all" 1)" 'false'
check "draft" "ready_decision|.ready" "$(ready "$all" 0 | jq -c '.draft = true')" 'false'
check "task lost" "ready_decision|.ready" "$(ready "$all" 0 | jq -c '.task_ok = false')" 'false'
for f in docs/how-trindle-is-built.md .github/workflows/ci.yml .coderabbit.yaml .claude/a CLAUDE.md src/AGENTS.md tools/contrib/ready.sh rust-toolchain.toml .cargo/config.toml; do
  check "guarded $f" "ready_decision|.ready" "$(ready "$all" 0 | jq -c --arg f "$f" '.files += [$f]')" 'false'
done
check "guarded by the maintainer" "ready_decision|.ready" "$(ready "$all" 0 | jq -c '.author = "boss" | .files = [".github/x"]')" 'true'
check "files unread" "ready_decision|.ready" "$(ready "$all" 0 | jq -c '.files = null')" 'false'
check "ordinary tool" "ready_decision|.ready" "$(ready "$all" 0 | jq -c '.files = ["tools/build.sh"]')" 'true'

check "command exact" 'command("/claim")' '" /Claim \n"' 'true'
check "command inside text" 'command("/claim")' '"please /claim"' 'false'
check "command null" 'command("/claim")' 'null' 'false'

for f in problem:report idea:idea; do
  grep -qxF "labels: [\"${f#*:}\"]" "$here/../../.github/ISSUE_TEMPLATE/${f%:*}.yml" || { echo "FAIL form ${f%:*} is not labelled"; fails=$((fails + 1)); }
done

if [ "$fails" -gt 0 ]; then echo "$fails failed"; exit 1; fi
echo "all rules pass"
