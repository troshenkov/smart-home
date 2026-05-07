# smart-home

Declarative configuration for the smart-home stack running on `lab` (Rocky Linux 9.7).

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
sudo ./scripts/init-host.sh
```
This creates `/opt/{mqtt5,zb2mqtt,ha,node-red,portainer}` and chowns them to your user.

On your workstation:
```bash
cp .env.example .env
$EDITOR .env                  # fill in MQTT_PASSWORD, DIALOUT_GID, ZIGBEE_DONGLE
./scripts/deploy.sh           # rsync + docker compose up -d
./scripts/health.sh           # smoke test
```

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
    ├── deploy.sh              # rsync-or-tar + compose up
    ├── update.sh              # backup + pull + recreate
    ├── backup.sh              # tarball /opt to ~/backups/ on lab
    ├── pull-backups.sh        # scp lab's backups -> workstation (off-host copy)
    └── health.sh              # smoke-test endpoints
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

Retain at least one backup before any update or breaking change.
