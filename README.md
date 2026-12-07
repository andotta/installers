# Andotta installers

## Add a node

In Bash on Linux or macOS, or in **Git Bash** on Windows:

```bash
curl -fsSL https://raw.githubusercontent.com/andotta/installers/main/enroll.sh | bash
```

The helper asks for the fleet, hostname, and installation mode. First follow the [Andotta node enrollment guide](https://github.com/andotta/infra/blob/main/docs/enroll-node.md) to add the inventory entry, install the tools, sign in as the GitHub operator and restore the existing age identity. To check your workstation without enrolling, use `bash -s -- --check` on the right side of the pipe.

`script` keeps an existing Debian or Proxmox installation; `generic` enrolls at the generic installer's first-boot prompt; `iso` builds node-specific media that publishes the node's network settings.

### Optional Windows setup

Download and review [`enroll-windows.ps1`](enroll-windows.ps1), then run it in PowerShell:

```powershell
.\enroll-windows.ps1 -Check -InstallDependencies
.\enroll-windows.ps1 -Fleet orbits -Node new-orbit -Mode script
```

Replace the example fleet and hostname with the reviewed inventory entry. `-Check` runs the shared workstation check without issuing a token. `-InstallDependencies` lets the launcher install or upgrade Git for Windows, GitHub CLI, age and jq using WinGet. The launcher can sign you in to GitHub and needs the existing operator age identity at `%USERPROFILE%\operator-identity.txt` (or `ANDOTTA_AGE_IDENTITY`). The identity stays local. For cleanup see the [enrollment guide](https://github.com/andotta/infra/blob/main/docs/enroll-node.md#clean-up-or-remove-a-node).

## Installation media

Download the amd64 installer for your fleet from the [latest generic release](https://github.com/andotta/installers/releases/latest):

- [Debian (Orbits and Alloys)](https://github.com/andotta/installers/releases/latest/download/andotta-debian-static.iso)
- [Proxmox VE (Elements)](https://github.com/andotta/installers/releases/latest/download/andotta-proxmox-static.iso)
- [SHA256SUMS](https://github.com/andotta/installers/releases/latest/download/SHA256SUMS)

Download the ISO and the checksum manifest from the same release. In Linux Bash or Git Bash, run `sha256sum --check --ignore-missing SHA256SUMS` in their download directory. On macOS, use `shasum -a 256 -c --ignore-missing SHA256SUMS`. Confirm it reports `OK` for your ISO.

**Installation erases the selected disk.** Attach only one empty disk, boot from the ISO once, then detach it and boot from disk. Generic media tries DHCP at first boot and prompts for static IPv4 if it cannot get a lease and default route. At the token prompt, follow the enrollment guide in `generic` mode.

If the host already has Debian or Proxmox installed, keep its OS. Use the checksum-pinned `andotta-enroll.sh` command from the issuance run instead of booting an ISO.
