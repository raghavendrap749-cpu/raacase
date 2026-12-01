#!/bin/sh
set -eu

: "${CI_API_V4_URL:?CI_API_V4_URL is required}"
: "${CI_PROJECT_ID:?CI_PROJECT_ID is required}"
: "${CI_COMMIT_SHA:?CI_COMMIT_SHA is required}"
: "${GITLAB_API_TOKEN:?Set the protected GITLAB_API_TOKEN CI/CD variable}"

merge_requests="$(curl --fail --silent --show-error \
  --header "PRIVATE-TOKEN: ${GITLAB_API_TOKEN}" \
  "${CI_API_V4_URL}/projects/${CI_PROJECT_ID}/repository/commits/${CI_COMMIT_SHA}/merge_requests?per_page=100")"

bump="$(printf '%s' "$merge_requests" | jq --exit-status --raw-output '
  def bump_labels:
    [.labels[] | select(. == "semver::major" or . == "semver::minor" or . == "semver::patch")];
  [.[] | select(.state == "merged" and .target_branch == "main")]
  | if length != 1 then
      error("Expected exactly one merged MR targeting main for this commit")
    elif (.[0] | bump_labels | length) != 1 then
      error("The merged MR must have exactly one semver::major, semver::minor, or semver::patch label")
    else
      (.[0] | bump_labels | .[0] | sub("^semver::"; ""))
    end
')"

git fetch --force --tags origin

existing_tags="$(git tag --points-at "$CI_COMMIT_SHA" | grep -E '^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$' || true)"
if [ -n "$existing_tags" ]; then
  if [ "$(printf '%s\n' "$existing_tags" | wc -l | tr -d ' ')" -ne 1 ]; then
    echo "More than one semantic version tag already points at this commit" >&2
    exit 1
  fi
  printf '%s\n' "$existing_tags"
  exit 0
fi

latest_tag="$(git tag -l | grep -E '^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$' | sort -V | tail -n 1 || true)"
version="${latest_tag#v}"
if [ -z "$latest_tag" ]; then
  major=0
  minor=0
  patch=0
else
  major="${version%%.*}"
  remainder="${version#*.}"
  minor="${remainder%%.*}"
  patch="${remainder#*.}"
fi

case "$bump" in
  major)
    major=$((major + 1))
    minor=0
    patch=0
    ;;
  minor)
    minor=$((minor + 1))
    patch=0
    ;;
  patch)
    patch=$((patch + 1))
    ;;
esac

release_tag="v${major}.${minor}.${patch}"
curl --fail --silent --show-error \
  --request POST \
  --header "PRIVATE-TOKEN: ${GITLAB_API_TOKEN}" \
  --data-urlencode "tag_name=${release_tag}" \
  --data-urlencode "ref=${CI_COMMIT_SHA}" \
  --data-urlencode "message=Release ${release_tag}" \
  "${CI_API_V4_URL}/projects/${CI_PROJECT_ID}/repository/tags" \
  | jq --exit-status --arg expected "$release_tag" '.name == $expected' >/dev/null

printf '%s\n' "$release_tag"
