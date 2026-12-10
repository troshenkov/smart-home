# Security policy

This is a personal homelab project. There are no SLAs. That said:

## Reporting a vulnerability

If you find a security issue in this configuration (e.g. a leaked secret,
a misconfigured service that exposes the host, a weak default), please
**do not open a public GitHub issue** — open a private GitHub Security
Advisory on this repo, or email the maintainer directly.

## Threat model assumed by these defaults

This stack is designed for a **trusted LAN** plus optional Tailscale for
remote access. Anyone with packet-level access to your LAN is treated as
trusted; anyone outside it is treated as hostile. Concretely:

- **All service ports bind `0.0.0.0`** and accept connections from any
  host on the LAN. There's no TLS on most endpoints by default — adding
  TLS to MQTT and HTTP would be the first hardening step if you ever
  share the LAN with untrusted devices (rented apartment, IoT segment
  you don't control, conference Wi-Fi).
- **MQTT credentials transit the LAN in plaintext.** The `.env` file
  holding them is gitignored, but every MQTT publish/subscribe carries
  the username/password (and message payloads) unencrypted over TCP/1883.
  Anyone running tcpdump on the LAN can capture them.
- **The Zigbee dongle's NCP firmware is trusted.** We don't validate
  signatures on flashed firmware (see `docs/dongle-firmware-flashing.md`)
  and we trust that exactly one coordinator owns the Zigbee network.
  A second device in coordinator mode on the same channel could disrupt
  the mesh.
- **Home Assistant runs `privileged: true`** because its supported deploy
  pattern needs USB hotplug, BlueZ over D-Bus, and direct hwmon access
  for several integrations. The trade-off: a HA compromise gives the
  attacker root-equivalent access to the host. If your install doesn't
  use any privileged integrations, drop the flag in `compose.yaml` and
  pass only the specific devices/caps you actually need.
- **Portainer has access to `/var/run/docker.sock`**, which is equivalent
  to root on the host. The Portainer admin login is the only thing
  protecting that. Use a strong password and never expose 9443 to the
  public internet. Since 2026-12-09 it is published on the box's loopback
  only (`127.0.0.1:9443`), so devices on the LAN can't reach it either;
  use an SSH tunnel: `ssh -N -L 9443:127.0.0.1:9443 lab`. Port 8000 (Edge
  agent) is not published.

If you intend to expose any of these services to the public internet,
**don't** without first putting them behind a reverse proxy with TLS and
strong authentication (or, easier, just use Tailscale and skip the
public exposure entirely). And in either case, review each upstream
service's hardening guide before committing.

## Known sharp edges

- **Plaintext secrets in HA's `secrets.yaml`.** Home Assistant's
  `/config/secrets.yaml` (on lab: `/opt/ha/config/secrets.yaml`) holds
  MQTT credentials and any other secret HA references. It's readable
  only by the HA container's user, but it isn't encrypted at rest. A
  host-level compromise reads it directly.
- **The Zigbee `network_key` lives on disk in plaintext.** It's stored
  in `/opt/zb2mqtt/data/configuration.yaml` (managed by z2m itself; not
  this repo's reference template). Treat the entire `/opt/zb2mqtt/data`
  directory as sensitive — anyone with read access can decrypt your
  Zigbee mesh and inject crafted Zigbee frames.
- **Backups are unencrypted tarballs.** The lab-side directory
  (`~/backups/` for the deploy user) and the workstation mirror at
  `~/backup-lab/` contain full snapshots of everything under `/opt`,
  including the Zigbee network key, HA's `secrets.yaml`, and the
  regenerated MQTT password file. Move them off-host promptly
  (`scripts/pull-backups.sh` mirrors them to the workstation), and
  consider encrypting them (e.g. `gpg`, `age`) before uploading to
  shared/cloud storage.
- **Z2M frontend auth is a shared bearer token.** The frontend is gated
  by `Z2M_FRONTEND_TOKEN` (single token, stored in browser localStorage
  after `?token=…`). Rotate it by changing `.env`, redeploying, and
  re-authenticating in each browser. There's no per-user revocation.
