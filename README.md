# smart-home

A small, declarative, **self-hosted** smart-home stack: Home Assistant +
Zigbee2MQTT + Mosquitto + Node-RED + Portainer, deployed via a single
`docker compose` file to a Linux host on your LAN. No cloud, no vendor
lock-in, runs comfortably on a low-power machine (the reference host is
an Intel Celeron N3050 with 4 GiB RAM).

The repo replaces a tangle of one-off `docker run` shell scripts with one
versioned source of truth. Image versions are pinned by digest so updates
are deliberate; secrets are encrypted with [`age`](https://github.com/FiloSottile/age)
so the whole repo can live in a public git host without leaking credentials.

## What this is NOT

- **Not for cloud-only Tuya / Smart Life / Alexa-only devices.** This is a
  Zigbee + MQTT setup. Tuya WiFi devices need a separate integration
  (LocalTuya via HACS, or the cloud Tuya integration).
- **Not opinionated about exposing to the internet.** Default is LAN-only.
  Pair with [Tailscale](https://tailscale.com) for secure remote access
  (recommended) or put it behind your own reverse proxy + TLS if you know
  what you're doing.
- **Not a turnkey product.** You'll edit `.env`, run a few one-time setup
  scripts, and pair Zigbee devices yourself. Familiarity with Linux,
  Docker, and SSH is assumed.

## Stack

| Service | Port | Purpose |
|---|---|---|
| `mqtt5` (eclipse-mosquitto) | 1883, 9001 | MQTT broker |
| `zb2mqtt` (zigbee2mqtt) | 8080 | Zigbee ↔ MQTT bridge, owns the Sonoff dongle |
| `homeassistant` | 8123 | Automation hub, talks to z2m via MQTT |
| `nodered` | 1880 | Flow-based automation |
| `portainer` | 8000, 9443 | Docker management UI |

All five run as Docker containers on `lab`, defined declaratively in `compose.yaml`.

## Quickstart

On the lab host (one-time):
```bash
sudo ./scripts/init-host.sh                # /opt/<svc>/ dirs + ownership
sudo ./scripts/install-backup-timer.sh     # weekly systemd backup + retention
```

On your workstation (one-time):
```bash
# Either: create from example
cp .env.example .env
$EDITOR .env                  # fill in MQTT_PASSWORD, DIALOUT_GID, ZIGBEE_DONGLE, Z2M_FRONTEND_TOKEN

# Or: decrypt the encrypted .env.age (requires the age private key at
# ~/.config/sops/age/keys.txt — restore yours from a password manager / paper backup)
age -d -i ~/.config/sops/age/keys.txt .env.age > .env

# Then deploy:
./scripts/deploy.sh           # rsync-or-tar + docker compose up -d
./scripts/health.sh           # smoke test
```

If `.env` doesn't exist when `deploy.sh` runs and `.env.age` does + age is
installed + key is at `~/.config/sops/age/keys.txt`, deploy.sh
auto-decrypts. So a fresh checkout on a workstation that has the age key
is one command away from a working deploy.

## Layout

```
smart-home/
├── compose.yaml               # all services
├── .env.example               # env template (committed)
├── .env                       # actual secrets (gitignored)
├── config/
│   ├── mosquitto/mosquitto.conf       # synced to /opt/mqtt5/config/ on deploy
│   └── zigbee2mqtt/configuration.yaml # reference; install once via init-host
└── scripts/
    ├── init-host.sh           # one-time bootstrap, sudo on lab
    ├── install-backup-timer.sh # one-time, sudo on lab — installs systemd backup timer
    ├── deploy.sh              # rsync-or-tar + compose up (auto-decrypts .env.age if no .env)
    ├── update.sh              # backup + pull + recreate
    ├── backup.sh              # ad-hoc backup, run from workstation, scp-style
    ├── backup-local.sh        # backup that runs on lab (used by systemd timer)
    ├── pull-backups.sh        # scp lab's backups -> workstation (off-host copy)
    ├── health.sh              # smoke-test endpoints
    └── systemd/
        ├── smarthome-backup.service
        └── smarthome-backup.timer
```

## Operations

```bash
# Pull latest images and recreate
./scripts/update.sh

# Snapshot all data dirs (before risky changes)
./scripts/backup.sh

# Health check
./scripts/health.sh

# Direct compose access on lab
ssh dmitry@lab "cd /home/dmitry/smart-home && docker compose <subcommand>"
```

## Inter-service connectivity

Services share the `smarthome` Docker network. Each container can reach the others
by service name — e.g., zigbee2mqtt connects to `mqtt://mqtt5:1883`, not `localhost`
or `172.17.0.1`. This is more robust than the previous setup.

## Why z2m and not HA's ZHA integration

zigbee2mqtt owns the Sonoff Zigbee 3.0 USB Dongle Plus-E and exposes Zigbee devices
to Home Assistant over MQTT. Home Assistant does **not** have the dongle attached as
a device in this stack — that would race with z2m for serial-port access.

If you want to migrate to HA's native ZHA integration instead, you'd need to:
1. Remove the `zb2mqtt` service from compose
2. Add a `devices:` entry for the dongle to the `homeassistant` service
3. Set up ZHA in HA's UI (Settings → Devices & Services → Add Integration → ZHA)
4. Re-pair every Zigbee device (network identity isn't transferable)

## Known issues / hardware notes

- The Sonoff Plus-E NCP firmware shipped on older units may handshake-fail with
  current zigbee-herdsman versions (symptoms: `ASH_NCP_FATAL_ERROR`,
  `RESET_SOFTWARE`). Fix is to flash newer NCP firmware. Three methods (z2m UI,
  `universal-silabs-flasher` CLI, manual BSL button) are documented in
  [`docs/dongle-firmware-flashing.md`](docs/dongle-firmware-flashing.md).

## Backups

Backups are full tarballs of `/opt/{ha,mqtt5,zb2mqtt,node-red,portainer}` taken
via a throwaway alpine container (so it can read directories owned by
container-internal UIDs without sudo).

A weekly systemd timer (`scripts/install-backup-timer.sh`) takes them
automatically on lab and keeps the last 14. Mirror them off-host with
`scripts/pull-backups.sh` from your workstation.

Always run an explicit `./scripts/backup.sh` before any breaking change.

## License

[MIT](LICENSE) — use, modify, redistribute as you like.

## Security

See [`SECURITY.md`](SECURITY.md) for the threat model and how to report
issues. tl;dr: this is a trusted-LAN homelab project; don't expose the
ports to the public internet without a TLS reverse proxy + auth.
