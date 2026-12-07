# Andotta installers

## Add a node

First complete [workstation setup](#workstation-setup) and use the [operator guide](https://github.com/andotta/infra/blob/main/docs/enroll-node.md) to prepare the node and merge its inventory entry. Then run this on your **workstation** in Bash on Linux or macOS, or in **Git Bash** on Windows:

```bash
curl -fsSL https://raw.githubusercontent.com/andotta/installers/main/enroll.sh | bash
```

Choose a fleet, node, and mode by number or name. Bash 4+ can complete a unique name when you press Tab. Enter at the **mode** prompt selects `script`. Type `q`, press Ctrl+C, or enter an invalid choice to stop before starting enrollment. The helper loads node names from the private inventory on each run and requires a final `yes` before it requests a token.

Pick the mode based on the **node** you are setting up:

| Mode | When to use it |
| --- | --- |
| `script` | Keep Debian or Proxmox VE already installed on the node. Run the command the helper gives you in the node's root console. |
| `generic` | For a fresh install with the [standard ISO](#installation-media). Boot the installed node from disk and wait for its enrollment token prompt before running the helper. |
| `iso` | For a fresh install that needs node-specific network settings built into the ISO. The helper builds and downloads an ISO that **publicly exposes the node's hostname and configured addresses**. |

Both ISO modes erase the selected disk during installation.

## Workstation setup

Install the tools for your platform, then [sign in, restore your existing age identity, and run the workstation check](#github-sign-in-and-age-identity). You can do the workstation check before a node is ready.

- [Windows (Git Bash)](#windows-git-bash)
- [macOS](#macos)
- [Linux](#linux)

### Windows Git Bash

Git for Windows does not include `age`. If Git Bash reports `age: command not found` or `Missing age`, open **PowerShell** and install the package that provides both `age.exe` and `age-keygen.exe`:

```powershell
winget install --id FiloSottile.age --exact --source winget
```

If WinGet reports that age is already installed but the version is below `1.4.0`, run this in PowerShell:

```powershell
winget upgrade --id FiloSottile.age --exact --source winget
```

On a new workstation, also install any of these missing tools in PowerShell. If `winget` itself is missing, [install or update Microsoft's App Installer](https://learn.microsoft.com/windows/package-manager/winget/).

```powershell
winget install --id Git.Git --exact --source winget
winget install --id GitHub.cli --exact --source winget
winget install --id jqlang.jq --exact --source winget
```

**Close all Git Bash windows and open a fresh Git Bash from the Start menu** so it picks up the updated Windows `PATH`. Verify the tools in **Git Bash**, where you'll run enrollment:

```bash
age --version
age-keygen --version
gh --version
jq --version
curl --version
```

Both age commands must report `1.4.0` or newer; `gh` must report `2.87.0` or newer. To upgrade `gh`, run `winget upgrade --id GitHub.cli --exact --source winget` in PowerShell and reopen Git Bash again.

If WinGet installed age but a fresh Git Bash still cannot find it, add the default per-user WinGet links directory to this Git Bash session and verify again:

```bash
export PATH="$PATH:$(cygpath -u "$LOCALAPPDATA")/Microsoft/WinGet/Links"
age --version
age-keygen --version
```

#### Optional Windows setup

Download and review [`enroll-windows.ps1`](enroll-windows.ps1), then run the check in PowerShell. `-InstallDependencies` lets the launcher install or upgrade the required tools through WinGet, and it can prompt you to sign in. Restore your [existing age identity](#github-sign-in-and-age-identity) first. `-Check` does not issue a token.

```powershell
.\enroll-windows.ps1 -Check -InstallDependencies
```

To enroll with the launcher, run `.\enroll-windows.ps1 -Fleet orbits -Node new-orbit -Mode script`, replacing the example fleet, hostname, and mode with your own.

### macOS

With [Homebrew](https://brew.sh/), run `brew install gh age jq` in Terminal. Apple provides Bash, `curl`, and `pbcopy`. Run `gh --version`, `age --version`, and `age-keygen --version`: `gh` must be `2.87.0` or newer and both age tools must be `1.4.0` or newer. If an installed Homebrew package is too old, run `brew upgrade gh` or `brew upgrade age` as needed.

### Linux

Use a local desktop session so the helper can copy the token. Install `gh`, `age` (including `age-keygen`), `jq`, `curl`, and a clipboard tool for your desktop. For example, on Debian or Ubuntu:

```bash
sudo apt update
sudo apt install gh age jq curl
```

On Wayland, run `sudo apt install wl-clipboard`; on X11, run `sudo apt install xclip`. Run `gh --version`, `age --version`, and `age-keygen --version`. If your distro's packages are too old, use the [official GitHub CLI installation instructions](https://github.com/cli/cli/blob/trunk/docs/install_linux.md) for `gh` `2.87.0` or newer and the [official age releases](https://github.com/FiloSottile/age/releases/latest) for `age` and `age-keygen` `1.4.0` or newer. Verify that your shell finds the updated versions before continuing.

### GitHub sign-in and age identity

1. In Bash (Git Bash on Windows), sign in with the GitHub account authorized to access private `andotta/infra` and run its enrollment workflows. `gh auth status` shows the active account. If you have multiple accounts signed in, use `gh auth switch --hostname github.com` to select the operator account. If access still fails, check your repository access and any required organization SSO authorization.

   ```bash
   gh auth login --hostname github.com --web --git-protocol https
   gh auth status --hostname github.com
   ```

2. Restore the **existing operator age identity file** from approved secure storage. It is the private key matching the public recipient configured for Andotta enrollment; the helper needs it to decrypt the enrollment token locally. Keep it private and on your workstation. Don't generate a new identity, upload the file, or copy it to the node.

   - Windows: `%USERPROFILE%\operator-identity.txt`
   - macOS and Linux: `~/operator-identity.txt`

   For a different location, set `ANDOTTA_AGE_IDENTITY` in the shell that will run enrollment. For example, `export ANDOTTA_AGE_IDENTITY="/path/to/operator-identity.txt"` in Bash or `export ANDOTTA_AGE_IDENTITY='C:/path/to/operator-identity.txt'` in Git Bash.

3. Check your workstation without issuing a token:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/andotta/installers/main/enroll.sh | bash -s -- --check
   ```

   A passing check confirms read access to the private repository and tests that the local age identity works with a sample message. It cannot verify that the identity matches the recipient configured for enrollment.

Before [enrolling a node](#add-a-node), turn off clipboard history and sync on the workstation (including Universal Clipboard on macOS). For cleanup, see the [operator guide](https://github.com/andotta/infra/blob/main/docs/enroll-node.md#clean-up-or-remove-a-node).

## Installation media

Download the amd64 installer for your fleet from the [latest generic release](https://github.com/andotta/installers/releases/latest):

- [Debian (Orbits and Alloys)](https://github.com/andotta/installers/releases/latest/download/andotta-debian-static.iso)
- [Proxmox VE (Elements)](https://github.com/andotta/installers/releases/latest/download/andotta-proxmox-static.iso)
- [SHA256SUMS](https://github.com/andotta/installers/releases/latest/download/SHA256SUMS)

Download the ISO and the checksum manifest from the same release. In Linux Bash or Git Bash, run `sha256sum --check --ignore-missing SHA256SUMS` in their download directory. On macOS, use `shasum -a 256 -c --ignore-missing SHA256SUMS`. Confirm it reports `OK` for your ISO.

**Installation erases the selected disk.** Attach only one empty disk, boot from the ISO once, then detach it and boot from disk. Generic media tries DHCP at first boot and prompts for static IPv4 if it cannot get a lease and default route. At the token prompt, follow the enrollment guide in `generic` mode.

If the host already has Debian or Proxmox installed, keep its OS. Use the checksum-pinned `andotta-enroll.sh` command from the issuance run instead of booting an ISO.
