#!/bin/bash
# Plans or creates the ios-v* tag of the version in version.properties for the current commit.
set -euo pipefail

version="$(sed -n 's/^VERSION_NAME=//p' version.properties)"
test -n "$version"
tag="ios-v$version"

# The commit that the tag points to, or nothing when there is no such tag.
tagged_commit() {
  local ref type sha object
  ref="$(gh api "repos/${GITHUB_REPOSITORY}/git/ref/tags/${tag}" 2>/dev/null)" || return 0
  type="$(jq -r '.object.type' <<<"$ref")"
  sha="$(jq -r '.object.sha' <<<"$ref")"
  while [ "$type" = tag ]; do
    object="$(gh api "repos/${GITHUB_REPOSITORY}/git/tags/${sha}")"
    type="$(jq -r '.object.type' <<<"$object")"
    sha="$(jq -r '.object.sha' <<<"$object")"
  done
  test "$type" = commit || { echo "Tag $tag does not point to a commit." >&2; return 1; }
  printf '%s' "$sha"
}

commit="$(tagged_commit)"
if [ -n "$commit" ] && [ "$commit" != "$GITHUB_SHA" ]; then
  echo "Tag $tag already points to a different commit; choose a new version."
  exit 1
fi

case "${1:-}" in
  plan)
    publish=true
    if gh release view "$tag" --repo "$GITHUB_REPOSITORY" >/dev/null 2>&1; then
      test -n "$commit" || { echo "Release $tag exists without its tag."; exit 1; }
      publish=false
      echo "Release $tag is already published for this commit; nothing to do."
    fi
    { echo "tag=$tag"; echo "publish=$publish"; } >> "$GITHUB_OUTPUT"
    ;;
  create)
    [ -z "$commit" ] || exit 0
    object="$(gh api --method POST "repos/${GITHUB_REPOSITORY}/git/tags" -f tag="$tag" \
      -f message="Waypoint for iOS $version" -f object="$GITHUB_SHA" -f type=commit --jq '.sha')"
    gh api --method POST "repos/${GITHUB_REPOSITORY}/git/refs" -f ref="refs/tags/${tag}" -f sha="$object" >/dev/null
    ;;
  *)
    echo 'Use: ios_release_tag.sh plan|create' >&2
    exit 2
    ;;
esac
