#!/usr/bin/env bash
# Public workstation entry point. Enrollment logic is kept in andotta/infra.
set +x
set -euo pipefail
umask 077

main() {
    local repo=andotta/infra revision helper
    case "$(uname -s)" in
        Linux|Darwin|MINGW*|MSYS*) ;;
        *) printf 'Use Bash on Linux or macOS, or Git Bash on Windows.\n' >&2; return 1 ;;
    esac
    if ! command -v gh >/dev/null; then
        printf 'Install GitHub CLI (gh 2.87.0 or newer), then rerun this command.\nhttps://cli.github.com/\n' >&2
        return 1
    fi
    if ! gh auth status --hostname github.com >/dev/null 2>&1; then
        printf 'Sign in as the Andotta operator: gh auth login --hostname github.com\n' >&2
        return 1
    fi
    if ! revision=$(gh api "repos/$repo/commits/main" --jq .sha) || [[ ! $revision =~ ^[0-9a-f]{40}$ ]]; then
        printf 'Could not resolve main in %s. Check your operator access.\n' "$repo" >&2
        return 1
    fi

    helper=$(mktemp "${TMPDIR:-/tmp}/andotta-enroll-node.XXXXXX")
    # Keep the path in the expanded trap after main's local variables go out of scope.
    local cleanup
    printf -v cleanup 'rm -f -- %q' "$helper"
    # shellcheck disable=SC2064 # Capture the quoted path now, while it is in scope.
    trap "$cleanup" EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    trap 'exit 129' HUP
    if ! gh api -H 'Accept: application/vnd.github.raw+json' \
        "repos/$repo/contents/tools/enroll-node.sh?ref=$revision" > "$helper" || [[ ! -s $helper ]]; then
        printf 'Could not download the enrollment helper from %s.\n' "$repo" >&2
        return 1
    fi
    bash -n "$helper"
    printf 'Using Andotta enrollment helper from %s\n' "$revision"
    bash "$helper" "$@" </dev/null
}

main "$@"
