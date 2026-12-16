#!/bin/bash
# Claude Code Stop hook: when Rust code or the lock changed, runs clippy and
# sends Claude back once to fix it. A second stop is allowed, so an error it
# cannot fix does not loop; CI remains the real gate. Each contributor can switch it off in their own local Claude settings.
[[ $(cat) =~ \"stop_hook_active\"[[:space:]]*:[[:space:]]*true ]] && exit 0
cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
git status --porcelain -- '*.rs' 'Cargo.toml' 'Cargo.lock' '**/Cargo.toml' | grep -q . || exit 0
if ! out=$(cargo clippy --release --locked -- -D warnings 2>&1); then
  printf 'cargo clippy --release -- -D warnings fails. Fix it before finishing:\n%s\n' "$(tail -n 60 <<<"$out")" >&2
  exit 2
fi
