# Current status — Sony EV9500M on Jetson Orin Nano Super

_Last updated: 2026-07-05_

## Working ✅

| Capability | State | How |
|-----------|-------|-----|
| MIPI CSI capture | ✅ live 1080p UYVY on `/dev/video0` | overlay `serial_c`/port-index 2 |
| Survives reboot | ✅ | `LABEL csi_test` is `DEFAULT`; `camera-reset.service` enabled |
| VISCA control | ✅ 9600 baud on `/dev/ttyTHS1` | UART1 pinmux overlay |
| Camera reset | ✅ held HIGH automatically | `camera-reset.service` (gpiochip0 line 50) |
| IR-cut filter | ✅ switchable in software (VISCA ICR) | `81 01 04 01 02/03 FF` |
| Optical zoom | ✅ keyboard control | `scripts/zoom.py` |
| Local display | ✅ right-half of framebuffer console | `scripts/fb_cam.py` |
| Network preview | ✅ browser MJPEG | `scripts/mjpeg_server.py` |

## Persistent across reboot
- CSI + UART1 overlays (extlinux `DEFAULT csi_test`)
- `camera-reset.service` (enabled) → reset line HIGH, camera boots every time

## NOT persistent (must be re-run / re-sent after a power cycle)
- **IR-cut filter (ICR)** — resets to filter-ON (color). Re-send `81 01 04 01 02 FF` for IR.
- **`fb_cam.py`** local video — run `sudo python3 /home/jetson/fb_cam.py 0`
- **`mjpeg_server.py`** network video — run `nohup python3 /home/jetson/mjpeg_server.py &`
- **`zoom.py`** — interactive, run on demand

## Confirmed hardware facts (don't relitigate)
- Board is on the **`serial_c`** CSI connector (NOT serial_b — that was the multi-day bug).
- Orin Nano has **no hardware video encoder (NVENC fused off)** — only NVDEC + NVJPG.
- Console is **`simplefb`**, no KMS overlay planes → video shown by direct framebuffer blit.
- Soldering is good (VISCA + power + CSI all verified).

## Open / next steps
- [ ] Make `fb_cam.py` a systemd service (auto-start local video on boot).
- [ ] Optional: startup service to send ICR-On ~12 s after boot so it comes up IR-sensitive.
- [ ] Lower `fb_cam.py` latency: raw V4L2 mmap reader + threaded capture (currently ~30 fps
      via OpenCV; target the sub-30 ms the display path is capable of).
- [ ] Keyboard pan/tilt/focus over VISCA (same serial), if desired.
- [ ] Lens is soft — physical focus adjustment on the block (not a software issue).

## Deployed files (snapshot in `deployed/`)
- `deployed/boot/tegra234-camera-ev9500m.dtbo` — CSI overlay (as flashed to `/boot`)
- `deployed/boot/tegra234-uart1-pins.dtbo` + `deployed/tegra234-uart1-pins.dts` — UART1 pinmux
- `deployed/boot/extlinux.conf` — live boot config (`DEFAULT csi_test`, safe `primary` fallback)
- `deployed/boot/extlinux.conf.STOCK-ORIGINAL` — untouched original, for diffing
- `deployed/nv_ev9500m.ko` — built tegracam passthrough driver (insmod, never depmod)
- `deployed/systemd/camera-reset.service` — reset-hold unit
