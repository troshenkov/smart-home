# smart-home

[![lint](https://github.com/troshenkov/smart-home/actions/workflows/lint.yml/badge.svg)](https://github.com/troshenkov/smart-home/actions/workflows/lint.yml)

A small, declarative, **self-hosted** smart-home stack: Home Assistant +
Zigbee2MQTT + Mosquitto + Node-RED + Portainer, deployed via a single
`docker compose` file to a Linux host on your LAN. No cloud, no vendor
lock-in, runs comfortably on a low-power machine (the reference host is
an Intel Celeron N3050 with 4 GiB RAM).

The repo replaces a tangle of one-off `docker run` shell scripts with one
versioned source of truth. Image versions are pinned by digest so updates
are deliberate; secrets live in a gitignored `.env` so the rest of the
repo can live in a public git host without leaking credentials.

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
| `portainer` | 9443 on 127.0.0.1 only | Docker management UI. Open with `ssh -N -L 9443:127.0.0.1:9443 lab`, then https://localhost:9443 |

All five run as Docker containers on `lab`, defined declaratively in `compose.yaml`.

> **Naming convention used in this README:** `you@lab` is a placeholder.
> The scripts default to `$USER@lab`, so add a `Host lab` block to your
> `~/.ssh/config` (or `LAB=user@host ./scripts/deploy.sh` to override
> per-invocation). The deploy user's home is assumed to hold
> `~/smart-home` (the synced repo) and `~/backups` (where backup
> tarballs land).

## Quickstart

On the lab host (one-time — clone the repo there first, then run the
bootstrap scripts; both print the values you'll need to fill into `.env`):
```bash
ssh you@lab
git clone https://github.com/<you>/smart-home.git ~/smart-home
cd ~/smart-home
sudo ./scripts/init-host.sh                # /opt/<svc>/ dirs + ownership; prints DIALOUT_GID, dongle path
sudo ./scripts/install-backup-timer.sh     # weekly systemd backup + retention
```

On your workstation (one-time):
```bash
cp .env.example .env
$EDITOR .env                  # fill in MQTT_PASSWORD, DIALOUT_GID, ZIGBEE_DONGLE, Z2M_FRONTEND_TOKEN

# Then deploy:
./scripts/deploy.sh           # rsync-or-tar + push configs + docker compose up -d
./scripts/health.sh           # smoke test
```

`.env` is gitignored — back it up via your password manager or whatever
you use for personal secrets. Losing it isn't a disaster (regenerate the
Z2M token, reset the MQTT password), but it's annoying.

## Layout

```
smart-home/
├── compose.yaml               # all services
├── .env.example               # env template (committed)
├── .env                       # actual secrets (gitignored)
├── config/
│   ├── mosquitto/mosquitto.conf       # synced to /opt/mqtt5/config/ on every deploy
│   └── zigbee2mqtt/configuration.yaml # reference template — z2m generates its own at /opt/zb2mqtt/data/
└── scripts/
    ├── init-host.sh           # one-time bootstrap, sudo on lab
    ├── install-backup-timer.sh # one-time, sudo on lab — installs systemd backup timer
    ├── install-disk-alert.sh  # optional, sudo on lab — email alert for an existing disk-watch timer (Better Stack)
    ├── deploy.sh              # rsync-or-tar + compose up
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

### Day-to-day

```bash
# Pull latest images and recreate (takes a backup first)
./scripts/update.sh

# Ad-hoc snapshot of all data dirs (run before any risky change)
./scripts/backup.sh

# Smoke-test every endpoint from the workstation
./scripts/health.sh

# Mirror lab's backups to ~/backup-lab on this workstation
./scripts/pull-backups.sh

# Direct compose access on lab (logs, ps, exec, restart <svc>, etc.)
ssh you@lab "cd /home/you/smart-home && docker compose <subcommand>"
```

### Open Portainer

Portainer is published on the box's loopback only (`127.0.0.1:9443`), because it
mounts `docker.sock` and anyone who reaches its login page is one password away
from root on the host. It is not reachable from the LAN or the internet. Reach it
through an SSH tunnel.

From the workstation or a laptop on the home network:

```bash
ssh -N -L 9443:127.0.0.1:9443 lab
# then open https://localhost:9443 (self-signed certificate warning is expected)
# Ctrl+C closes the tunnel
```

To get the tunnel with every `ssh lab`, add to the `lab` entry in `~/.ssh/config`:

```
Host lab
    LocalForward 9443 127.0.0.1:9443
```

From a phone on the home network: an SSH app with port forwarding (Termius on
iOS and Android, JuiceSSH on Android). Local port `9443`, destination
`127.0.0.1:9443` on the `lab` host, then https://localhost:9443 in the browser.

From the internet: not set up, on purpose. If it is ever needed, use Tailscale
or a Cloudflare Tunnel hostname behind Cloudflare Access (email one-time code).
Never a port forward on the router.

Check that it is closed from outside: from a phone on mobile data (Wi-Fi off),
`https://<public IPv4>:9443` and `https://[<box IPv6>]:9443` must time out
(both did on 2026-12-09, before this change too). From the box,
`curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:9443` returns 200.

### Logs

All container stdout/stderr is tagged into journald with the container
name. Filter one service:

```bash
ssh you@lab "journalctl CONTAINER_NAME=mqtt5 -f"           # follow
ssh you@lab "journalctl CONTAINER_NAME=homeassistant -n 200 --no-pager"
```

z2m and mosquitto also write per-service log files under `/opt/zb2mqtt/data/log/`
and `/opt/mqtt5/log/` — handy when journald has rotated and you need
deeper history.

### Pair a new Zigbee device

`permit_join` is locked off by default, so paired devices can't be
spoofed and rogue devices can't sneak onto the mesh. Open it briefly,
pair the device, and let it auto-close:

```bash
# Open join for 120 seconds (replace creds with your .env values)
mosquitto_pub -h lab -u "$MQTT_USERNAME" -P "$MQTT_PASSWORD" \
  -t zigbee2mqtt/bridge/request/permit_join \
  -m '{"value": true, "time": 120}'
```

Then put the device into its pairing mode (each device's combo differs;
see Zigbee2MQTT's [supported devices](https://www.zigbee2mqtt.io/supported-devices/)).
Watch the join in the z2m frontend at <http://lab:8080> or via:

```bash
mosquitto_sub -h lab -u "$MQTT_USERNAME" -P "$MQTT_PASSWORD" \
  -t 'zigbee2mqtt/bridge/event'
```

`permit_join` reverts to `false` automatically once the timer expires.
Home Assistant auto-discovery is enabled, so the device shows up under
Settings → Devices & Services → MQTT within a few seconds of pairing.

### Bump a pinned image version

Image digests in `compose.yaml` are intentionally sticky — bumping is a
deliberate, reviewable git change.

```bash
# 1. Pull the desired tag on lab
ssh you@lab "docker pull eclipse-mosquitto:latest"

# 2. Capture the resulting digest
ssh you@lab "docker inspect --format '{{index .RepoDigests 0}}' eclipse-mosquitto:latest"

# 3. Edit compose.yaml: paste the new @sha256:... value AND update the
#    "# image :tag = vX.Y.Z as of YYYY-MM-DD" comment above it.
# 4. Commit, then:
./scripts/update.sh   # backs up, pulls, recreates
./scripts/health.sh   # verify
```

### Edit secrets (.env)

`.env` is gitignored. Edit it locally and redeploy:

```bash
$EDITOR .env
./scripts/deploy.sh
```

### Rotate the Z2M frontend token

```bash
# Generate a new token, paste into .env's Z2M_FRONTEND_TOKEN, then:
openssl rand -hex 24
$EDITOR .env
./scripts/deploy.sh
# Open http://lab:8080?token=<new> in each browser to re-authenticate.
```

### Restore from a backup

```bash
# 1. Stop the stack
ssh you@lab "cd ~/smart-home && docker compose down"

# 2. Move only the smart-home subtrees aside (NOT all of /opt — other
#    apps may live there too). This becomes your safety net.
ssh you@lab 'sudo mkdir -p /opt.before-restore && \
  for d in ha mqtt5 zb2mqtt node-red portainer; do \
    [ -e "/opt/$d" ] && sudo mv "/opt/$d" /opt.before-restore/; \
  done'

# 3. Extract the chosen tarball (only contains those five subtrees)
ssh you@lab "sudo tar xzf ~/backups/smart-home-YYYY-MM-DD_HHMM.tar.gz -C /opt"

# 4. Re-apply ownership for the deploy user (skips /opt/ha by design)
ssh you@lab "cd ~/smart-home && sudo ./scripts/init-host.sh"

# 5. Bring it back up
./scripts/deploy.sh
./scripts/health.sh

# 6. Once you've verified everything works, drop the safety copy
ssh you@lab "sudo rm -rf /opt.before-restore"
```

## Inter-service connectivity

All services share the `smarthome` user-defined Docker network, so each
container reaches the others by service name — e.g. zigbee2mqtt connects
to `mqtt://mqtt5:1883`, Home Assistant configures the MQTT integration
with broker `mqtt5`. Service-name DNS works on user-defined networks but
NOT on Docker's default bridge, which is why `compose.yaml` declares its
own network rather than relying on the default.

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
