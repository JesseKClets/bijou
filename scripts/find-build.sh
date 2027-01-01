#!/usr/bin/env bash
# Prints the id of a passed tv run that built exactly the code of a commit, or nothing.
# The IPA's name holds the git tree, so a pull request's build counts if main became the same code.
# Waits if the commit's own build is still running. Needs GH_TOKEN and GH_REPO, or a gh login inside the repo.
# Usage: scripts/find-build.sh <commit>
set -euo pipefail

commit=$1
tree=$(git rev-parse "$commit^{tree}")

# Everything is assigned first, so an error from GitHub stops the script instead of looking like "no build".
busy=$(gh run list --workflow tv.yml --commit "$commit" --limit 20 --json databaseId,status \
  --jq ".[] | select(.status != \"completed\" and .databaseId != ${GITHUB_RUN_ID:-0}) | .databaseId")
for id in $busy; do
  echo "Waiting for tv run $id" >&2
  gh run watch "$id" --interval 10 >/dev/null
done

# Never from a fork: its code is not ours, even if it claims the same name.
runs=$(gh api "repos/{owner}/{repo}/actions/artifacts?name=Bijou-tvOS-$tree&per_page=100" --jq '
  .artifacts[] | select(.expired | not) | .workflow_run
  | select(.repository_id != null and .head_repository_id == .repository_id) | .id')
for id in $runs; do
  passed=$(gh api "repos/{owner}/{repo}/actions/runs/$id" --jq '
    select(.conclusion == "success" and .head_repository.id == .repository.id)
    | select(.path | startswith(".github/workflows/tv.yml")) | .id')
  if [[ -n $passed ]]; then
    echo "$passed"
    exit 0
  fi
done
echo "No usable build of $tree" >&2
