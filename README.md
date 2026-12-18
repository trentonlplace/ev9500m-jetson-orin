# Sony EV9500M camera block on Jetson Orin Nano Super (4-lane MIPI CSI)

A **Sony FCB-EV9500M** camera block (VISCA-controlled, YUV output over 4-lane
MIPI CSI) streaming on a **Jetson Orin Nano Super** through a custom conversion
board on the J21 22-pin CSI connector.

**Status: working.** Live 1920×1080 UYVY capture on `/dev/video0`, with zoom,
focus and IR-cut control over VISCA. JetPack 6.2 / L4T R36.4.3.

![MIPI conversion board V2.1](hardware/cad/board-v2.1-hero.png)

**→ [`hardware/`](hardware/README.md)**: the conversion board: J21 pin remap,
VISCA/reset header, reset RC network, renders, and JLCPCB fab files.

**→ [`docs/NOTES.md`](docs/NOTES.md)**: full setup walkthrough.

**→ [NVIDIA Developer Forum thread](https://forums.developer.nvidia.com/t/sony-fcb-ev9500m-working-on-orin-nano-super-jetpack-6-full-device-tree-passthrough-driver-and-conversion-board-docs/392753)**: discussion and questions.

---

## Working configuration

| Item | Value |
|------|-------|
| **CSI connector** | **`serial_c` / `port-index = 2`** (the devkit has two 22-pin CSI connectors; this is the one that works) |
| MIPI lanes | 4-lane D-PHY, `bus-width = 4`, `num_lanes = 4` |
| Lane polarity | `lane_polarity = "15"` (0b01111: 4 data pairs inverted on the board; the clock pair is swapped in copper) |
| Format | `mode_type = yuv`, `pixel_phase = uyvy`, `csi_pixel_bit_depth = 16`, 1920×1080 |
| Sensor node | `sony,ev9500m` on `i2c@3180000` (tegracam passthrough; there is no I2C sensor, control is VISCA serial) |
| Reset | `gpiochip0` line 50 (header pin 12), held HIGH by `camera-reset.service` |
| VISCA control | `/dev/ttyTHS1` (UART1, header pins 8/10) at 9600 baud, enabled by the UART1 pinmux overlay |
| Boot entry | `LABEL csi_test` (DEFAULT) = UART1 + EV9500M overlays; `LABEL primary` kept as a no-overlay fallback |

Capture test:

```bash
v4l2-ctl -d /dev/video0 \
  --set-fmt-video=width=1920,height=1080,pixelformat=UYVY \
  --stream-mmap=5 --stream-count=5 --stream-to=/tmp/frames.raw
# 5 frames = 20,736,000 bytes, exit 0, zero CSI errors
```

Build the overlay:

```bash
dtc -@ -I dts -O dtb -o tegra234-camera-ev9500m.dtbo tegra234-camera-ev9500m.dts
sudo cp tegra234-camera-ev9500m.dtbo /boot/
# add to the OVERLAYS line of the csi_test LABEL in /boot/extlinux/extlinux.conf, reboot
```

Build the driver (out-of-tree against the stock kernel, no kernel rebuild):

```bash
make
sudo insmod nv_ev9500m.ko   # load with insmod only; never modules_install / depmod
```

---

## Files

- `tegra234-camera-ev9500m.dts`: CSI overlay (serial_c / port-index 2)
- `nv_ev9500m.c`, `Makefile`: tegracam passthrough V4L2 driver
- `deployed/`: UART1 pinmux overlay, `camera-reset.service`, extlinux.conf
- `scripts/`: VISCA zoom control, framebuffer viewer, MJPEG network stream
- `hardware/`: conversion board docs, renders, fab files
- `platform/`, `include/`: supporting headers
- `dt_patcher.c`, `nvcsi_pol_test.c`: early experiments, not needed for the working setup
