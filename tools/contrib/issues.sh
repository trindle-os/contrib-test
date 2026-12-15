#!/bin/bash
# Acts on an issue event: labels reports from Buildmorphic, and tells
# Buildmorphic's chat room when the maintainer marks a task ready.
# Usage: issues.sh opened|labeled NUMBER AUTHOR SENDER LABEL
. "$(dirname "$0")/lib.sh"
action=$1 issue=$2 author=$3 sender=$4 added=${5:-}
[[ $issue =~ ^[0-9]+$ ]] || exit 1
case $action in
  opened) [ "$author" = "$(conf .report_bot)" ] && add_labels "$issue" "$(label report)" ;;
  labeled) [ "$added" = "$(label ready)" ] && [ "$sender" = "$maintainer" ] && "$contrib_dir/notify.sh" live "$issue" ;;
esac
exit 0
