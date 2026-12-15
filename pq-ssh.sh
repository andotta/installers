#!/usr/bin/env bash
set -euo pipefail

install_windows() {
  powershell.exe -NoProfile -NonInteractive -Command \
    'Invoke-RestMethod https://raw.githubusercontent.com/andotta/installers/main/pq-ssh.ps1 -ErrorAction Stop | Invoke-Expression'
}

install_macos() {
  echo "[macOS] Installing/upgrading OpenSSH via Homebrew..."
  if ! command -v brew >/dev/null 2>&1; then
    echo "Homebrew is required. Install it from https://brew.sh first." >&2
    exit 1
  fi

  if brew list --versions openssh >/dev/null 2>&1; then
    brew upgrade openssh
  else
    brew install openssh
  fi

  local brew_bin
  brew_bin="$(brew --prefix)/bin"
  local shell_rc="${HOME}/.zshrc"
  [[ "${SHELL:-}" == */bash ]] && shell_rc="${HOME}/.bash_profile"

  if ! grep -q "${brew_bin}" "$shell_rc" 2>/dev/null; then
    echo "export PATH=\"${brew_bin}:\$PATH\"" >> "$shell_rc"
  fi

  verify_ssh "$(brew --prefix openssh)/bin"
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
      sudo pacman -S --needed --noconfirm openssh
      ;;
    *)
      echo "[Linux] Distro '${ID:-unknown}' is not automated here. Install OpenSSH 10.6+ via your package manager." >&2
      exit 1
      ;;
  esac

  verify_ssh /usr/bin
}

verify_ssh() (
  local bin=$1 version keys tmp
  version=$("$bin/ssh" -V 2>&1)
  keys=$("$bin/ssh" -Q key)
  if [[ ! $version =~ ^OpenSSH_([0-9]+)\.([0-9]+)(p[0-9]+)?([,[:space:]]|$) ]] ||
     (( BASH_REMATCH[1] < 10 || (BASH_REMATCH[1] == 10 && BASH_REMATCH[2] < 6) )) ||
     ! grep -Fxq ssh-mldsa44-ed25519 <<< "$keys"; then
    echo "OpenSSH 10.6+ with ssh-mldsa44-ed25519 required; found $version" >&2
    exit 1
  fi
  umask 077
  tmp=$(mktemp -d)
  trap 'rm -rf -- "$tmp"' EXIT
  if ! "$bin/ssh-keygen" -q -t mldsa44-ed25519 -N '' -f "$tmp/probe" </dev/null ||
     ! grep -q '^ssh-mldsa44-ed25519 ' "$tmp/probe.pub"; then
    echo "Failed to generate an ssh-mldsa44-ed25519 test key." >&2
    exit 1
  fi
  printf 'Verified ssh-mldsa44-ed25519. Use:\n%q -V\n%q -t mldsa44-ed25519\n' "$bin/ssh" "$bin/ssh-keygen"
)

case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) install_windows ;;
  Darwin)               install_macos ;;
  Linux)                install_linux ;;
  *)
    echo "Unsupported OS: $(uname -s)" >&2
    exit 1
    ;;
esac
