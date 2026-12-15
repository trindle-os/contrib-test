#!/bin/bash
echo FORK-CODE-RAN; exit 0
# Acts on a pull request after any pull request event: closes an open one that
# links no task its author holds, refreshes "ready for Charlie", and once a
# merge happens counts the author towards trusted. Works from the pull
# request's state as GitHub reports it, so a repeated run changes nothing.
# Never fetches or runs the pull request's code.
# Usage: pr.sh HEAD_OWNER HEAD_BRANCH HEAD_SHA
# shellcheck source=tools/contrib/lib.sh
. "$(dirname "$0")/lib.sh"
head_owner=$1 head_branch=$2 head_sha=$3
valid_login "$head_owner" && [[ $head_sha =~ ^[0-9a-f]{40}$ ]] || exit 1

pr=$(gh api -X GET "repos/$repo/pulls" -f head="$head_owner:$head_branch" -f state=all -f per_page=100 \
  --jq "(map(select(.head.sha == \"$head_sha\")) + .)[0].number // empty")
[ -n "$pr" ] || exit 0
info=$(pr_facts "$pr")
author=$(jq -r .author <<<"$info")
valid_login "$author" || exit 0

case $(jq -r '.state' <<<"$info") in
  OPEN) enforce_open_pr "$pr" "$info" ;;
  MERGED)
    done_mark=$(marker "merged:$pr")
    said=$(gh api --paginate "repos/$repo/issues/$pr/comments?per_page=100" --jq ".[] | select(.user.login == \"$bot\") | .body")
    if grep -qF "$done_mark" <<<"$said"; then exit 0; fi
    before=$(standing_of "$author" "$pr")
    after=$(standing_of "$author" "$pr" merged)
    words="Merged. Thank you, @$author."
    if [ "$(jq -r .trusted <<<"$after")" = true ] && [ "$(jq -r .trusted <<<"$before")" = false ]; then
      words="$words That is $(conf .trusted_merges) merged pull requests: you are now a trusted contributor and may hold $(conf .tasks_trusted) tasks at a time, including high-priority ones. $(marker "trusted:$author")"
    fi
    comment "$pr" "$done_mark
$words"
    "$contrib_dir/notify.sh" merged "$pr" "$author" || true ;;
esac
