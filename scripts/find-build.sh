#!/usr/bin/env bash
# Prints the id of a passed tv run that still has the IPA for a commit, or nothing.
# Waits if that build is still running. Needs GH_TOKEN and GH_REPO, or a gh login inside the repo.
# Usage: scripts/find-build.sh <commit>
set -euo pipefail

commit=$1
# Pull request runs build a merge with main, not the commit itself, so they do not count.
runs() {
  gh run list --workflow tv.yml --commit "$commit" --limit 20 --json databaseId,event,status,conclusion \
    --jq ".[] | select(.event != \"pull_request\") | select($1) | .databaseId"
}

# Assigned first, so an error from GitHub stops the script instead of looking like "no build".
busy=$(runs '.status != "completed"')
for id in $busy; do
  echo "Waiting for tv run $id" >&2
  gh run watch "$id" --interval 20 >/dev/null
done
passed=$(runs '.conclusion == "success"')
for id in $passed; do
  live=$(gh api "repos/{owner}/{repo}/actions/runs/$id/artifacts" \
    --jq '[.artifacts[] | select(.name == "Bijou-tvOS" and (.expired | not))] | length')
  if [[ $live -gt 0 ]]; then
    echo "$id"
    exit 0
  fi
done
echo "No usable build for $commit" >&2
