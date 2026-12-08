#!/usr/bin/env bash
set -euo pipefail

tag="v${1:?version required}"
repository=${GITHUB_REPOSITORY:?repository required}
refs=$(git ls-remote origin "refs/tags/$tag")
releases=$(gh api --paginate "repos/$repository/releases?per_page=100" --jq '.[].tag_name')
if [[ -n "$refs" ]] || grep -Fxq -- "$tag" <<< "$releases"; then
    printf 'Release or tag %s already exists.\n' "$tag" >&2
    exit 1
fi
