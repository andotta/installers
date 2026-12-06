# Andotta installers

Download the amd64 installer for your fleet from the [latest generic release](https://github.com/andotta/installers/releases/latest):

- [Debian (Orbits and Alloys)](https://github.com/andotta/installers/releases/latest/download/andotta-debian-static.iso)
- [Proxmox VE (Elements)](https://github.com/andotta/installers/releases/latest/download/andotta-proxmox-static.iso)
- [SHA256SUMS](https://github.com/andotta/installers/releases/latest/download/SHA256SUMS)

Download the ISO and the checksum manifest from the same release. Verify the ISO with `sha256sum --check --ignore-missing SHA256SUMS` and confirm that it reports `OK` for your ISO.

**Installation erases the selected disk.** Attach only one empty disk, boot from the ISO once, then detach the ISO and boot from disk. Generic media tries DHCP at first boot and prompts for static IPv4 if it cannot get a lease and default route. Complete node enrollment through the [onboarding runbook](https://github.com/andotta/infra/blob/main/docs/releases.md) (operator access required).

If the host already has Debian or Proxmox installed, keep its OS. Use the checksum-pinned `andotta-enroll.sh` command from the issuance run instead of booting an ISO.

## Hydrogen: Windows launcher

After Hydrogen's reviewed `installer` network settings are merged in `andotta/infra`, paste this into **Windows PowerShell**:

```powershell
& ([scriptblock]::Create((Invoke-RestMethod 'https://raw.githubusercontent.com/andotta/installers/main/enroll-windows.ps1')))
```

The launcher sets up the tools with WinGet, signs in to GitHub if needed, then starts the Hydrogen Proxmox ISO workflow. It prints the public URL and saves a verified copy under Downloads. Use the existing operator age identity at `%USERPROFILE%\operator-identity.txt` (or set `ANDOTTA_AGE_IDENTITY`). Mount and boot the ISO using the provider console, then follow the prompt to paste the enrollment token. **Booting the ISO erases the selected disk.**
