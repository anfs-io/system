# fedora-44

Fedora 44 from Fedora's own Cloud Base image (Generic, qcow2): cloud-init built in, no installer.
What machines run from; for an image that leaves pmm (an export to hardware, a ventoy stick, cim)
there is `fedora-44-netinst`, installed from the netinst ISO.

| File | What it is |
| --- | --- |
| `image.yml` | arm64 and amd64, the cloud image's id (`isos/isos.yml` pins each arch's sum) |
| `provision/10-base.sh` | the guest agent |
| `test.sh` | what `pmm image test fedora-44` checks on a throwaway boot |

`pmm image show fedora-44` lists each with its path, and the cloud image each arch starts from.

## What a machine gets

- **A first boot from a seed** (cloud-init's NoCloud, units/machines/09): the machine's
  `user_data:` runs then, once. `pmm reset` onto the build runs it again; a snapshot's reset does
  not.
- **User** `pmm` (the machine's `user:` when it sets one), cloud-init's default user: passwordless
  sudo, password locked, its key given by the seed (the image carries none).
- **SELinux** enforcing. **Network**: NetworkManager, DHCP on every ethernet interface (the seed's
  network-config).
- **A new machine at every boot of a copy**: pmm's finalize step empties `/etc/machine-id`,
  removes the ssh host keys and cleans cloud-init's record.

## Building on it

A child (`pmm image create app --from fedora-44`) starts from this build's disk and inherits its
steps' result and this `test.sh`; its boots get a seed as this one's do.
