# Dongle Firmware Flashing

How to update the EmberZNet NCP firmware on the **Sonoff Zigbee 3.0 USB Dongle Plus-E**
(the `/dev/ttyUSB0` device on `lab`). Two methods: the flasher tool, and the
button if the tool cannot start the bootloader by itself. Zigbee2MQTT has no
firmware updater for the dongle; its
[adapter page](https://www.zigbee2mqtt.io/guide/adapters/emberznet.html) lists
external tools only.

## Quick check first — do you actually need to flash?

```bash
docker exec mqtt5 mosquitto_sub -h localhost -u mq -P "$MQTT_PASSWORD" \
  -t 'zigbee2mqtt/bridge/info' -C 1 | jq '.coordinator.meta'
```

As of 2027-01-01 this dongle is on **`7.4.5 [GA] / ezsp 13`**. Zigbee2MQTT lists
7.4.x as supported, so **no flash is needed.** Don't flash a working dongle only
to get a higher number.

Newer builds are on the
[Releases page](https://github.com/darkxst/silabs-firmware-builder/releases) of
the same project (latest stable on that date: 8.0.3, from 2025-06-27). The
`firmware_builds/` folder on the `main` branch holds only the older ones, up to
7.4.x.

## Firmware naming, so you grab the right file

| File pattern | Use |
|---|---|
| `ncp-uart-hw-vX.Y.Z.0-zbdonglee-115200.gbl` | ✅ NCP firmware for z2m, 115200 baud, HW flow control. **This is the one.** |
| `bootloader-storage-internal-single-vX.Y.Z-zbdonglee.gbl` | The bootloader itself. Rarely updated; only if the bootloader gets bricked. |
| `rcp-uart-hw-vX.Y.Z.0-zbdonglee-460800.gbl` | RCP firmware for OpenThread/Matter. **Not** for z2m. |
| `zbdonglee_zigbee_ncp_X.Y.Z.0_sw_flow_115200.gbl` (Releases page) | Newer NCP firmware, with **software** flow control. Not tried here: check the `rtscts` setting of z2m before using it. |

## Method 1 — `universal-silabs-flasher`

```bash
# stop z2m so it releases the serial port, and save its data
ssh you@lab "cd ~/smart-home && docker compose stop zb2mqtt"
ssh you@lab "mkdir -m 700 ~/zb2mqtt-backup && cp -r /opt/zb2mqtt/data ~/zb2mqtt-backup/"

# fetch firmware (replace VERSION when bumping)
ssh you@lab "wget -O /tmp/ncp-uart-hw.gbl \
  https://github.com/darkxst/silabs-firmware-builder/raw/main/firmware_builds/zbdonglee/ncp-uart-hw-v7.4.5.0-zbdonglee-115200.gbl"

# flash via a throwaway python container (no host pollution);
# do not unplug the dongle or power off the box until it finishes
ssh you@lab "docker run --rm -i \
  --device /dev/ttyUSB0 \
  -v /tmp:/work \
  python:3.12-alpine sh -c '\
    pip install -q universal-silabs-flasher==1.3.0 && \
    universal-silabs-flasher --device /dev/ttyUSB0 --bootloader-reset rts_dtr \
      flash --firmware /work/ncp-uart-hw.gbl'"

# start z2m again, clean up, check the version
ssh you@lab "rm /tmp/ncp-uart-hw.gbl && cd ~/smart-home && docker compose up -d zb2mqtt"
ssh you@lab "sleep 20; docker logs --since 2m zb2mqtt | grep -i 'firmware version'"
```

`--bootloader-reset rts_dtr` starts the bootloader through the DTR/RTS lines of
the CP210x USB bridge, so usually no button press is required.

The data folder has the Zigbee network key: keep the backup private, and delete
it when everything works.

## Method 2 — Manual BSL (button method) — only if Method 1 fails

Use this if the flasher can't auto-bootload (bricked NCP, broken bridge,
firmware too divergent, etc.).

1. Unplug the dongle from USB.
2. Hold the **BSL button** on the dongle's side (recessed; a paperclip helps).
3. Plug it back in while holding. Release after ~1 second. The dongle is
   now in bootloader mode.
4. Run the flasher in the same container as in Method 1, but without
   `--bootloader-reset`. It finds a dongle that is already in the bootloader:
   ```bash
   universal-silabs-flasher --device /dev/ttyUSB0 \
     flash --firmware /work/ncp-uart-hw.gbl
   ```

## Recovery if you brick the dongle

- A bad NCP flash usually leaves the bootloader intact. Method 2 (button BSL)
  recovers it.
- A bad **bootloader** flash is genuinely scary — the dongle won't enumerate
  in bootloader mode anymore. Recovery requires a J-Link or similar SWD
  probe wired to the EFR32MG21 testpoints. In practice: don't flash the
  bootloader unless there's a specific reason.

## References

- Firmware builds: https://github.com/darkxst/silabs-firmware-builder
- Flasher tool: https://github.com/NabuCasa/universal-silabs-flasher
- Older flasher (z-stack flavor): https://github.com/agners/silabs-flasher
- Sonoff's own flashing guide (PDF): https://sonoff.tech/wp-content/uploads/2022/08/SONOFF-Zigbee-3.0-USB-dongle-plus-firmware-flashing-.pdf

## What was checked

2027-01-01: the options above exist in `universal-silabs-flasher` 1.3.0, and it
reads the 7.4.5 file. Older guides use `--allow-cross-flashing` and
`--bootloader-baudrate`; 1.3.0 has neither. The dongle itself was **not** flashed
with these exact commands, and the button steps were not tried again.
