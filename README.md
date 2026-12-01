# Andotta generic installation media

Download the current amd64 Proxmox VE or Debian installer from the [latest release](https://github.com/andotta/iso/releases/latest). Verify both downloads with `sha256sum --check SHA256SUMS`.

- [Proxmox VE](https://github.com/andotta/iso/releases/latest/download/andotta-proxmox-generic.iso)
- [Debian](https://github.com/andotta/iso/releases/latest/download/andotta-debian-generic.iso)
- [SHA256SUMS](https://github.com/andotta/iso/releases/latest/download/SHA256SUMS)

Provision a dedicated single-disk machine with DHCP and boot the installer once. The automated installation erases the selected disk. Set the installed disk first in the regular boot order before booting from the ISO. Production operators complete enrollment through the Andotta fleet inventory.
