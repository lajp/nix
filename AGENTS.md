# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

NixOS configuration flake for 8 machines (6 x86_64-linux, 2 aarch64-linux) with home-manager integration. Uses a custom module system with `lajp.*` options for both system and user configuration. Based on nixpkgs 26.11 and home-manager 26.11.

For a visual infrastructure overview with network diagrams, see [docs/INFRASTRUCTURE.md](./docs/INFRASTRUCTURE.md).

## Common Commands

```bash
# Build a specific host configuration
nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel

# Deploy a remote host (built locally or remotely, then activated). deploy-rs
# has been removed; deploy with nixos-rebuild (or the nh helper in the dev shell).
nixos-rebuild switch --flake .#<hostname> --target-host <user>@<host> --use-remote-sudo

# Rekey secrets after adding new hosts or changing keys
agenix-rekey

# Enter dev shell with required tools (agenix-rekey, age-plugin-yubikey, nh)
nix develop
```

Available hosts: `nas`, `vaasanas`, `t480`, `framework`, `proxy-pi`, `ankka`, `minecraft`, `kube`

## Hosts

| Host | Arch | Type | Key Role |
|------|------|------|----------|
| `nas` | x86_64 | server | Media/storage: Jellyfin, nixarr, Nextcloud, Syncthing, Samba, Attic cache, ZFS, NVIDIA GPU, UPS |
| `kube` | x86_64 | server | Vaasa server: K3s + KubeVirt VMs (declared in `kube-gitops`), Forgejo, Samba, ZFS |
| `vaasanas` | x86_64 | server | Off, replaced by `kube`. Config kept: NFS server, Samba, ZFS |
| `t480` | x86_64 | desktop | ThinkPad T480: Niri compositor, RTL-SDR (not in active use) |
| `framework` | x86_64 | desktop | Framework 13 AMD: Niri, multiple VPNs, Docker, virt-manager, fingerprint |
| `proxy-pi` | aarch64 | server | Raspberry Pi 4: AdGuard Home DNS, nginx reverse proxy for internal services |
| `ankka` | aarch64 | server | Hetzner VPS: Central Prometheus/Grafana, Headscale, mail server, Matrix, HedgeDoc, Gatus, CoreDNS, website |
| `minecraft` | x86_64 | server | VM on `kube`: Valheim dedicated server, DynDNS (mc.portfo.rs). Minecraft module is disabled but its config, data and account are kept |

Servers (`core.server = true`) have home-manager disabled. Desktops get full home-manager + GUI.

## Architecture

### Host Configuration Pattern

Hosts are created via `mkHost` function in `lib/system.nix`:

```nix
mkHost {
  system = "x86_64-linux";  # or "aarch64-linux"
  systemConfig = { ... };   # lajp.* system options
  userConfig = { ... };     # lajp.* home-manager options
  extraModules = [ ... ];   # additional NixOS modules (e.g. nixos-hardware)
}
```

- `systemConfig` sets `lajp.*` options in system scope
- `userConfig` sets `lajp.*` options in home-manager scope
- Setting `core.server = true` disables home-manager for that host
- `pkgs-unstable` and `pkgs-nur` are passed as special args to all modules

### Module Structure

```
modules/system/                  NixOS modules (lajp.* options)
  core.nix                       hostname, server flag
  ports.nix                      port allocation system
  rickroll.nix                   rickroll easter egg
  dreamlauncher.nix              dream launcher
  common/                        base config (nix settings, user account, shell)
  services/                      46 service modules (see below)
    dashboards/                  15 Grafana dashboard JSONs
  hardware/                      zfs, sound, bluetooth, rtl-sdr, backlight, memory
  gui/                           fonts, keyboard, theme (stylix), virt-manager
  virtualisation/                podman

modules/user/                    Home-manager modules (lajp.* options)
  default.nix                    base home-manager config, XDG, cursor, nix registry
  accounts.nix                   email accounts (lajp.fi, iki.fi, aalto, hy, otanix, helsec)
  programs/                      neovim, fish, git, gpg, jujutsu, ssh, pass, zsh, testaustime, mail
    gui/                         firefox, mpv, niri, + desktop apps (discord, signal, telegram, etc.)
    neomutt/                     neomutt email client config
  services/                      waybar, swayidle, dwm-status, gpg-agent, dunst, picom
```

### Service Modules (`modules/system/services/`)

ssh, jellyfin, jackett, prowlarr, transmission, cross-seed, tvheadend, threadfin, testaustime-backup, syncthing, samba, xserver, gpg, vaultwarden, restic, backup-notify, niri, website, sonarr, uptime-kuma, mailserver, dyndns, smartd, formicer-website, nixarr, gatus, headscale, hedgedoc, tailscale, nginx, zfs-backup, zrepl, vpn, adguardhome, coredns, nextcloud, memegenerator, cheese, crabfit, yensid, prometheus, typst-collab, resource-limits, email-telegram-bridge, attic, auto-upgrade, matrix, minecraft, valheim

### Grafana Dashboards (`modules/system/services/dashboards/`)

email, gpu, headscale, hedgedoc, kube-cluster, kube-vms, nginx-analytics, nginx, nixos-nodes, screego, smart, synapse, ups, zfs, zrepl

## Port Management

Custom port allocation system in `modules/system/ports.nix`. Services request ports via `lajp.portRequests` -- either as an explicit number or `true` for auto-allocation (starting from 3000). Allocated ports are available via `lajp.ports.<service>`. Detects collisions with source location reporting.

## Secrets Management

Uses agenix with **agenix-rekey** (not plain agenix). There is no `secrets.nix` file -- each module declares its own `age.secrets.*.rekeyFile` pointing to files in `secrets/*.age`.

- Master identity: `yubikey-master.pub` -- one shared age recipient (`age1yubikey1qgg672...`) held by every YubiKey
- Encrypted secrets: `secrets/*.age` (40 files), each with exactly one `piv-p256` stanza
- Per-host rekeyed secrets: `secrets/rekeyed/<hostname>/`
- Rekey command: `agenix-rekey` (available in dev shell)

### Shared-recipient model

One P-256 key is generated on an airgapped machine and imported into a PIV retired slot on every YubiKey, mirroring the PGP setup where an offline certify key provisions subkeys for several tokens. Every key therefore presents the **same** age recipient; only the `AGE-PLUGIN-YUBIKEY-...` identity stubs differ, since those encode serial + slot + pubkey tag.

`yubikey-master.pub` is the concatenation of one identity stub per YubiKey. `masterIdentities` is declared in three places and all must agree:

- `lib/system.nix` -- system scope, applies to every host
- `modules/user/programs/default.nix` -- home-manager scope
- `modules/user/programs/testaustime.nix` -- home-manager scope

agenix-rekey unions `masterIdentities` across **all** nodes, including home-manager configs nested inside NixOS hosts. A stale entry in any one file re-adds that recipient to every secret in the repo, not just the ones in its own scope.

Each entry uses the explicit `{ identity; pubkey; }` form. Secrets are encrypted to the `pubkey` string, so `nix build` and CI evaluate with no YubiKey present; the identity file is only passed as `-i` when decrypting.

Adding a YubiKey: provision it per [docs/YUBIKEY-PROVISIONING.md](./docs/YUBIKEY-PROVISIONING.md), then append its identity to `yubikey-master.pub`. No re-encryption, no `agenix rekey`, no redeploy -- rekeyed output names hash `hostPubkey + rekeyFile`, never the master identities.

Rotating the shared key means re-encrypting everything, and is not revocation: ciphertexts already in git history stay readable by the old key.

### Gotcha: secrets behind disabled modules

`agenix update-masterkeys` only walks secrets reachable through some node's `age.secrets.*.rekeyFile`. A secret whose service module is disabled is invisible to it and silently keeps its old recipients. During the August 2026 migration this affected `cross-seed`, `gg-ctf`, `ghcr-token`, `memegenerator`, `pia`, `pia2` and `rclone-config`. To include them, temporarily declare them as `age.secrets.*` on one host, run the migration, then remove the declaration.

## Networking & DNS

- **Headscale** on ankka manages the Tailscale mesh VPN (base domain: `tailnet.lajp.fi`)
- Known tailnet IPs: nas=`100.64.0.2`, proxy-pi=`100.64.0.3`, ankka=`100.64.0.4`, kube=`100.64.0.11`
- **CoreDNS** on ankka (`100.64.0.4:53`) -- Headscale configures this as the tailnet nameserver. Forwards sequentially: first to AdGuard Home, falls back to 1.1.1.1
- **AdGuard Home** on proxy-pi (`100.64.0.3:53`) -- ad-blocking/filtering DNS, upstream to 1.1.1.1 and 8.8.8.8
- **kube** is on the Vaasa LAN through the bridge `br0` (port `eno1`), which VMs can join (`networkName: lan` in `kube-gitops`). dhcpcd ignores bridges unless they are named, so `interfaces.br0.useDHCP` must stay on, or the server has no address
- **Cloudflare DynDNS** on nas (jellyfin, jellyseerr, pilvi, cache) and vaasanas (mc.portfo.rs)
- **nginx** reverse proxy on ankka (public `*.lajp.fi`), nas (DynDNS domains), and proxy-pi (internal `*.intra.lajp.fi`) with ACME/Let's Encrypt

## Monitoring

- **Central Prometheus** on ankka (port 9090, 8GB retention cap, remote write receiver enabled)
- **Agent-mode Prometheus** on nas, vaasanas, proxy-pi -- pushes metrics via `remote_write` to `100.64.0.4:9090` (framework and t480 do not run prometheus)
- **Grafana** on ankka with auto-provisioned dashboards from `services/dashboards/`
- **Gatus** on ankka (`status.lajp.fi`) -- monitors 30+ endpoints with email alerting (via email-telegram bridge to Telegram)
- Exporters: node, nginx, nginx-log, smartctl, zfs, nvidia-gpu, apcupsd, postfix, synapse, hedgedoc, headscale, exportarr (sonarr/radarr/prowlarr), zrepl
- Cluster state of `kube` (pods, requests, disks, Flux): the host scrapes kube-state-metrics, which `monitoring/` in `kube-gitops` deploys with a fixed address. Only the metrics listed in `hosts/kube` are kept, so a new panel may need its metric added there. Actual CPU and memory use per pod is not collected.
- VMs on `kube`: the host scrapes KubeVirt (`hosts/kube`) through two fixed-address `Service`s declared in `kube-gitops`. Works without anything installed in the VM, except filesystem usage, which needs `qemu-guest-agent`.
- rspamd metrics are scraped from rspamd's built-in `/metrics` endpoint (the `prometheus.exporters.rspamd` exporter was removed in 26.05). The dovecot exporter relied on dovecot's `old_stats` plugin, which dovecot 2.4 (26.05) removed, so it is currently dropped.

## Deployment

Hosts update themselves (pull-based, modelled on nix-community/infra's
`update.bash`). Manual deploys with `nixos-rebuild switch --flake .#<hostname>
--target-host <user>@<host> --use-remote-sudo` (or `nh`) still work. deploy-rs
has been removed. `t480` and `vaasanas` are manual-only.

1. **CI publishes**: after every host in `ci.yml` builds and is pushed to Attic,
   the `deploy` job commits `hosts.json` (`{ rev, hosts.<name> = toplevel store
   path, revs = git rev-list rev }`) to the orphan **`deploy`** branch. This
   happens for every push to `main` and for the weekly update.
2. **Hosts pull** (`modules/system/services/auto-upgrade.nix`, enabled per host
   in `flake.nix`): `auto-upgrade.timer` fetches `hosts.json` nightly,
   substitutes the path with `nix-store -r` (never builds locally) and activates
   it with `nixos-rebuild --store-path --no-reexec`.

Servers switch live at night (`nas` at 03:00, `minecraft` at 03:30, `ankka` at
05:00, the rest at 04:00). An update that changes the kernel or its modules
(incl. nvidia/zfs) is handled per host by `onKernelChange`: `kube`, `proxy-pi`
and `ankka` stage it with `nixos-rebuild boot` and reboot 5 minutes later. `nas`
only stages it, and it applies at the next manual reboot (ZFS unlock is manual;
a live switch breaks CUDA). Until then later updates on nas are staged too. A
reboot of `kube` restarts every VM (about 4 minutes). `minecraft` is one of
them, so it only stages new kernels and starts them when `kube` reboots.
`framework` always stages (`boot`), only on AC power, and catches up after
sleep.

- **Rollback**: if the live switch fails (`switch-to-configuration` exits
  non-zero when any unit fails to start), the host switches back to the previous
  system and reports a failure. A broken build is retried (and rolled back) each
  night until a fix is published.
- **Unpushed deploys are never undone**: a host only moves forward if the
  `system.configurationRevision` of both its running and its staged system is in
  `revs`. After a manual deploy from an unpushed/dirty tree or a feature branch,
  that host skips auto-upgrades until you push (the gatus heartbeat alerts after
  ~2-4 days).
- **Rolling back by hand**: `nixos-rebuild switch --rollback`, then
  `touch /var/lib/auto-upgrade/pause` (otherwise the next night moves it forward
  again). Remove the file to resume. Test with `systemctl start auto-upgrade`.
- **Alerts** (gatus external endpoints, email -> Telegram): `auto-upgrade/<host>`
  (failure; servers also alert when silent for 48h) and `ci/flake-update` (weekly
  update failed or silent for 8 days). Hosts and CI authenticate with
  `GATUS_AUTO_UPGRADE_TOKEN` from `secrets/auto-upgrade-env.age` (also a GitHub
  Actions secret).

### CI/CD (GitHub Actions)

- **`ci.yml`**: On every push, builds every auto-upgraded host (`ankka`, `proxy-pi` on `ubuntu-24.04-arm`; `nas`, `kube`, `framework`, `minecraft` on `ubuntu-24.04`) and pushes them to the Attic binary cache (`cache.lajp.fi/ci`). On `main`, the `deploy` job then publishes them (see above). `t480` and `vaasanas` are not built.
- **`update.yml`**: Saturdays 01:17 UTC, `nix flake update` (all inputs) is pushed to the `flake-update` branch and built by calling `ci.yml`. If every host builds, its `deploy` job fast-forwards `main` to the lock commit (no PR) and publishes it. If `main` moved in the meantime the fast-forward fails and the next week retries. The bot pushes to `main`, so run `jj git fetch` and rebase before pushing.

## Backups

- **Restic**: framework + t480 home dirs -> SFTP to nas (`/media/luukas/Backups/<hostname>`), daily with random 5h delay, retention: 24h/30d/4w/6m/3y
- **kube -> nas**: zrepl. `kube` snapshots its VM disks (`vaasapool/k8s`) and `vaasapool/backup` hourly, `nas` pulls them into `naspool/kube` and prunes both sides (`hosts/kube/backup.nix`, `hosts/nas/backup.nix`). `vaasapool/backup` is mounted at `/var/backup` and gets nightly copies of Forgejo and the K3s database. The Samba files on `vaasapool` are not backed up. Restoring: [docs/KUBE-BACKUP.md](./docs/KUBE-BACKUP.md)
- **ZFS**: `naspool/critical` and `naspool/kube` on nas -> Google Drive via rclone (daily incremental + quarterly full)
- **Syncthing**: continuous sync on nas

## Key Flake Inputs

- `nixpkgs` (26.11), `nixpkgs-unstable` -- available as `pkgs` and `pkgs-unstable`
- `home-manager` (26.11), `stylix` (release-26.11) -- user env and theming
- `nixos-hardware` -- hardware-specific optimizations
- `nixvim` -- declarative neovim (nixos-26.11 branch, follows `nixpkgs`)
- `agenix` + `agenix-rekey` -- secret management
- `simple-nixos-mailserver` (26.11) -- mail server on ankka
- `nixarr` (custom fork: lajp/nixarr, cross-seed-fix branch) -- media stack
- `pia-nix` -- PIA WireGuard integration (`pia-wg`, used by the disabled `transmission.nix` module; the OpenVPN-based `pia`/Fuwn input was removed)
- `nur`, `nix-index-database` -- community packages and command lookup
- `yensid` -- build system proxy with load balancing across builders
- Custom projects: `lajp-fi` (website), `esn-ical` (calendar), `memegenerator`, `blmgr` (backlight)
- Editor plugins (non-flake): `testaustime-nvim`, `vimchant`, `tree-sitter-stlcpp`, `jj-nvim`, `golf`
- `dwm` (non-flake) -- dynamic window manager

## Notes

- When creating a service, always check if it can be added to prometheus and grafana
- Similarly, always check if it should be monitored by gatus
- Kernel upgrade on nas requires reboot, otherwise CUDA in jellyfin fails. nas can't reboot unattended (manual ZFS unlock), so auto-upgrade only stages kernel changes there (`onKernelChange = "boot"`)
- Secret management is done with agenix **rekey**, no `secrets.nix` like in plain agenix
- nixarr uses a custom fork (`cross-seed-fix` branch) for cross-seed support
- `t480` and `vaasanas` are not built in CI
- `monitoring-agent.nix` exists in services/ but is not imported — it's dead code. The active monitoring logic is in `prometheus.nix` (handles both central and agent modes via the `central` flag)
