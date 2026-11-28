#!/usr/bin/env bash
# CI logini alohida branch'ga yozadi (ci-logs/<nom>), shunda API'siz `git fetch` bilan o'qish mumkin.
set -u
name="$1"; status="$2"
log="${GITHUB_WORKSPACE}/ci.log"
dir="$(mktemp -d)"
{
  echo "status: ${status}"
  echo "sha: ${GITHUB_SHA}"
  echo "run: ${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}"
  echo "----"
  [ -f "$log" ] && tail -c 400000 "$log" || echo "(log yo'q)"
} > "$dir/${name}.log"
cd "$dir"
git init -q
git add .
git -c user.name=ci -c user.email=ci@users.noreply.github.com commit -qm "${name}: ${status} ${GITHUB_SHA}"
git push -qf "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" HEAD:refs/heads/ci-logs/${name} || true
