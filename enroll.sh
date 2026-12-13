#!/usr/bin/env bash
# Public workstation entry point. Node operations are kept in andotta/infra.
set +x
set -euo pipefail
umask 077
export GH_HOST=github.com

guide=https://github.com/andotta/installers
setup_anchor=workstation-setup
work=''
diagnostic() { printf '%s\nSetup instructions: %s#%s\n' "$1" "$guide" "$setup_anchor" >&2; exit 1; }
cleanup() { if [[ -n $work ]]; then rm -rf -- "$work"; fi; }

version_at_least() {
    local tool=$1 major=$2 minor=$3 output
    local pattern='^(gh version )?v?([0-9]+)\.([0-9]+)\.[0-9]+([[:space:]]|$)'
    command -v "$tool" >/dev/null && output=$("$tool" --version 2>/dev/null) && [[ $output =~ $pattern ]] || return 1
    (( 10#${BASH_REMATCH[2]} > major || (10#${BASH_REMATCH[2]} == major && 10#${BASH_REMATCH[3]} >= minor) ))
}

jq_works() {
    local tool=${1:-jq}
    command -v "$tool" >/dev/null && "$tool" -ben '"test" | gsub("t"; "") == "es"' >/dev/null 2>&1
}

verify_tools() {
    local offboard=$1
    version_at_least gh 2 87 || diagnostic 'GitHub CLI 2.87.0 or newer was not found after setup. Check PATH.'
    if [[ $offboard == false ]] && { ! version_at_least age 1 4 || ! version_at_least age-keygen 1 4; }; then
        diagnostic 'age and age-keygen 1.4.0 or newer were not found after setup. Check PATH.'
    fi
    jq_works || diagnostic 'Could not run jq after setup. Check PATH.'
}

prepare_with_winget() {
    command -v winget.exe >/dev/null || diagnostic 'WinGet is unavailable. Install or update Microsoft App Installer, reopen Git Bash, and try again.'

    local package
    { exec 3</dev/tty; } 2>/dev/null || diagnostic 'WinGet requires an interactive terminal for installer prompts. Open Git Bash in Windows Terminal and try again.'
    for package in "$@"; do
        printf 'Installing or upgrading %s with WinGet…\n' "$package" >&2
        # Give WinGet the terminal so license and installer prompts do not read the piped script.
        # Check the full HRESULT in PowerShell before Bash truncates it to one byte.
        # No applicable upgrade and already installed are OK only if the tools pass verification below.
        # shellcheck disable=SC2016 # PowerShell expands its own environment variables.
        ANDOTTA_WINGET_PACKAGE="$package" MSYS2_ARG_CONV_EXCL='*' powershell.exe -NoProfile -NonInteractive -Command '
            & winget.exe install --id $env:ANDOTTA_WINGET_PACKAGE --exact --source winget
            $result = $LASTEXITCODE
            if ($result -in @(0, 0x8A15002B, 0x8A150061)) { exit 0 }
            if ($null -ne $result) {
                [Console]::Error.WriteLine(("WinGet exit code: 0x{0:X8}" -f $result))
            }
            exit 1
        ' <&3 || diagnostic "WinGet could not set up $package. Resolve the error above and try again."
    done
    exec 3<&-
}

# An older copy can shadow a healthy executable elsewhere on PATH.
prefer_windows_tool() {
    local tool=$1 check=$2 dir
    shift 2
    if "$check" "$tool" "$@"; then return; fi

    local -a dirs
    IFS=: read -r -a dirs <<< "$PATH"
    for dir in "${dirs[@]}"; do
        if [[ -n $dir && -f $dir/$tool.exe ]] && "$check" "$dir/$tool.exe" "$@"; then
            export PATH="$dir:$PATH"
            hash -r
            return
        fi
    done
}

refresh_windows_path() {
    if ! command -v powershell.exe >/dev/null || ! command -v cygpath >/dev/null; then
        diagnostic 'Windows PowerShell and cygpath are required to refresh PATH in Git Bash.'
    fi

    local base_path=$1 offboard=$2 windows_path refreshed_path
    # WinGet can update the registry without updating the environment of this Bash process.
    # shellcheck disable=SC2016 # PowerShell expands its own environment variables.
    windows_path=$(MSYS2_ARG_CONV_EXCL='*' powershell.exe -NoProfile -NonInteractive -Command '
        $ErrorActionPreference = "Stop"
        [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
        $path = @([Environment]::GetEnvironmentVariable("Path", "Machine"),
                  [Environment]::GetEnvironmentVariable("Path", "User"),
                  "$env:LOCALAPPDATA\Microsoft\WinGet\Links",
                  "$env:ProgramFiles\WinGet\Links") -join ";"
        $path.Split([char[]]";", [System.StringSplitOptions]::RemoveEmptyEntries) -join ";"
    ') || diagnostic 'Could not refresh the Windows PATH. Reopen Git Bash and try again.'
    refreshed_path=$(cygpath -u -p -- "${windows_path%$'\r'}") ||
        diagnostic 'Could not convert the Windows PATH. Reopen Git Bash and try again.'
    [[ -n $refreshed_path ]] || diagnostic 'The refreshed Windows PATH is empty. Reopen Git Bash and try again.'
    # Keep Git Bash ahead of Windows system directories; promote tool directories only if needed.
    export PATH="$base_path:$refreshed_path"
    hash -r

    prefer_windows_tool gh version_at_least 2 87
    if [[ $offboard == false ]]; then
        prefer_windows_tool age version_at_least 1 4
        prefer_windows_tool age-keygen version_at_least 1 4
    fi
    prefer_windows_tool jq jq_works
}

prepare_windows_tools() {
    local offboard=$1
    if version_at_least gh 2 87 && jq_works &&
        { [[ $offboard == true ]] || { version_at_least age 1 4 && version_at_least age-keygen 1 4; }; }; then
        return
    fi

    local base_path=$PATH packages=()
    refresh_windows_path "$base_path" "$offboard"
    if ! version_at_least gh 2 87; then packages+=(GitHub.cli); fi
    if [[ $offboard == false ]] && { ! version_at_least age 1 4 || ! version_at_least age-keygen 1 4; }; then
        packages+=(FiloSottile.age)
    fi
    if ! jq_works; then packages+=(jqlang.jq); fi

    if (( ${#packages[@]} )); then
        prepare_with_winget "${packages[@]}"
        refresh_windows_path "$base_path" "$offboard"
    fi
    verify_tools "$offboard"
}

download() {
    local url=$1 expected=$2 actual
    printf 'Preparing %s for this run…\n' "${url##*/}" >&2
    curl -qfsSL --proto '=https' --proto-redir '=https' --retry 2 --connect-timeout 15 --max-time 120 \
        -o "$work/download" "$url" || diagnostic "Could not download ${url##*/}."
    actual=$("${hash_tool[@]}" < "$work/download") || diagnostic 'Could not hash the download.'
    [[ ${actual%% *} == "$expected" ]] || diagnostic "Checksum mismatch for ${url##*/}; it was not run."
}

# Extract only the expected binary, without trusting archive paths or permissions.
extract_binary() {
    local archive=$1 member=$2 tool=$3 target="$work/bin/$3"
    case "$archive" in
        *.tar.gz)
            command -v tar >/dev/null || diagnostic 'Missing tar; it is required to unpack the tools.'
            tar -xOzf "$work/download" "$member" > "$target" || diagnostic "Could not unpack $tool." ;;
        *.zip)
            command -v unzip >/dev/null || diagnostic 'Missing unzip; it is required to unpack the tools.'
            unzip -p "$work/download" "$member" > "$target" || diagnostic "Could not unpack $tool." ;;
    esac
    [[ -s $target ]] || diagnostic "The downloaded $tool binary was empty."
    chmod 0700 "$target"
}

prepare_tools() {
    local use_winget=$1 offboard=$2
    local os arch gh_version=2.106.0 age_version=v1.4.0 jq_version=jq-1.8.1
    local gh_os age_os jq_os archive gh_digest age_digest jq_digest asset member
    local hash_tool=(sha256sum)
    os=$(uname -s)
    case "$os" in
        Linux) setup_anchor=linux; gh_os=linux; age_os=linux; jq_os=linux; archive=tar.gz ;;
        Darwin) setup_anchor=macos; gh_os=macOS; age_os=darwin; jq_os=macos; archive=zip; hash_tool=(shasum -a 256) ;;
        MINGW*|MSYS*)
            setup_anchor=windows-git-bash
            export MSYS2_ARG_CONV_EXCL='*'
            prepare_windows_tools "$offboard"
            return ;;
        *) diagnostic 'Use Bash on Linux or macOS, or Git Bash on Windows.' ;;
    esac
    if [[ $use_winget == true ]]; then
        diagnostic '--winget requires Git Bash on Windows. Run without --winget on Linux or macOS.'
    fi

    local need_gh=false need_age=false need_jq=false
    version_at_least gh 2 87 || need_gh=true
    if [[ $offboard == false ]] && { ! version_at_least age 1 4 || ! version_at_least age-keygen 1 4; }; then need_age=true; fi
    jq_works || need_jq=true
    if [[ $need_gh == false && $need_age == false && $need_jq == false ]]; then return; fi

    case "$(uname -m)" in
        x86_64|amd64) arch=amd64 ;;
        arm64|aarch64) arch=arm64 ;;
        *) diagnostic 'Automatic tool setup supports x86-64 and ARM64. Install the missing tools manually on this architecture.' ;;
    esac
    # SHA-256 digests of the exact official release assets, reviewed with the version pins above.
    case "$age_os-$arch" in
        linux-amd64)
            gh_digest=a476449fa9625413c54a3734eded62e9e480e49f421ff08e7f3b3879c059a033
            age_digest=63d2f666efd5456eff86c956449ecb322f2b6eb6c5a5af4714ebb318650867cd
            jq_digest=020468de7539ce70ef1bceaf7cde2e8c4f2ca6c3afb84642aabc5c97d9fc2a0d ;;
        linux-arm64)
            gh_digest=5e8a0c51e1a8345f36bd0b8bb88604b6a5388df16f3ab3e3b9b6d794fa223a67
            age_digest=2d6f8a8c3eb30f365103993601a71fce71e57eeccf6a4c43c42192f899eab436
            jq_digest=6bc62f25981328edd3cfcfe6fe51b073f2d7e7710d7ef7fcdac28d4e384fc3d4 ;;
        darwin-amd64)
            gh_digest=f43a04a5ffe0717e2e39d7591cbc50db24c6c38d09d0ea4998be27cd197758e3
            age_digest=1e85787809b37cd1917f67029f47f47ee9c9940545beb1f60e08ee5feac3fade
            jq_digest=e80dbe0d2a2597e3c11c404f03337b981d74b4a8504b70586c354b7697a7c27f ;;
        darwin-arm64)
            gh_digest=22b2b723dfbc69b6022b1b08604ff51c0db5aa8b6774b4ced1a47b8413a995d6
            age_digest=4df1e454ac5385da12332df159e74c1c834cd59aac80dc084d0dcac3a9ce4876
            jq_digest=a9fe3ea2f86dfc72f6728417521ec9067b343277152b114f4e98d8cb0e263603 ;;
    esac
    command -v "${hash_tool[0]}" >/dev/null || diagnostic "Missing ${hash_tool[0]}; cannot verify downloads."
    mkdir -m 0700 "$work/bin"
    if [[ $need_gh == true ]]; then
        asset="gh_${gh_version}_${gh_os}_$arch.$archive"
        member="${asset%."$archive"}/bin/gh"
        download "https://github.com/cli/cli/releases/download/v$gh_version/$asset" "$gh_digest"
        extract_binary "$asset" "$member" gh
    fi
    if [[ $need_age == true ]]; then
        asset="age-$age_version-$age_os-$arch.tar.gz"
        download "https://github.com/FiloSottile/age/releases/download/$age_version/$asset" "$age_digest"
        extract_binary "$asset" age/age age
        extract_binary "$asset" age/age-keygen age-keygen
    fi
    if [[ $need_jq == true ]]; then
        download "https://github.com/jqlang/jq/releases/download/$jq_version/jq-$jq_os-$arch" "$jq_digest"
        mv -- "$work/download" "$work/bin/jq"
        chmod 0700 "$work/bin/jq"
    fi
    export PATH="$work/bin:$PATH"
    verify_tools "$offboard"
}

main() {
    local repo=andotta/infra revision helper use_winget=false offboard=false
    if [[ ${1:-} == --winget ]]; then use_winget=true; shift; fi
    if [[ ${1:-} == --reinstall ]]; then
        if (( $# > 3 )) || { (( $# >= 2 )) && [[ ! $2 =~ ^[a-z][a-z0-9-]{0,62}$ || $2 == fixture-* ]]; } ||
            { (( $# == 3 )) && [[ $3 != script && $3 != iso ]]; }; then
            diagnostic 'Usage: enroll.sh --reinstall [hostname [script|iso]]'
        fi
    fi
    if [[ ${1:-} == --offboard ]]; then offboard=true; fi
    work=$(mktemp -d "${TMPDIR:-/tmp}/andotta-enroll-launcher.XXXXXX")
    trap cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    trap 'exit 129' HUP
    prepare_tools "$use_winget" "$offboard"
    if ! gh auth status --hostname github.com >/dev/null 2>&1; then
        printf 'Sign in with your authorized Andotta GitHub operator account.\n' >&2
        { exec 3</dev/tty; } 2>/dev/null || diagnostic 'GitHub sign-in needs an interactive terminal.'
        gh auth login --hostname github.com --web --git-protocol https --skip-ssh-key <&3 ||
            diagnostic 'GitHub sign-in failed or was cancelled.'
        exec 3<&-
    fi
    if ! revision=$(gh api "repos/$repo/commits/main" --jq .sha) || [[ ! ${revision%$'\r'} =~ ^[0-9a-f]{40}$ ]]; then
        diagnostic "Could not resolve main in $repo. Check your GitHub account and operator access."
    fi
    revision=${revision%$'\r'}

    helper=$work/enroll-node.sh
    if ! gh api -H 'Accept: application/vnd.github.raw+json' \
        "repos/$repo/contents/tools/enroll-node.sh?ref=$revision" > "$helper" || [[ ! -s $helper ]]; then
        diagnostic "Could not download the enrollment helper from $repo."
    fi
    bash -n "$helper"
    if [[ ${1:-} == --reinstall ]] && ! grep -Fxq '# ANDOTTA_LAUNCHER_SUPPORTS_FLEET_REINSTALL' "$helper"; then
        diagnostic 'Reinstall is not available on andotta/infra main yet. Do not use offboarding as a substitute.'
    fi
    # The public launcher may be updated before the private helper. Leave enrollment
    # unchanged, and give offboarding a clear rollout error instead of invoking old logic.
    if [[ $offboard == true ]] && ! grep -Fxq '# ANDOTTA_LAUNCHER_SUPPORTS_OFFBOARD' "$helper"; then
        diagnostic 'Offboarding is not available on andotta/infra main yet. Try again after the offboarding changes are merged.'
    fi
    printf 'Using Andotta node helper from %s\n' "$revision"
    bash "$helper" "$@" </dev/null
}

main "$@"
