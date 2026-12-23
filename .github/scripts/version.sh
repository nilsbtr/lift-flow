#!/usr/bin/env bash
# Prints the version that comes after the latest release:
#
#   .github/scripts/version.sh v0.1.0 minor   # 0.2.0
set -euo pipefail

if [[ ! $1 =~ ^v([0-9]+)\.([0-9]+)\.([0-9]+)$ ]]; then
  echo "::error::The latest release is $1, which is not a version such as v0.1.0." >&2
  exit 1
fi
major=${BASH_REMATCH[1]} minor=${BASH_REMATCH[2]} patch=${BASH_REMATCH[3]}

case $2 in
  test) echo "$major.$minor.$patch-test" ;;
  patch) echo "$major.$minor.$((patch + 1))" ;;
  minor) echo "$major.$((minor + 1)).0" ;;
  major) echo "$((major + 1)).0.0" ;;
  *)
    echo "::error::Unknown kind of release: $2" >&2
    exit 1
    ;;
esac
