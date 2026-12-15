# Andotta installers

## Add a node

Use the [operator guide](https://github.com/andotta/infra/blob/main/docs/enroll-node.md) to prepare the node and merge its inventory entry. On your **workstation**, run this in Bash on Linux or macOS, or in **Git Bash** on Windows:

```bash
curl -fsSL https://raw.githubusercontent.com/andotta/installers/main/enroll.sh | bash
```

The command handles [first-run identity setup](#github-sign-in-and-age-identity), then lets you choose a fleet, node, and mode by number or name. Bash 4+ can complete a unique name when you press Tab. Enter at the **mode** prompt selects `script`. Type `q`, press Ctrl+C, or enter an invalid choice to stop before starting enrollment. The helper loads node names from the private inventory on each run and requires a final `yes` before it requests a token.

Pick the mode based on the **node** you are setting up:

| Mode | When to use it |
| --- | --- |
| `script` | Keep Debian or Proxmox VE already installed on the node. Run the command the helper gives you in the node's root console. |
| `generic` | For a DHCP host already at the [standard ISO](#installation-media) installed-disk enrollment prompt. |
| `iso` | For a fresh install with reviewed network settings. The helper verifies and reuses the shared installer for your OS. The encrypted token carries the hostname and network settings. |

Both ISO modes erase the selected disk during installation.

## Reinstall a node

From Git Bash on Windows or Bash on Linux/macOS, run:

```bash
curl -fsSL https://raw.githubusercontent.com/andotta/installers/main/enroll.sh | bash -s -- --reinstall
```

Choose a fleet, node and compatible mode from the private inventory. You can also use `--reinstall <hostname> script` to keep an existing OS and its verified host pin, or `--reinstall <hostname> iso` for a fresh installation on one empty disk. Private cloud and control-plane hosts require their separate recovery procedures. The helper requires a reviewed `planned` record, checks the revision again after you type `reinstall <hostname>`, and guides you through the encrypted handoff. No separate offboard command is needed.

Follow the [replacement guide](https://github.com/andotta/infra/blob/main/docs/enroll-node.md#reinstall-an-existing-node) to verify backups, console access and the old peer before confirming. Only explicitly supported offline replacements can retire a peer. ISO installation erases the selected disk. The token lifetime is four hours for `iso` or 20 minutes for `script` and `generic`.

## Offboard a node

Run the same launcher from Bash on Linux or macOS, or from Git Bash on Windows:

```bash
curl -fsSL https://raw.githubusercontent.com/andotta/installers/main/enroll.sh | bash -s -- --offboard
```

Choose a fleet and node from the private inventory on `main`, or put the hostname after `--offboard` to skip the menus. Offboarding needs GitHub access but no local infrastructure checkout, Bun, Python, age identity, or clipboard tool. If the launcher says the helper or report workflow is not available yet, wait for the offboarding changes to reach `andotta/infra` `main`; the enrollment command still works.

1. Type `report` to open the workflow in GitHub (or copy the printed link). Choose **Run workflow** on `main` and enter the printed hostname in `host`. If you cannot run the workflow, ask an authorized operator to run it and share the result.
2. Read the successful run’s summary, check that it covers the printed `main` revision, and resolve any blockers before proposing removal.
3. Type `propose <hostname>` with the actual hostname to open the inventory file. Use the file menu to delete the file **on a new branch**, open a PR against `main`, and link the report. Leave the PR for review.

The launcher makes no repository changes and runs no workflow itself. The proposal removes an inventory entry only; it does not revoke access, remove a mesh peer, or delete a VM.

## Workstation setup

You need Bash and `curl` to run the one-liner. It prompts for GitHub sign-in if needed. You can also run the [workstation check](#workstation-check) before a node is ready.

The launcher reuses supported tools: `gh` 2.87.0 or newer and a working `jq`; enrollment also uses `age` and `age-keygen` 1.4.0 or newer. If a tool is missing or unsupported:

- **Windows (Git Bash):** WinGet installs or upgrades the tool permanently. There is no temporary download fallback.
- **Linux and macOS (x64 and arm64):** The launcher downloads a pinned release, verifies its SHA-256 checksum, and uses it from a temporary directory that it removes on exit. It does not use `sudo` or a package manager or change your system `PATH`.

- [Windows (Git Bash)](#windows-git-bash)
- [macOS](#macos)
- [Linux](#linux)

### Windows Git Bash

Open **Git Bash** from [Git for Windows](https://gitforwindows.org/), which provides `curl`. If you need to install Git for Windows, run `winget install --id Git.Git --exact` in PowerShell.

Use the [enrollment command](#add-a-node) or [offboarding command](#offboard-a-node) in Git Bash. The launcher refreshes `PATH` for the run as needed to find tools already installed or installed during setup. Follow any WinGet prompts. If prompts do not work in MinTTY, open Git Bash in Windows Terminal. If WinGet is unavailable, install or update [Microsoft App Installer](https://learn.microsoft.com/en-us/windows/package-manager/winget/), then reopen Git Bash and try again. Older commands with `--winget` as the first argument still work; the flag is no longer needed.

### macOS

Apple provides Bash, `curl`, and `pbcopy`. If automatic setup is unavailable, use [Homebrew](https://brew.sh/) to install the tools with `brew install gh age jq`, or run `brew upgrade` for an outdated package.

### Linux

Use a local desktop session so the helper can copy the token. You need `curl` and a clipboard tool for your desktop; the helper does not install these. On Debian or Ubuntu, install missing prerequisites with `sudo apt install curl wl-clipboard` on Wayland or `sudo apt install curl xclip` on X11.

If automatic setup is unavailable, use your distro's packages (for example, `sudo apt install gh age jq` on Debian or Ubuntu). If the distro packages are too old, see the [official GitHub CLI installation instructions](https://github.com/cli/cli/blob/trunk/docs/install_linux.md) and [official age releases](https://github.com/FiloSottile/age/releases/latest).

### GitHub sign-in and age identity

Use the [normal enrollment command](#add-a-node) with your own GitHub operator account. Keep using the age identity you already use for enrollment on that workstation, or restore it from an approved secure backup. The default location is `%USERPROFILE%\operator-identity.txt` on Windows and `~/operator-identity.txt` on macOS and Linux. If you keep it elsewhere, set `ANDOTTA_AGE_IDENTITY` to the file path before running the command.

If this workstation has no enrollment identity to reuse, type `create` when prompted. Your GitHub account can have any number of approved workstations, each with its own key.

If the helper directs you to GitHub's new-file page, use these steps. If it directs you to an existing recipient file instead, follow the [private operator guide](https://github.com/andotta/infra/blob/main/docs/enroll-node.md#2-check-your-workstation) for the approval flow on `main`.

1. The helper copies a JSON record containing only the device `label` and its public age `recipient`. If GitHub doesn't prefill the filename, use the exact path printed in the terminal.
2. Paste the record into the new file and open a pull request from a new branch. You can edit the label; leave the filename and recipient as shown.
3. After an administrator reviews and merges the pull request, press Enter in the same terminal to check `main` and continue. If you closed the terminal while waiting, rerun the normal command.

The private identity file decrypts enrollment tokens locally. Keep it on your workstation and back it up in approved secure storage. Never upload the identity file, include it in a pull request, or copy it to a node.

### Workstation check

```bash
curl -fsSL https://raw.githubusercontent.com/andotta/installers/main/enroll.sh | bash -s -- --check
```

`--check` is read-only for enrollment: it does not create an identity, open an approval request, or issue a token. The launcher may still prepare tools or prompt for GitHub sign-in. A passing check confirms repository access, tests local encryption and decryption, and verifies that your local identity is approved on `main`.

Sign in with the GitHub account authorized to access private `andotta/infra` and run its enrollment workflows. If you have `gh` installed and are signed into the wrong account, use `gh auth status --hostname github.com` to check and `gh auth switch --hostname github.com` to select the operator account. If access still fails, check your repository access and any required organization SSO authorization.

Before [enrolling a node](#add-a-node), turn off clipboard history and sync on the workstation (including Universal Clipboard on macOS). For removal, see [Offboard a node](#offboard-a-node).

## Installation media

Download the amd64 installer for your fleet from the [latest generic release](https://github.com/andotta/installers/releases/latest):

- [Debian (Orbits and Alloys)](https://github.com/andotta/installers/releases/latest/download/andotta-debian-static.iso)
- [Proxmox VE (Elements)](https://github.com/andotta/installers/releases/latest/download/andotta-proxmox-static.iso)
- [SHA256SUMS](https://github.com/andotta/installers/releases/latest/download/SHA256SUMS)

Download the ISO and the checksum manifest from the same release. In Linux Bash or Git Bash, run `sha256sum --check --ignore-missing SHA256SUMS` in their download directory. On macOS, use `shasum -a 256 -c --ignore-missing SHA256SUMS`. Confirm it reports `OK` for your ISO.

**Installation erases the selected disk.** Attach only one empty disk, boot from the ISO once, then detach it and boot from disk. Paste the token once at the hidden console prompt. The installer applies networking locally before enrollment. For static IPv4 or IPv6, use `iso` mode so the helper supplies the reviewed settings. Keep the token private. The helper verifies an existing download in the same directory before reusing it.

If the host already has Debian or Proxmox installed, keep its OS. Use the checksum-pinned `andotta-enroll.sh` command from the issuance run instead of booting an ISO.

## Post-quantum SSH

Hybrid `ssh-mldsa44-ed25519` authentication requires OpenSSH 10.6+ on both the client and server. Post-quantum key exchange alone is not enough.

**Bash:** Linux (Debian 13, Fedora, Arch), macOS with Homebrew, Git Bash, other MSYS environments (including Miniconda), or Cygwin:

```bash
curl -fsSL https://raw.githubusercontent.com/andotta/installers/main/pq-ssh.sh | bash
```

**Windows PowerShell or CMD:**

```powershell
powershell.exe -NoProfile -Command "irm https://raw.githubusercontent.com/andotta/installers/main/pq-ssh.ps1 | iex"
```

On **Windows 10/11 (x64 or ARM64)**, approve the administrator prompt. The installer verifies the SHA-256 of a Git for Windows release, extracts the SSH client tools and their runtime under `C:\Program Files\Andotta PQ SSH`, and tests a disposable hybrid key before putting that directory first on the system `PATH`. This changes the default client for all users. Windows OpenSSH stays installed.

**Fully exit Windows Terminal, CMD, PowerShell and any IDEs** and reopen them. Run `ssh -V` in a new CMD window: it should report `OpenSSH_10.6p2`. If it still shows `OpenSSH_for_Windows_9.5p2`, sign out and back in, then check `where ssh`. Git Bash and other MSYS shells can prepend their own tools; use the verified installation path if their `ssh -V` is older.

On **Linux** the installer updates OpenSSH via Debian 13 backports, Fedora's `dnf` or Arch's `pacman`. On **macOS** it installs or upgrades Homebrew OpenSSH. Use `ssh-keygen -t mldsa44-ed25519` to create a key when needed. Don't overwrite an existing key.

**Legacy Windows shims:** If an older installer added `C:\ProgramData\pq-ssh` to the system `PATH`, remove only that entry. Delete only `.cmd` files there that you confirm forward to Git's `usr\bin`, then restart terminals and IDEs.
