#!/usr/bin/env bash
# Public workstation entry point. Enrollment logic is kept in andotta/infra.
set +x
set -euo pipefail
umask 077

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

jq_works() { command -v jq >/dev/null && jq -ben '"test" | gsub("t"; "") == "es"' >/dev/null 2>&1; }

verify_tools() {
    version_at_least gh 2 87 || diagnostic 'GitHub CLI 2.87.0 or newer was not found after setup. Check PATH.'
    if ! version_at_least age 1 4 || ! version_at_least age-keygen 1 4; then
        diagnostic 'age and age-keygen 1.4.0 or newer were not found after setup. Check PATH.'
    fi
    jq_works || diagnostic 'Could not run jq after setup. Check PATH.'
}

prepare_with_winget() {
    command -v winget.exe >/dev/null || diagnostic 'WinGet is unavailable. Update Microsoft App Installer or rerun without --winget for temporary tools.'
    if ! command -v powershell.exe >/dev/null || ! command -v cygpath >/dev/null; then
        diagnostic 'Windows PowerShell and cygpath are required to refresh PATH after WinGet setup.'
    fi

    local package windows_path refreshed_path
    { exec 3</dev/tty; } 2>/dev/null || diagnostic '--winget requires an interactive terminal for installer prompts.'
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
        ' <&3 || diagnostic "WinGet could not set up $package. Resolve the error above, or rerun without --winget."
    done
    exec 3<&-

    # WinGet modifies the Windows registry, not the environment of this Bash process.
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
    # Keep Git Bash ahead of Windows system commands such as find.exe and bash.exe.
    export PATH="$PATH:$refreshed_path"
    hash -r
    verify_tools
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
    local archive=$1 member=$2 tool=$3 target="$work/bin/$3$suffix"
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
    local use_winget=$1
    local os arch gh_version=2.106.0 age_version=v1.4.0 jq_version=jq-1.8.1
    local gh_os age_os jq_os archive gh_digest age_digest jq_digest asset member
    local suffix='' jq_arch
    local hash_tool=(sha256sum)
    os=$(uname -s)
    case "$os" in
        Linux) setup_anchor=linux; gh_os=linux; age_os=linux; jq_os=linux; archive=tar.gz ;;
        Darwin) setup_anchor=macos; gh_os=macOS; age_os=darwin; jq_os=macos; archive=zip; hash_tool=(shasum -a 256) ;;
        MINGW*|MSYS*) setup_anchor=windows-git-bash; gh_os=windows; age_os=windows; jq_os=windows
            archive=zip; suffix=.exe ;;
        *) diagnostic 'Use Bash on Linux or macOS, or Git Bash on Windows.' ;;
    esac
    if [[ $use_winget == true && $gh_os != windows ]]; then
        diagnostic '--winget requires Git Bash on Windows. Run without --winget on Linux or macOS.'
    fi

    local need_gh=false need_age=false need_jq=false
    version_at_least gh 2 87 || need_gh=true
    if ! version_at_least age 1 4 || ! version_at_least age-keygen 1 4; then need_age=true; fi
    jq_works || need_jq=true
    if [[ $need_gh == false && $need_age == false && $need_jq == false ]]; then return; fi

    if [[ $use_winget == true ]]; then
        local packages=()
        if [[ $need_gh == true ]]; then packages+=(GitHub.cli); fi
        if [[ $need_age == true ]]; then packages+=(FiloSottile.age); fi
        if [[ $need_jq == true ]]; then packages+=(jqlang.jq); fi
        prepare_with_winget "${packages[@]}"
        return
    fi

    case "$(uname -m)" in
        x86_64|amd64) arch=amd64 ;;
        arm64|aarch64) arch=arm64 ;;
        *) diagnostic 'Automatic tool setup supports x86-64 and ARM64. Install the missing tools manually on this architecture.' ;;
    esac
    jq_arch=$arch
    # jq 1.8.1 has no native Windows ARM64 release. Windows ARM64 runs its x64 build.
    if [[ $jq_os == windows ]]; then jq_arch=amd64; fi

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
        windows-amd64)
            gh_digest=d406f442ca0baa3d3e9c695e9cded1aa48e67dad3294b8947e5ab84f980b4844
            age_digest=127128b0b996b289f83515cf623665c720260cbfbb3546fbf5954e5f50b7b45f
            jq_digest=23cb60a1354eed6bcc8d9b9735e8c7b388cd1fdcb75726b93bc299ef22dd9334 ;;
        windows-arm64)
            gh_digest=6099b15d88eb96b7955050e84bd002432f9572857402d7f342c87cfaeaa83082
            age_digest=30ba340886f9841ba92b6b53c486356ba80d6f8646894e7397cce73d7b5d22a3
            jq_digest=23cb60a1354eed6bcc8d9b9735e8c7b388cd1fdcb75726b93bc299ef22dd9334 ;;
    esac
    command -v "${hash_tool[0]}" >/dev/null || diagnostic "Missing ${hash_tool[0]}; cannot verify downloads."
    mkdir -m 0700 "$work/bin"
    if [[ $need_gh == true ]]; then
        asset="gh_${gh_version}_${gh_os}_$arch.$archive"
        member="${asset%."$archive"}/bin/gh$suffix"
        if [[ $gh_os == windows ]]; then member=bin/gh.exe; fi
        download "https://github.com/cli/cli/releases/download/v$gh_version/$asset" "$gh_digest"
        extract_binary "$asset" "$member" gh
    fi
    if [[ $need_age == true ]]; then
        local age_archive=tar.gz
        if [[ $age_os == windows ]]; then age_archive=zip; fi
        asset="age-$age_version-$age_os-$arch.$age_archive"
        download "https://github.com/FiloSottile/age/releases/download/$age_version/$asset" "$age_digest"
        extract_binary "$asset" "age/age$suffix" age
        extract_binary "$asset" "age/age-keygen$suffix" age-keygen
    fi
    if [[ $need_jq == true ]]; then
        download "https://github.com/jqlang/jq/releases/download/$jq_version/jq-$jq_os-$jq_arch$suffix" "$jq_digest"
        mv -- "$work/download" "$work/bin/jq$suffix"
        chmod 0700 "$work/bin/jq$suffix"
    fi
    export PATH="$work/bin:$PATH"
    verify_tools
}

main() {
    local repo=andotta/infra revision helper use_winget=false
    if [[ ${1:-} == --winget ]]; then use_winget=true; shift; fi
    work=$(mktemp -d "${TMPDIR:-/tmp}/andotta-enroll-launcher.XXXXXX")
    trap cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    trap 'exit 129' HUP
    prepare_tools "$use_winget"
    if ! gh auth status --hostname github.com >/dev/null 2>&1; then
        printf 'Sign in with the GitHub account authorized for Andotta enrollment.\n' >&2
        { exec 3</dev/tty; } 2>/dev/null || diagnostic 'GitHub sign-in needs an interactive terminal.'
        gh auth login --hostname github.com --web --git-protocol https --skip-ssh-key <&3 ||
            diagnostic 'GitHub sign-in failed or was cancelled.'
        exec 3<&-
    fi
    if ! revision=$(gh api "repos/$repo/commits/main" --jq .sha) || [[ ! $revision =~ ^[0-9a-f]{40}$ ]]; then
        diagnostic "Could not resolve main in $repo. Check your GitHub account and operator access."
    fi

    helper=$work/enroll-node.sh
    if ! gh api -H 'Accept: application/vnd.github.raw+json' \
        "repos/$repo/contents/tools/enroll-node.sh?ref=$revision" > "$helper" || [[ ! -s $helper ]]; then
        diagnostic "Could not download the enrollment helper from $repo."
    fi
    bash -n "$helper"
    printf 'Using Andotta enrollment helper from %s\n' "$revision"
    bash "$helper" "$@" </dev/null
}

main "$@"
