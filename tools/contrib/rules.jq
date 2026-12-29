# The contributor rules as pure functions. Every input, the time included, is
# passed in, so tests need no network and no clock. Times are Unix seconds.

def days($n): $n * $cfg.day_seconds;

def has_label($name): any(.labels[]?; . == $name);

# A person's standing from the times their pull requests were closed by the
# rules and how many were merged. Closings during a block, or after the last
# block began, never count twice; the second block is for good.
def standing($closings; $merged; $now):
  (reduce ($closings | sort[]) as $t ({blocks: [], window: []};
      if (.blocks | length) >= 2 then .
      elif (.blocks | length) == 1 and $t < (.blocks[0] + days($cfg.block_days)) then .
      else
        .window = ([.window[] | select(. > $t - days($cfg.rubbish_window_days))] + [$t])
        | if (.window | length) >= $cfg.rubbish_limit
          then .blocks += [$t] | .window = []
          else . end
      end)) as $s
  | {
      trusted: ($merged >= $cfg.trusted_merges),
      merged: $merged,
      blocks: $s.blocks,
      permanent: (($s.blocks | length) >= 2),
      blocked_until: (
        if ($s.blocks | length) >= 2 then "never"
        elif ($s.blocks | length) == 1 and $now < ($s.blocks[0] + days($cfg.block_days))
        then $s.blocks[0] + days($cfg.block_days)
        else null end)
    };

def is_blocked: .blocked_until != null;

# Input: {who, maintainer, issue: {state, labels, assignees}, open_tasks, standing}
# open_tasks counts the other open tasks this person holds.
def claim_decision:
  .issue as $i | .standing as $s | $cfg.labels as $l | .who as $w | ($w == .maintainer) as $m
  | if ($m | not) and ($s | is_blocked) then "blocked"
    elif $i.state != "open" then "closed"
    elif ($i | has_label($l.report) or has_label($l.idea)) then "report"
    elif ($i.assignees | index($w)) != null then "yours"
    elif ($i.assignees | length) > 0 or ($i | has_label($l.taken)) then "taken"
    elif ($i | has_label($l.ready)) | not then "not-ready"
    elif $m then "assign"
    elif ($i | has_label($l.high)) and ($s.trusted | not) then "high-priority"
    elif .open_tasks >= (if $s.trusted then $cfg.tasks_trusted else $cfg.tasks_new end) then "limit"
    else "assign" end;

# Input: {who, issue: {assignees}}
def unclaim_decision:
  .who as $w | if (.issue.assignees | index($w)) != null then "unassign" else "not-yours" end;

# Input: {now, claimed_at, warned_at, comments: [t], prs: [{created, pushes: [t], waiting}]}
# A task whose pull request waits for the maintainer is never freed.
def timer_decision:
  ([.claimed_at] + .comments + [.prs[] | .created, .pushes[]] | map(select(. != null)) | max) as $last
  | (.now - $last) as $quiet
  | {last: $last,
     action: (
       if any(.prs[]; .waiting) then "hold"
       elif $quiet >= days($cfg.free_days) then "free"
       elif $quiet >= days($cfg.warn_days) and (.warned_at == null or .warned_at < $last) then "warn"
       else "wait" end),
     soon: ($quiet >= days($cfg.free_days - $cfg.soon_days))};

# Input: {author, author_type, maintainer, standing, linked: [{state, labels, assignees}]}
def pr_decision:
  $cfg.labels as $l | .author as $a
  | if .author == .maintainer or .author_type == "Bot" then "ok"
    elif (.standing | is_blocked) then "blocked"
    elif (.linked | length) == 0 then "no-task"
    elif any(.linked[]; .state == "OPEN" and has_label($l.taken) and ((.assignees | index($a)) != null))
    then "ok"
    else "not-claimed" end;

def failed: . == "FAILURE" or . == "CANCELLED" or . == "TIMED_OUT" or . == "STARTUP_FAILURE" or . == "ACTION_REQUIRED" or . == "ERROR";

# Input: {now, created, checks: {name: conclusion or null}}
# Only a check that ran and failed counts; one still waiting never closes.
def failing_decision:
  if (.now - .created) >= days($cfg.fail_close_days)
     and any($cfg.required_checks[] as $c | .checks[$c] // null; . != null and failed)
  then "close" else "keep" end;

# Files that decide how a pull request is checked and reviewed.
def guarded:
  . as $p | any($cfg.guarded_folders[]; . as $d | $p | startswith($d))
  or any($cfg.guarded_names[]; . == ($p | split("/") | last));

# A name can be used by more than one run: every one must have passed, and at
# least one must come from the app that owns the check.
def passed($name; $app):
  [.runs[] | select(.name == $name)]
  | any(.[]; .app == $app) and all(.[]; .app == $app and .conclusion == "SUCCESS");

# Input: {draft, task_ok, runs: [{name, app, conclusion}], serious_open, author,
# maintainer, files: [path] or null when they could not all be read}
# A check or review that never ran, or was skipped, is never a pass.
def ready_decision:
  . as $in
  | [ (if .draft then "draft" else empty end),
    (if .task_ok then empty else "task" end),
    ($cfg.required_checks[] as $c | if $in | passed($c; $cfg.checks_app) then empty else "check \($c)" end),
    ($cfg.review_check as $c | if $in | passed($c; $cfg.review_bot) then empty else "check \($c)" end),
    (if .serious_open > 0 then "serious review comments" else empty end),
    (if .author == .maintainer then empty
     elif .files == null then "files unread"
     elif any(.files[]; guarded) then "guarded files"
     else empty end)
  ] as $why
  | {ready: (($why | length) == 0), why: $why};

# True when a comment body is exactly the command, ignoring case and spaces.
def command($name): (. // "") | ascii_downcase | gsub("^\\s+|\\s+$"; "") == $name;
