# Bump the version, check that everything passes, then commit and tag the release.
# Usage: just stage-release [major|minor|patch]
stage-release level="patch":
    #!/usr/bin/env bash
    set -euo pipefail

    if [ -n "$(git status --porcelain)" ]; then
        echo "The working tree must be clean before staging a release." >&2
        exit 1
    fi

    current=$(sed -n 's/^ *version: "\([0-9.]*\)",$/\1/p' mix.exs)
    IFS=. read -r major minor patch <<< "$current"
    case "{{ level }}" in
        major) version="$((major + 1)).0.0" ;;
        minor) version="$major.$((minor + 1)).0" ;;
        patch) version="$major.$minor.$((patch + 1))" ;;
        *) echo "Unknown level '{{ level }}', expected major, minor or patch." >&2; exit 1 ;;
    esac

    sed "s/version: \"$current\"/version: \"$version\"/" mix.exs > mix.exs.tmp && mv mix.exs.tmp mix.exs
    mix precommit || { git checkout -- mix.exs; exit 1; }

    git add mix.exs
    git commit -m "Release $version"
    git tag "v$version"
    echo "Staged release $version. Push it with: git push --follow-tags"
