#!/bin/bash
# Claude Code Stop hook: when Rust code or the lock changed, runs clippy and
# keeps Claude working until it passes. The full tests and CI remain the real
# gate. Each contributor can switch it off in their own local Claude settings.
cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
git status --porcelain -- '*.rs' 'Cargo.toml' 'Cargo.lock' '**/Cargo.toml' | grep -q . || exit 0
if ! out=$(cargo clippy --release --locked -- -D warnings 2>&1); then
  printf 'cargo clippy --release -- -D warnings fails. Fix it before finishing:\n%s\n' "$(tail -n 60 <<<"$out")" >&2
  exit 2
fi
