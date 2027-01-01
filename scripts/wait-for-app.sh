#!/usr/bin/env bash
# Waits for the app and the test clips that the other jobs of this simulator run make, and downloads them.
# Stops the whole run as soon as that build, or the real Apple TV build of the same commit, has failed.
set -euo pipefail
stop() {
  echo "$1, so there is nothing to look at" >&2
  gh run cancel "$GITHUB_RUN_ID" || true
  exit 1
}
for _ in {1..150}; do
  jobs=$(gh api "repos/$GH_REPO/actions/runs/$GITHUB_RUN_ID/jobs" --jq '.jobs[] | select(.name == "app" or .name == "clips") | .conclusion // empty')
  tv=$(gh run list --workflow tv.yml --commit "${HEAD_SHA:-$GITHUB_SHA}" --limit 1 --json conclusion --jq '.[].conclusion')
  ! grep -qE 'failure|cancelled|timed_out' <<< "$jobs" || stop "The simulator build failed"
  [[ $tv != failure ]] || stop "The Apple TV build failed"
  ready=$(gh api "repos/$GH_REPO/actions/runs/$GITHUB_RUN_ID/artifacts" --jq '[.artifacts[] | select(.name == "simulator-app" or .name == "clips")] | length')
  if [[ $ready -eq 2 ]]; then
    gh run download "$GITHUB_RUN_ID" --name simulator-app
    gh run download "$GITHUB_RUN_ID" --name clips --dir clips
    exit 0
  fi
  sleep 4
done
echo "The app did not arrive" >&2
exit 1
