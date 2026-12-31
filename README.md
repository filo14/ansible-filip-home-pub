# Home Lab Infrastructure as Code

Ansible-based infrastructure automation for a self-hosted home lab: Proxmox
VM/LXC provisioning, a Docker application platform, LAN and public reverse
proxies, automated backups, remote access, firewall hardening, and a game server
panel.

> **Public showcase copy:** all IP addresses, domains, SSH keys, disk
> identifiers, and passwords in this repository are placeholders. Real secrets
> are supplied through git-ignored Ansible Vault files.

## Architecture

```mermaid
flowchart TB
    Users["Internet users"]
    LANDevices["LAN devices"]

    subgraph VPS["Public VPS — 203.0.113.10"]
        VPSCaddy["Caddy<br/>HTTPS + Let's Encrypt"]
        FRPS["frps<br/>game traffic relay"]
        TailscaleVPS["Tailscale"]
    end

    subgraph LAN["Home LAN — 192.168.1.0/24"]
        subgraph PVE["Proxmox VE — 192.168.1.200"]
            HomeVM["home-vm VM — 192.168.1.246<br/>Docker app stack + Pelican Wings"]
            CaddyLXC["caddy LXC — 192.168.1.201<br/>LAN reverse proxy + local CA"]
            BackupLXC["backup LXC — 192.168.1.220<br/>Restic repository + Syncthing"]
        end
        PC["Workstation PC<br/>second Restic repository"]
        Storage[("5 TB HDD — /data<br/>photos · documents · app data")]
    end

    Users -->|"HTTPS 443"| VPSCaddy
    Users -->|"game UDP ports"| FRPS
    LANDevices -->|"HTTPS *.services.home.arpa"| CaddyLXC

    VPSCaddy --> TailscaleVPS
    TailscaleVPS <-->|"Tailscale / MagicDNS"| HomeVM
    FRPS <--> HomeVM
    CaddyLXC -->|"HTTP"| HomeVM
    HomeVM --> Storage
    HomeVM -->|"Restic over SFTP"| BackupLXC
    HomeVM -->|"Restic over SFTP"| PC
    BackupLXC -.->|"optional Syncthing mirror"| PC
```

Public traffic terminates HTTPS on the VPS and reaches the home VM over a
Tailscale tunnel; no inbound ports are opened on the home router. LAN traffic
uses a separate Caddy instance with a locally trusted CA.

## What this project automates

- **Proxmox provisioning** — creates VMs and LXC containers from a Debian cloud
  image template, configures resources, networking, cloud-init users/SSH keys,
  and optional iGPU passthrough.
- **Docker application platform** — declarative app catalog rendered into
  per-app Compose files, environment files, and service configuration.
- **Reverse proxies** — LAN Caddy with local certificates, plus a public VPS
  Caddy instance with automatic Let's Encrypt certificates.
- **Remote access** — Tailscale/MagicDNS for the VPS-to-home tunnel and SSH;
  `frp` for forwarding game traffic through the VPS.
- **Backups and recovery** — cold Restic backups of app data and database
  dumps to a backup LXC, plus an independent copy to a workstation HDD; optional
  Syncthing mirroring.
- **Host hardening** — UFW default-deny firewall, fail2ban, and SSH restricted
  to the tailnet.
- **Updates** — separate playbook for Proxmox, LXC, VM, VPS, and Docker
  maintenance.

## Hosts

| Host | Address | Purpose |
|---|---|---|
| `pve` | `192.168.1.200` | Proxmox VE; VM/container provisioning |
| `home-vm` | `192.168.1.246` | Docker apps, Pelican Wings, data disk |
| `backup` | `192.168.1.220` | Restic repository and backup Syncthing |
| `caddy` | `192.168.1.201` | LAN HTTPS reverse proxy |
| `vps` | Tailscale hostname | Public HTTPS, Tailscale, and game relay |

## Docker applications

The app catalog supports: Immich, Paperless-ngx, AdventureLog, File Browser,
Syncthing, Vaultwarden, AdGuard Home, Homepage, Dockhand, Recutask, and
Pelican Panel.

Each app can define its port, storage/config mounts, database settings, env
template, setup tasks, and Homepage metadata. The host selects which apps to
run, keeping the catalog reusable across hosts.

## Repository layout

```text
.
├── ansible.cfg                  # Inventory, roles/collections paths, vault config
├── pb_main.yml                  # Main deployment playbook
├── pb_updates.yml               # OS/Docker maintenance playbook
├── bin/create-ansible-env.sh    # Recreate venv and install requirements
├── inventory/hosts.yml          # Hosts and groups
├── group_vars/
│   ├── all/all.yml              # Site-wide LAN/public settings
│   ├── docker_hosts.yml         # Docker app catalog
│   └── vault.yml.example        # Template for global secrets
├── host_vars/
│   ├── pve.yml                  # Proxmox VM/LXC definitions
│   ├── home-vm/main.yml         # Enabled apps, storage, backups
│   └── home-vm/vault.yml.example
├── pub_keys/                    # Placeholder SSH public keys
└── roles/
    ├── pve/                     # Proxmox VM/LXC provisioning
    ├── common/                  # Base OS, packages, SSH, sudo
    ├── storage/                 # Attach and mount the data disk
    ├── docker/                  # App catalog rendering and Compose services
    ├── caddy/                   # LAN reverse proxy
    ├── vps_caddy/               # Public reverse proxy
    ├── tailscale/               # Tailnet membership
    ├── frps/ + frpc/            # Game traffic relay
    ├── pelican/                 # Pelican Panel + Wings
    ├── ufw/ + fail2ban/         # Host firewall and intrusion prevention
    └── backup_*/                # Restic server/client and Syncthing mirror
```

## Setup

Requirements: Python 3 with `venv`, SSH access to the managed hosts, and sudo.
The Proxmox connection uses root; the VPS is reached over Tailscale.

```bash
./bin/create-ansible-env.sh
source venv/bin/activate
export ANSIBLE_DIFF_ALWAYS=false
```

Create the local Ansible Vault password file and the real vault files from the
templates:

```bash
chmod 600 .vault_pass.txt  # create this file first with your vault password
cp group_vars/all/vault.yml.example group_vars/all/vault.yml
cp host_vars/home-vm/vault.yml.example host_vars/home-vm/vault.yml
# edit the placeholders, then encrypt:
ansible-vault encrypt group_vars/all/vault.yml host_vars/home-vm/vault.yml
```

Replace the placeholder values in `inventory/hosts.yml`, `group_vars/all/all.yml`,
`host_vars/pve.yml`, `host_vars/home-vm/main.yml`, and `pub_keys/` before
deploying. Real `vault.yml` files are git-ignored.

`diff` output is disabled in `ansible.cfg` while using secrets because rendered
templates can contain passwords.

## Run

Check syntax and connectivity:

```bash
ansible-playbook pb_main.yml --syntax-check
ansible all -m ping
```

Deploy everything:

```bash
ansible-playbook pb_main.yml
```

Run selected parts with tags:

```bash
ansible-playbook pb_main.yml --tags docker --limit home-vm
ansible-playbook pb_main.yml --tags backup
ansible-playbook pb_main.yml --tags caddy
ansible-playbook pb_main.yml --tags firewall,fail2ban
```

Available tags: `pve`, `common`, `hostname`, `storage`, `docker`, `pelican`,
`frp`, `tailscale`, `vps_caddy`, `caddy`, `firewall`, and `fail2ban`.

Update packages with:

```bash
ansible-playbook pb_updates.yml --tags update_vms
```

**Note:** an unfiltered `pb_updates.yml` run also executes
`docker system prune -af --volumes` on the VM.

## Storage and backups

| Storage | Use |
|---|---|
| NVMe (`local-lvm`) | Proxmox and guest system disks |
| 128 GB SSD | Backup LXC storage; 100 GB volume at `/mnt/backup` |
| 5 TB HDD | Passed through to `home-vm`, mounted at `/data` |
| PC 4 TB HDD | Independent Restic repository |

`/data` holds photos, documents, and other bulk application data. App configuration lives
under `/opt/docker`. Restic backs up `/opt/docker` (including database dumps) to
both the backup LXC and the PC HDD, with weekly/monthly retention, cold container
stops for consistency, and retry logic when the PC/disk is offline.

## Security practices

- Secrets are referenced from Ansible Vault, never hardcoded in templates.
- Real vault files and the vault password file are git-ignored.
- Public exposure is limited to an explicit app allow-list on the VPS Caddy.
- SSH on the VPS is restricted to Tailscale; public SSH is disabled by default.
- UFW denies inbound traffic except required public ports and tailnet access.
- App containers run with restricted filesystems, capabilities, memory/CPU,
  and log limits where applicable.
