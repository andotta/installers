# Andotta installers

## Add a node

Make sure your [workstation is ready](#workstation-setup), then use the [operator guide](https://github.com/andotta/infra/blob/main/docs/enroll-node.md) to prepare the node and merge its inventory entry. For routine enrollment, run this on your **workstation** in Bash on Linux or macOS, or in **Git Bash** on Windows:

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

You need Bash and `curl` to run the one-liner. On a new computer, [restore your operator age identity if available, or request a replacement](#github-sign-in-and-age-identity). Then run the workstation check before enrolling a node. The helper prompts for GitHub sign-in if needed, and you can run the check before a node is ready.

You do not need to install `gh`, `age`, `age-keygen`, or `jq` manually for routine use. The launcher reuses supported tools from your `PATH`. By default, if any are missing or unsupported, it downloads pinned versions from the official releases, verifies their SHA-256 checksums, and uses them from a temporary directory that it removes on exit. This default setup uses no `sudo` or package manager and makes no system `PATH` changes.

Automatic setup supports Linux and macOS on x64 and arm64, and Git Bash on Windows on x64 and arm64. On Windows arm64, the downloaded `jq` may use the x64 build through emulation.

If you already manage the tools yourself, the launcher accepts `gh` 2.87.0 or newer, `age` and `age-keygen` 1.4.0 or newer, and a working `jq` on `PATH`.

- [Windows (Git Bash)](#windows-git-bash)
- [macOS](#macos)
- [Linux](#linux)

### Windows Git Bash

Open **Git Bash** from [Git for Windows](https://gitforwindows.org/), which provides `curl`. If you need to install Git for Windows, run `winget install --id Git.Git --exact` in PowerShell.

Use the [routine enrollment command](#add-a-node) in Git Bash. No separate installs of the enrollment tools are required.

**New PC without an operator age identity?** [Restore it from secure backup if you have it](#github-sign-in-and-age-identity). If you don't have a backup, run this in Git Bash to create a local identity and get a link to propose its public recipient in a PR:

```bash
curl -fsSL https://raw.githubusercontent.com/andotta/installers/main/enroll.sh | bash -s -- --setup-identity
```

If you prefer persistent tools, put `--winget` first after `bash -s --`. The launcher uses Microsoft App Installer (WinGet) to install or upgrade only the tools missing or unsupported in your shell, and refreshes `PATH` for the run. Follow any WinGet prompts. If prompts do not work in MinTTY, open Git Bash in Windows Terminal. If WinGet is unavailable or your `PATH` still picks up an older copy of a tool, omit `--winget` to use the default temporary tools.

To run the workstation check with optional WinGet setup:

```bash
curl -fsSL https://raw.githubusercontent.com/andotta/installers/main/enroll.sh | bash -s -- --winget --check
```

#### Alternative PowerShell launcher

Download and review [`enroll-windows.ps1`](enroll-windows.ps1), then run the check in PowerShell. `-InstallDependencies` lets the launcher install or upgrade the required tools through WinGet, and it can prompt you to sign in. Restore your [existing age identity](#github-sign-in-and-age-identity) first. `-Check` does not issue a token.

```powershell
.\enroll-windows.ps1 -Check -InstallDependencies
```

To enroll with the launcher, run `.\enroll-windows.ps1 -Fleet orbits -Node new-orbit -Mode script`, replacing the example fleet, hostname, and mode with your own.

### macOS

Apple provides Bash, `curl`, and `pbcopy`. If automatic setup is unavailable, use [Homebrew](https://brew.sh/) to install the tools with `brew install gh age jq`, or run `brew upgrade` for an outdated package.

### Linux

Use a local desktop session so the helper can copy the token. You need `curl` and a clipboard tool for your desktop; the helper does not install these. On Debian or Ubuntu, install missing prerequisites with `sudo apt install curl wl-clipboard` on Wayland or `sudo apt install curl xclip` on X11.

If automatic setup is unavailable, use your distro's packages (for example, `sudo apt install gh age jq` on Debian or Ubuntu). If the distro packages are too old, see the [official GitHub CLI installation instructions](https://github.com/cli/cli/blob/trunk/docs/install_linux.md) and [official age releases](https://github.com/FiloSottile/age/releases/latest).

### GitHub sign-in and age identity

1. **Restore the existing operator age identity first**, if available from approved secure storage. This private key lets the helper decrypt enrollment tokens locally when it matches the configured public recipient. Keep it on your workstation. Never upload the identity file, include it in a PR, or copy it to a node.

   - Windows: `%USERPROFILE%\operator-identity.txt`
   - macOS and Linux: `~/operator-identity.txt`

   For a different location, set `ANDOTTA_AGE_IDENTITY` in the shell that will run enrollment. For example, `export ANDOTTA_AGE_IDENTITY="/path/to/operator-identity.txt"` in Bash or `export ANDOTTA_AGE_IDENTITY='C:/path/to/operator-identity.txt'` in Git Bash.

   If you cannot restore the existing identity on a new computer, explicitly run setup in Bash (Git Bash on Windows):

   ```bash
   curl -fsSL https://raw.githubusercontent.com/andotta/installers/main/enroll.sh | bash -s -- --setup-identity
   ```

   In Git Bash, to use persistent WinGet tools instead of the default temporary tools:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/andotta/installers/main/enroll.sh | bash -s -- --winget --setup-identity
   ```

   `--setup-identity` creates a key locally only if the identity file is missing; it reuses an existing file without overwriting it. The helper prints a prefilled GitHub link to open a PR containing only the **public age recipient**. After approval, an authorized admin applies the replacement to the existing production secret. Enrollment has one active recipient, so wait for the admin to confirm the replacement before enrolling with the new key. Routine enrollment and `--check` do not create an identity.

2. Check your workstation without issuing a token:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/andotta/installers/main/enroll.sh | bash -s -- --check
   ```

   If prompted during setup or the check, sign in with the GitHub account authorized to access private `andotta/infra` and run its enrollment workflows. If you have `gh` installed and are signed into the wrong account, use `gh auth status --hostname github.com` to check and `gh auth switch --hostname github.com` to select the operator account. If access still fails, check your repository access and any required organization SSO authorization.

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
