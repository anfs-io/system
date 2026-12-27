# debian-13

Debian 13 (trixie) from Debian's own cloud image (`generic`, qcow2): cloud-init built in, no
installer (not `genericcloud`: its kernel has no 9p, which volumes are), so a build is a
download, a boot and the steps. The base image machines run from:
`anfs-dev` and other sources' images build on it with `from: debian-13`. For an image that leaves
pmm (an export to hardware, a ventoy stick, cim) there is `debian-13-netinst`, installed from the
netinst ISO.

| File | What it is |
| --- | --- |
| `image.yml` | arm64 and amd64, the cloud image's id (`isos/isos.yml` pins each arch's sum) |
| `provision/10-base.sh` | the guest agent |
| `test.sh` | what `pmm image test debian-13` checks on a throwaway boot |

`pmm image show debian-13` lists each with its path, and the cloud image each arch starts from.

## What a machine gets

- **A first boot from a seed** (cloud-init's NoCloud, units/machines/09): the machine's
  `user_data:` (users, keys, packages, files, commands, mounts) runs then, once. `pmm reset` onto
  the build runs it again; a snapshot's reset does not.
- **User** `pmm` (the machine's `user:` when it sets one), cloud-init's default user: passwordless
  sudo, password locked. Login is by the image's ssh key (kept with its build, copied into each machine made from it),
  which the seed gives the machine at its first boot: the image itself carries no key, so it is
  generic wherever it is pushed or exported.
- **Network**: DHCP on every ethernet interface (the seed's network-config), however many networks
  the machine is on.
- **The disk grows** to the machine's `disk:` at first boot (cloud-init's growpart).
- **A new machine at every boot of a copy**: pmm's finalize step empties `/etc/machine-id`,
  removes the ssh host keys and cleans cloud-init's record, so the next boot is a first one.

## Building on it

A child (`pmm image create web --from debian-13`) starts from this build's disk: the
`provision/10-base.sh` packages and this `test.sh` are inherited, and its own boots get a seed as
this one's do. Its own `provision/` runs on top, and nothing here runs again.

To change this image for yourself without forking it, give a higher-priority source an image of
the same name that is `from: debian-13` (`pmm image create debian-13 --from debian-13`). A newer
cloud image is a new release in `isos/isos.yml` (`iso catalog pull debian-13-generic`, then
its sums pinned) and `cloud_image:` pointed at it.
