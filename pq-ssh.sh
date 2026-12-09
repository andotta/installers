#!/usr/bin/env bash
set -euo pipefail

install_windows() {
  echo "[Windows] Updating Git for Windows (bundles OpenSSH 10.6+)..."
  winget.exe upgrade --id Git.Git -e --accept-package-agreements --accept-source-agreements || true

  local git_bin="C:\\Program Files\\Git\\usr\\bin"
  local shim_dir_win="C:\\ProgramData\\pq-ssh"
  local shim_dir_unix
  shim_dir_unix="$(cygpath -u "$shim_dir_win")"

  mkdir -p "$shim_dir_unix"

  for tool in ssh ssh-keygen scp sftp ssh-add ssh-agent; do
    cat <<EOF > "${shim_dir_unix}/${tool}.cmd"
@echo off
"${git_bin}\\${tool}.exe" %*
EOF
  done

  echo "[Windows] Prepending ${shim_dir_win} to System PATH (may prompt for UAC)..."
  powershell.exe -NoProfile -Command '
    $shim = "C:\ProgramData\pq-ssh"
    $script = @"
`$shim = "$shim"
`$p = [Environment]::GetEnvironmentVariable("Path", "Machine")
`$parts = @(`$p -split ";" | Where-Object { `$_ -and `$_ -ne `$shim })
`$newPath = (@(`$shim) + `$parts) -join ";"
[Environment]::SetEnvironmentVariable("Path", `$newPath, "Machine")
"@
    $bytes = [Text.Encoding]::Unicode.GetBytes($script)
    $b64 = [Convert]::ToBase64String($bytes)
    Start-Process powershell.exe -Verb RunAs -Wait -ArgumentList "-NoProfile", "-EncodedCommand", $b64
  '

  if ! powershell.exe -NoProfile -Command '[Environment]::GetEnvironmentVariable("Path", "Machine")' | tr -d '\r' | grep -Fq "$shim_dir_win"; then
    echo "[Windows] Failed to update System PATH (was UAC declined?)." >&2
    exit 1
  fi

  echo "[Windows] Done. Open a new terminal and verify with: ssh -V"
}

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
  MINGW*|MSYS*|CYGWIN*) install_windows ;;
  Darwin)               install_macos ;;
  Linux)                install_linux ;;
  *)
    echo "Unsupported OS: $(uname -s)" >&2
    exit 1
    ;;
esac
