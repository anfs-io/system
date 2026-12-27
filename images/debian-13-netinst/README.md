# debian-13-netinst

Debian 13 (trixie), installed unattended from the netinst ISO: the image for where pmm's images
go next, an export to hardware, a ventoy stick, cim. **Machines run from `debian-13`**, Debian's
own cloud image (units/machines/09): faster to build, and set up at first boot by `user_data:`.

| File | What it is |
| --- | --- |
| `image.yml` | arm64 and amd64, the ISO ids (`isos/isos.yml` pins their sums), the answer file's `vars:` |
| `preseed.cfg` | the installer's answers: one disk, the `standard` and `ssh-server` tasks, the user |
| `provision/10-base.sh` | cloud-init, the guest agent, acpid; dhcpcd on every ethernet interface |
| `test.sh` | what `pmm image test debian-13-netinst` checks on a throwaway boot |

`pmm image show debian-13-netinst` lists each with its path, and the ISO each arch installs from.

## What a machine gets

- **User** `pmm`, passwordless sudo, password locked. Login is by the image's own ssh key
  (kept with its build, copied into each machine made from it), which the installer puts in the image and `pmm
  shell` and `pmm exec` use. Root has no login.
- **Network**: dhcpcd runs DHCP on every ethernet interface, however many the machine is given.
  pmm configures nothing in this guest, so an image that replaces this must do the same.
- **A new machine at every boot of a copy**: pmm's finalize step empties `/etc/machine-id` and
  removes the ssh host keys, and a unit it installs makes new ones on first boot.
- **cloud-init** is installed (NoCloud first) for wherever an exported image goes next. pmm gives
  this image's machines no seed: `user_data:` is for the cloud images (`pmm validate machine` says so).

## Building on it

A child (`pmm image create stick --from debian-13-netinst`) starts from this build's disk: the user,
the key, `provision/10-base.sh`'s packages and this `test.sh` are inherited. To change what the
installer does (partitioning, mirror, packages), copy it (`pmm image create my-debian --copy
debian-13-netinst`) and edit `vars:` or `preseed.cfg`.

A new Debian release is a new image: a new entry in `isos/isos.yml`, a copy of this directory.
