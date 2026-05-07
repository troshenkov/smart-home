# Security policy

This is a personal homelab project. There are no SLAs. That said:

## Reporting a vulnerability

If you find a security issue in this configuration (e.g. a leaked secret,
a misconfigured service that exposes the host, a weak default), please
**do not open a public GitHub issue** — open a private GitHub Security
Advisory on this repo, or email the maintainer directly.

## Threat model assumed by these defaults

This stack is designed for a **trusted LAN** plus optional Tailscale for
remote access. Specifically:

- All service ports bind `0.0.0.0` and listen on the LAN. There's no TLS
  on most endpoints by default.
- MQTT credentials are protected on disk (encrypted `.env` via `age`)
  but transit the local network in plaintext.
- The Zigbee dongle's NCP firmware is trusted. Only one Zigbee
  coordinator owns the network.
- Home Assistant runs `privileged: true` because it needs USB / D-Bus
  access for some integrations. If you don't need those, drop the flag.

If you intend to expose any of these services to the public internet,
**don't** without first putting them behind a reverse proxy with TLS and
strong authentication, and review each service's hardening guide.

## Known sharp edges

- `secrets.yaml` on the lab host holds plaintext MQTT credentials. It's
  only readable by the HA container's user but isn't encrypted at rest.
- The Zigbee `network_key` lives in `/opt/zb2mqtt/data/configuration.yaml`
  on the lab host (managed by z2m). Treat the `/opt/zb2mqtt/data`
  directory as sensitive — anyone with read access can decrypt your
  Zigbee mesh.
- Backups under `/home/dmitry/backups/` are unencrypted tarballs of
  everything in `/opt`. Move them off-host promptly (the
  `pull-backups.sh` script does this).
