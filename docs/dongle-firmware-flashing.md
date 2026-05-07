# Dongle Firmware Flashing

How to update the EmberZNet NCP firmware on the **Sonoff Zigbee 3.0 USB Dongle Plus-E**
(the `/dev/ttyUSB0` device on `lab`). Three methods, easiest to most manual.

## Quick check first — do you actually need to flash?

```bash
docker exec mqtt5 mosquitto_sub -h localhost -u mq -P "$MQTT_PASSWORD" \
  -t 'zigbee2mqtt/bridge/info' -C 1 | jq '.coordinator.meta'
```

Compare against the latest in
[`darkxst/silabs-firmware-builder/firmware_builds/zbdonglee/`](https://github.com/darkxst/silabs-firmware-builder/tree/main/firmware_builds/zbdonglee).
As of 2026-05-06 this dongle is on **`7.4.5 [GA] / ezsp 13`**, which matches the
latest there — **no flash needed.**

## Firmware naming, so you grab the right file

| File pattern | Use |
|---|---|
| `ncp-uart-hw-vX.Y.Z.0-zbdonglee-115200.gbl` | ✅ NCP firmware for z2m, 115200 baud, HW flow control. **This is the one.** |
| `bootloader-storage-internal-single-vX.Y.Z-zbdonglee.gbl` | The bootloader itself. Rarely updated; only if the bootloader gets bricked. |
| `rcp-uart-hw-vX.Y.Z.0-zbdonglee-460800.gbl` | RCP firmware for OpenThread/Matter. **Not** for z2m. |

## Method 1 — z2m's built-in updater (preferred)

In the z2m frontend at `http://lab:8080`:

1. Settings → Coordinator → Update firmware (path varies by z2m version)
2. Drop in the `ncp-uart-hw-v*.gbl` file
3. z2m stops itself, flashes, restarts

No CLI, no permission dance.

## Method 2 — `universal-silabs-flasher` (what was used historically)

```bash
# stop z2m so it releases the serial port
ssh dmitry@lab "cd ~/smart-home && docker compose stop zb2mqtt"

# fetch firmware (replace VERSION when bumping)
ssh dmitry@lab "wget -O /tmp/ncp-uart-hw.gbl \
  https://github.com/darkxst/silabs-firmware-builder/raw/main/firmware_builds/zbdonglee/ncp-uart-hw-v7.4.5.0-zbdonglee-115200.gbl"

# flash via a throwaway python container (no host pollution)
ssh dmitry@lab "docker run --rm -i \
  --device /dev/ttyUSB0 \
  -v /tmp:/work \
  python:3.12-alpine sh -c '\
    pip install -q universal-silabs-flasher && \
    universal-silabs-flasher --device /dev/ttyUSB0 \
      flash --firmware /work/ncp-uart-hw.gbl'"

# back up and clean up
ssh dmitry@lab "rm /tmp/ncp-uart-hw.gbl && cd ~/smart-home && docker compose up -d zb2mqtt"
```

The flasher auto-triggers bootloader mode via DTR/RTS on the Plus-E
(the CP210x USB bridge exposes those signals), so usually no button press
is required.

## Method 3 — Manual BSL (button method) — only if Method 2 fails

Use this if the flasher can't auto-bootload (bricked NCP, broken bridge,
firmware too divergent, etc.).

1. Unplug the dongle from USB.
2. Hold the **BSL button** on the dongle's side (recessed; a paperclip helps).
3. Plug it back in while holding. Release after ~1 second. The dongle is
   now in bootloader mode.
4. Run the flasher with bootloader-mode flags:
   ```bash
   universal-silabs-flasher --device /dev/ttyUSB0 --bootloader-baudrate 115200 \
     flash --firmware /tmp/ncp-uart-hw.gbl --allow-cross-flashing
   ```

## Recovery if you brick the dongle

- A bad NCP flash usually leaves the bootloader intact. Method 3 (button BSL)
  recovers it.
- A bad **bootloader** flash is genuinely scary — the dongle won't enumerate
  in bootloader mode anymore. Recovery requires a J-Link or similar SWD
  probe wired to the EFR32MG21 testpoints. In practice: don't flash the
  bootloader unless there's a specific reason.

## References

- Firmware builds: https://github.com/darkxst/silabs-firmware-builder
- Flasher tool: https://github.com/NabuCasa/universal-silabs-flasher
- Older flasher (z-stack flavor): https://github.com/agners/silabs-flasher
- Sonoff dongle product page: https://itead.cc/product/sonoff-zigbee-3-0-usb-dongle-plus-v2/
