# A home lab, or a cluster you have

So you're setting up a home lab, or you want to run your own private cloud: your applications on
your own hardware instead of someone else's. Maybe you have a few machines in a cupboard, one big
server, or a Proxmox cluster you already run; maybe you'd rather try it all in virtual machines
first. This guide takes you from a blank machine to a working site.

**At the end** you have a Proxmox cluster (Proxmox turns your machines into one pool you run
virtual machines on), a router, a NAS for storage, DNS, a secrets store and charts of how it is
all doing. Every part of it is written down in a git repo of its own, so you change the site by
editing a file, and can rebuild it from nothing.

**What you need first:**

- One machine to drive it all from: Linux on amd64. If you start with a lab of virtual machines,
  this machine runs them too, so it needs KVM with nested virtualization turned on, and the
  memory for the nodes (the example lab below gives each of its three nodes 7 GB).
- For real machines: machines on the same network as it, which you are happy to erase, or a
  Proxmox cluster that already runs.

**The tools you'll use**, each with its README for the detail:

- **anfs** and **ppm**, which install everything else for you;
- **pmm**, which makes virtual machines: here, your lab's nodes, if you start with a lab;
- **cim**, which reads the files describing your site and changes your machines to match them,
  one layer at a time;
- **pcm**, which runs containers for you: here, your site's own services.

| Tool | Role here | Reference |
| --- | --- | --- |
| ppm, `stm install` | install the tools on the machine you drive the lab from | [ppm](../../packages/ppm/README.md) |
| pmm | virtual metal: the lab's nodes as VMs, their networks, snapshots | `pmm help`, [the proxmox image](https://github.com/anfs-io/anfs-extensions/blob/main/images/proxmox/README.md) |
| pcm | the site's services on the site host: telemetry, DNS, OpenBao | [pcm](../../packages/pcm/README.md) |
| cim | the site: hosts, cluster, network, services, converged in layers | [cim](https://github.com/anfs-io/anfs-extensions/blob/main/packages/cloud-infrastructure-manager/README.md) |

```mermaid
flowchart TB
  A["install anfs<br/>install.sh"] --> B["stm install cim-lab<br/>pmm, qemu, pmm-network, podman, pcm, cim, fnox"]
  B --> C{"real machines<br/>or a lab?"}
  C -->|a lab| D["pmm: nodes as VMs<br/>pmm.yml, pmm up"]
  C -->|real machines| E["cim device discover / define<br/>prepare, enroll"]
  D --> F["cim device adopt"]
  E --> G["cim: the site's layers"]
  F --> G
  G --> H["hosts<br/>inventory/hosts.yml"]
  H --> I["cluster<br/>cluster.yml"]
  I --> J["network<br/>network.yml"]
  J --> K["services<br/>services.yml (pcm on the site host)"]
```

## 1. The machine you drive it from

The machine cim runs on is the site's **backplane**. For a lab of VMs, it is also the machine
the VMs run on: amd64 Linux with KVM, and nested virtualization on for Proxmox nodes.

```sh
curl -fsSL https://raw.githubusercontent.com/anfs-io/system/refs/heads/main/install.sh | bash
stm install cim-lab
```

The `cim-lab` stack installs pmm and qemu (the machines), `anfs/pmm-network` (libvirt and
dnsmasq for the lab's networks, one sudo), `anfs/pmm-installers` (the TrueNAS installer),
podman (the Proxmox image's build), pcm (the services cim's `pcm-*` kinds run on the lab host),
cim and fnox (the site's secrets). After `anfs/pmm-network` adds you to the `libvirt` and `kvm`
groups, log in again before you run pmm.

Then cim's own toolchain (OpenTofu, Ansible in a venv, the collections):

```sh
cim setup
```

## 2. The site

A site is a directory, a git repo of its own, under `~/.config/anfs/tools/cim/sites/<site>/` (or
`ANFS_CIM_SITES_DIR`):

```sh
cim site new home        # the skeleton, and the site's ssh key
cim site use home
```

| File | Declares | Layer |
| --- | --- | --- |
| `site.yml` | the site's name, environment, the tofu backend, the API endpoint | |
| `inventory/hosts.yml`, `inventory/group_vars/` | the metal, and the IP plan (`ip_blocks` per role) | hosts |
| `cluster.yml` | the Proxmox cluster: name, members, corosync links, replication, HA | cluster |
| `network.yml` | one entry per network piece, each naming its kind (`router`) | network |
| `services.yml` | one entry per service (`pcm-telemetry`, `pcm-dnsmasq`, `pcm-openbao`, `truenas`) | services |
| `ssh/authorized_keys` | the keys the site's hosts allow | |

What cim learns and keeps (records, discovery, logs, credentials it makes) is in
`~/.local/state/anfs/tools/cim/sites/<site>/`, never in the site's repo. Edit `ip_blocks` in
`inventory/group_vars/all.yml` to your LAN's plan before you define the machines (`cim device define`).

## 3a. Real machines

```sh
cim device discover                      # what is on the LAN
cim device list                          # each device, its status and the NEXT command to run
cim device define <MAC> node1            # a name and a role; its address comes from ip_blocks
cim device prepare node1                 # erase its disk and install it (confirmed by typing its name)
cim device enroll node1                  # take it on with the site's key
```

A node installed already (by hand, or a cluster that runs) is adopted instead, untouched:
`cim device adopt <node>`. It needs the site's public key in root's `authorized_keys` first;
`cim device adopt` prints how.

## 3b. A lab of VMs

The nodes are pmm machines, declared in a `pmm.yml` of the lab's own (a pmm project), from
stack's `proxmox` image, on the project's networks:

```yaml
# ~/lab/pve/pmm.yml (two of three nodes shown)
name: pve
machines:
  pve1:
    image: anfs/proxmox
    cpus: 4
    memory: 7G
    nested: true
    networks: {mgmt: {ipv4_address: 10.40.0.11}, ring: {ipv4_address: 10.41.0.11}}
  pve2:
    image: anfs/proxmox
    cpus: 4
    memory: 7G
    nested: true
    networks: {mgmt: {ipv4_address: 10.40.0.12}, ring: {ipv4_address: 10.41.0.12}}
    depends_on: [pve1]
networks:
  mgmt: {kind: nat, subnet: 10.40.0.0/24}
  ring: {kind: isolated, subnet: 10.41.0.0/24}
```

```sh
cd ~/lab/pve
pmm up                                   # builds the image the first time, then the nodes in order
pmm snapshot create --all clean          # a checkpoint of the whole lab, every node at the same instant
pmm reset --all clean                    # back to it
```

- The network's gateway (`10.40.0.1` on `mgmt`) is the host itself: define it in cim as the
  backplane (`cim device define 10.40.0.1 <host> --role backplane --os debian --target-ip
  10.40.0.1`, then `cim device enroll <host>`).
- Put the site's key on each node (`pmm exec pve1 -- sudo sh -c "echo '<key>' >>
  /root/.ssh/authorized_keys"`), then `cim device adopt pve1 pve2 pve3`.
- `disks:` gives a node more disks (for ZFS or Ceph), and they are part of its snapshots. stack's
  `truenas` image is the lab's NAS.

The [proxmox image's README](https://github.com/anfs-io/anfs-extensions/blob/main/images/proxmox/README.md)
has the whole three-node lab.

## 4. The layers

cim converges a site in layers, each applied only when every entry of the layer below is `ok`:

| Layer | Plan, apply, test | Does |
| --- | --- | --- |
| hosts | `cim host plan\|apply\|test` | each host's configuration (Ansible): DNS resolvers, NFS mounts, telemetry agents |
| cluster | `cim cluster plan\|apply\|test` | creates or joins the Proxmox cluster from `cluster.yml`; replication and HA; cim's API token |
| network | `cim network plan\|apply\|test` | the router (stack's `router` image, one VM or a VRRP pair) |
| services | `cim service plan\|apply\|test` | the site's services: pcm's telemetry, dnsmasq and OpenBao on the site host, TrueNAS |

```sh
cim status                # every layer's status, and the one next thing to do
cim plan                  # the whole site
cim apply                 # every layer in order, stopping at the first blocked or failed
```

Every list and `cim status` has a NEXT column: the command to run, in full.

## 5. The site's services

A service entry of kind `pcm-*` runs a pcm container on the site host, which cim brings up:

```yaml
# services.yml
telemetry: {kind: pcm-telemetry, host: node2}
```

A `pcm-dnsmasq` entry is the site's DNS server, and `pcm-openbao` its secrets store; each kind's
README in cim's `kinds/` has its keys.

With a `pcm-telemetry` entry, the hosts layer installs node_exporter and journal upload on every
Debian and Proxmox host, and the cluster layer points Proxmox's metrics at it. Grafana on the site
host shows the site's dashboards. See [Signals, events and work](../architecture/signals-events-work.md).

On a single machine with no site, the same services run by hand: `pcm up telemetry`,
`pcm up postgres`.

## What cim writes back

Every apply logs `site.applied`, `site.failed` or `site.blocked` events into the event log of
the space the site's directory is in, so the dashboard and agents see the site change. Each
host's runs are in `cim host log <host>`.
