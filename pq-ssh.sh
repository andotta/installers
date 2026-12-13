#!/usr/bin/env bash
set -euo pipefail

windows_error() {
  cat >&2 <<EOF
[Windows] $1
Close all Git Bash windows. In Command Prompt (CMD), run:
  winget upgrade --id Git.Git --exact --source winget
If the upgrade fails or no suitable update is available, install the latest
Git for Windows from https://gitforwindows.org/ with "Use bundled OpenSSH".
Reopen Git Bash and rerun this check. No PATH changes were made.
EOF
  exit 1
}

# Git Bash mounts its own Git installation at /. Never fall back to PATH:
# it may contain Windows OpenSSH or shims left by an earlier installer.
check_windows() (
  local ssh=/usr/bin/ssh.exe keygen=/usr/bin/ssh-keygen.exe version keys tmp root
  root=$(cygpath -w /) || root=unknown
  echo "[Windows] Active Bash root: $root"
  # Other MSYS environments (e.g. Miniconda) also report MINGW64.
  if [[ ! -x /git-bash.exe || ! -x /cmd/git.exe ]]; then
    cat >&2 <<'EOF'
[Windows] This shell does not appear to be Git Bash from Git for Windows.
Updating Git for Windows won't replace another shell's /usr/bin/ssh.exe.
Open Git Bash from the Start menu or run this in PowerShell (default install):
  & 'C:\Program Files\Git\git-bash.exe'
Rerun the check in that window. No PATH changes were made.
EOF
    exit 1
  fi
  [[ -x $ssh ]] || windows_error "Missing bundled $ssh."
  [[ -x $keygen ]] || windows_error "Missing bundled $keygen."

  version=$("$ssh" -V 2>&1) || windows_error "$ssh -V failed: $version"
  echo "[Windows] $ssh: $version"
  if [[ ! $version =~ ^OpenSSH_([1-9][0-9]*)\.(0|[1-9][0-9]*)(p[0-9]+)?([,[:space:]]|$) ]] ||
     (( BASH_REMATCH[1] < 10 || (BASH_REMATCH[1] == 10 && BASH_REMATCH[2] < 6) )); then
    windows_error "Bundled OpenSSH 10.6 or newer is required."
  fi
  keys=$("$ssh" -Q key) || windows_error "$ssh -Q key failed."
  if ! grep -Fxq 'ssh-mldsa44-ed25519' <<< "${keys//$'\r'/}"; then
    windows_error "$ssh does not support ssh-mldsa44-ed25519."
  fi

  # Older experimental builds can accept -t but emit a different key type.
  umask 077
  tmp=$(mktemp -d) || windows_error "Cannot create a temporary key directory."
  trap 'rm -rf -- "$tmp"' EXIT
  if ! "$keygen" -q -t mldsa44-ed25519 -N '' -f "$tmp/probe" </dev/null ||
     ! grep -q '^ssh-mldsa44-ed25519 ' "$tmp/probe.pub"; then
    windows_error "$keygen could not generate an ssh-mldsa44-ed25519 key."
  fi

  echo "[Windows] Verified ssh-mldsa44-ed25519 with $ssh and $keygen only."
  echo "Use these explicit paths in Git Bash. CMD and System PATH are unchanged."
)

install_macos() {
  echo "[macOS] Installing/upgrading OpenSSH via Homebrew..."
  if ! command -v brew >/dev/null 2>&1; then
    echo "Homebrew is required. Install it from https://brew.sh first." >&2
    exit 1
  fi

  brew install openssh || brew upgrade openssh

  local brew_bin
  brew_bin="$(brew --prefix)/bin"
  local shell_rc="${HOME}/.zshrc"
  [[ "${SHELL:-}" == */bash ]] && shell_rc="${HOME}/.bash_profile"

  if ! grep -q "${brew_bin}" "$shell_rc" 2>/dev/null; then
    echo "export PATH=\"${brew_bin}:\$PATH\"" >> "$shell_rc"
  fi

  echo "[macOS] Done. Open a new terminal and verify with: ssh -V"
}

install_linux() {
  if [[ -f /etc/os-release ]]; then
    # shellcheck disable=SC1091
    source /etc/os-release
  fi

  case "${ID:-}" in
    debian)
      if [[ "${VERSION_CODENAME:-}" == "trixie" ]]; then
        echo "[Debian 13] Enabling trixie-backports and installing OpenSSH 10.6+..."
        sudo tee /etc/apt/sources.list.d/trixie-backports.sources >/dev/null <<EOF
Types: deb
URIs: http://deb.debian.org/debian
Suites: trixie-backports
Components: main
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
EOF
        sudo apt-get update
        sudo DEBIAN_FRONTEND=noninteractive UCF_FORCE_CONFFOLD=1 apt-get install -y \
          -o Dpkg::Options::="--force-confdef" \
          -o Dpkg::Options::="--force-confold" \
          -t trixie-backports openssh-client openssh-server openssh-common
      else
        echo "[Debian] Unsupported codename '${VERSION_CODENAME:-unknown}'. Upgrade to Debian 13+ or install OpenSSH 10.6+ manually." >&2
        exit 1
      fi
      ;;
    fedora)
      echo "[Fedora] Updating OpenSSH..."
      sudo dnf upgrade -y openssh openssh-clients openssh-server
      ;;
    arch)
      echo "[Arch] Updating OpenSSH..."
      sudo pacman -Sy --noconfirm openssh
      ;;
    *)
      echo "[Linux] Distro '${ID:-unknown}' is not automated here. Install OpenSSH 10.6+ via your package manager." >&2
      exit 1
      ;;
  esac

  echo "[Linux] Done. Verify with: ssh -V"
}

case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) check_windows ;;
  Darwin)               install_macos ;;
  Linux)                install_linux ;;
  *)
    echo "Unsupported OS: $(uname -s)" >&2
    exit 1
    ;;
esac
