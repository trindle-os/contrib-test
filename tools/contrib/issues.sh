#!/bin/bash
# Acts on an issue event: labels reports from the community site's bot, and
# tells the chat room there when the maintainer marks a task ready.
# Usage: issues.sh opened|labeled NUMBER AUTHOR SENDER LABEL
# shellcheck source=tools/contrib/lib.sh
. "$(dirname "$0")/lib.sh"
action=$1 issue=$2 author=$3 sender=$4 added=${5:-}
[[ $issue =~ ^[0-9]+$ ]] || exit 1
case $action in
  opened)
    if [ "$author" = "${CONTRIB_REPORT_BOT:-}" ]; then add_labels "$issue" "$(label report)"; fi ;;
  labeled)
    if [ "$added" = "$(label ready)" ] && [ "$sender" = "$maintainer" ]; then "$contrib_dir/notify.sh" live "$issue"; fi ;;
esac
