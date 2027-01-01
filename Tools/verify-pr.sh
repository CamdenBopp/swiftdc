#!/bin/bash
# Run the enforcing suite for one local commit on GitHub's runner, without
# putting it on dev.
#
#   Tools/verify-pr.sh <commit> <name>    push the commit as verify/<name> and
#                                         open a draft pull request against dev
#   Tools/verify-pr.sh --status           each open verify/* pull request and
#                                         the state of its `ci` run
#   Tools/verify-pr.sh --close <name>     close the pull request and delete
#                                         the branch, once its run is read
#
# The `ci` workflow runs the suite on every pull request, and several run at
# once there, where this host runs one suite at a time. So a stack of
# commits is verified in parallel: each commit still gets its mutation
# proofs, its own tests, a release build and the blast radius here, and its
# full suite there. The pull requests are never merged: a commit reaches
# dev only through Tools/integration-gate.sh --push, which runs the whole
# suite on the tip. A red run means the commit is wrong until shown
# otherwise; fix it, and the commits stacked above it, before the gate.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

case ${1:-} in
--status)
  gh pr list --state open --base dev --json number,headRefName,headRefOid \
    --jq '.[] | select(.headRefName | startswith("verify/")) | "\(.number)\t\(.headRefName)\t\(.headRefOid)"' |
    while IFS=$'\t' read -r number branch sha; do
      run=$(gh run list --workflow ci --commit "$sha" --limit 1 \
        --json status,conclusion,databaseId --jq '.[0] | "\(.status)\t\(.conclusion)\t\(.databaseId)"' 2> /dev/null || true)
      printf '#%s\t%s\t%s\t%s\n' "$number" "$branch" "${sha:0:8}" "${run:-no run}"
    done
  ;;
--close)
  name=${2:?a name}
  gh pr close "verify/$name" --delete-branch --comment "Verdict read; closed unmerged. The commit reaches dev through the gate."
  ;;
'' | -*)
  sed -n '2,20p' "$0" >&2
  exit 2
  ;;
*)
  commit=$(git rev-parse --verify "$1^{commit}")
  name=${2:?a name}
  git merge-base --is-ancestor origin/dev "$commit" || { echo "verify-pr: $commit does not contain origin/dev" >&2; exit 1; }
  python3 -I Tools/privacy-check.py --diff origin/dev --messages > /dev/null ||
    { echo "verify-pr: the privacy guard fails on origin/dev..HEAD; run it and fix that first" >&2; exit 1; }
  git push -q origin "$commit:refs/heads/verify/$name"
  gh pr create --draft --base dev --head "verify/$name" \
    --title "verify: $(git log -1 --format=%s "$commit")" \
    --body "Verification only: this pull request exists so the \`ci\` workflow runs the enforcing suite on \`${commit:0:8}\`. It is never merged. The commit reaches \`dev\` through \`Tools/integration-gate.sh --push\`."
  ;;
esac
