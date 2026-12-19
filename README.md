# Sony EV9500M camera block on Jetson Orin Nano Super (4-lane MIPI CSI)

**Status: working.** Live 1920×1080 UYVY capture on `/dev/video0`, with zoom,
focus and IR-cut control over VISCA. JetPack 6.2 / L4T R36.4.3.

![MIPI conversion board V2.1](hardware/cad/board-v2.1-hero.png)

## The problem

The Sony FCB-EV9500M is a full camera block (30× optical zoom, built-in ISP,
IR-cut filter) with a 4-lane MIPI CSI video output, which makes it a strong
night camera for a Jetson. Out of the box, though, the two don't fit together:

- **No physical path.** The camera's 30-pin 0.4 mm connector has nothing in
  common with the Jetson's 22-pin CSI connector, and no adapter exists.
- **No driver.** Jetson's camera stack expects an I2C image sensor with a
  register-level driver. The EV9500M has no I2C interface at all; it's
  controlled over VISCA serial and streams finished YUV video.
- **Clock polarity can't be fixed in software.** The device tree's
  `lane_polarity` setting can invert the data lanes but not the clock lane.
- **It won't boot on a Jetson by default.** The camera stays in reset unless
  its reset line is held high, and the Jetson's UART pins default to GPIO, so
  there's no VISCA control either.

## The solution

1. **Conversion board** ([`hardware/`](hardware/README.md)): a 4-layer PCB that
   carries the four data pairs and the clock pair from the camera connector to
   J21, with the clock pair swapped in copper. It also provides the 12 V input,
   the VISCA/reset header, and an RC network on the reset line.
2. **Passthrough driver** ([`nv_ev9500m.c`](nv_ev9500m.c)): a tegracam V4L2
   driver with the I2C sensor calls stubbed out, so the Jetson capture pipeline
   accepts the camera as a 1080p UYVY source. It builds out-of-tree against the
   stock kernel.
3. **Device-tree overlay** ([`tegra234-camera-ev9500m.dts`](tegra234-camera-ev9500m.dts)):
   4 lanes on `serial_c`, with `lane_polarity = "15"` correcting the data pairs.
4. **Boot plumbing** ([`deployed/`](deployed/)): a UART1 pinmux overlay for
   VISCA on `/dev/ttyTHS1`, and `camera-reset.service` to hold the camera's
   reset line high from boot.

The result is standard V4L2 video on `/dev/video0`, plus VISCA control of
zoom, focus and day/night mode from [`scripts/`](scripts/).

**→ [`hardware/`](hardware/README.md)**: the conversion board: cabling, J21 pin
remap, VISCA/reset header, reset RC network, renders, and JLCPCB fab files.

![Board mounting on the camera, exploded view](hardware/cad/mounting-exploded.png)

![Camera to conversion board to Jetson](hardware/cad/wiring-overview.png)

The camera-to-board cable must be a **KEL USL20-30SS micro-coax assembly, N type**.

**→ [`docs/NOTES.md`](docs/NOTES.md)**: full setup walkthrough.

**→ [NVIDIA Developer Forum thread](https://forums.developer.nvidia.com/t/sony-fcb-ev9500m-working-on-orin-nano-super-jetpack-6-full-device-tree-passthrough-driver-and-conversion-board-docs/392753)**: discussion and questions.

---

## Install

> **Not yet tested on hardware.** The installer script below is new and has not
> been run on a real Jetson yet. Hardware testing is planned within the next
> month; this note will be removed once it passes. The manual steps further down
> are the configuration that is confirmed working. If you try the installer
> before then, have an HDMI monitor and keyboard connected so you can reach the
> boot menu.

On a Jetson Orin Nano (8GB module, p3767-0005) running JetPack 6.2:

```bash
curl -fsSL https://raw.githubusercontent.com/trentonlplace/ev9500m-jetson-orin/main/install.sh | sudo bash
```

Or clone the repo and run `sudo ./install.sh`. Then reboot.

What it does:

- checks the board and JetPack version, and stops if they don't match
- installs build tools and the kernel headers matching your installed kernel
  (it never upgrades the kernel)
- builds the driver and installs it to `/opt/ev9500m` (loaded with `insmod` at
  boot; never registered with `depmod`)
- compiles the two device-tree overlays into `/boot`
- backs up `/boot/extlinux/extlinux.conf`, then adds an `ev9500m` boot entry
  copied from your own `primary` entry and makes it the default
- installs `camera-reset.service` and `ev9500m-driver.service`
- adds you to the `dialout` group for VISCA

**If something goes wrong:** your `primary` boot entry is never modified. Pick
`primary` from the boot menu on the HDMI console, then run `sudo ./uninstall.sh`,
which removes everything and restores your previous default boot entry. If the
driver ever crashes while loading, it is skipped on later boots rather than
retried.

To remove: `sudo ./uninstall.sh`, then reboot.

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

### Manual setup (confirmed working)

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
- `install.sh`, `uninstall.sh`: installer and its undo (not yet hardware-tested)
- `deployed/`: UART1 pinmux overlay, services, boot-time driver loader, and a
  reference `extlinux.conf` (it contains one specific machine's disk ID, so
  don't copy it onto another Jetson)
- `scripts/`: VISCA zoom control, framebuffer viewer, MJPEG network stream
- `hardware/`: conversion board docs, renders, fab files
- `platform/`, `include/`: supporting headers
- `dt_patcher.c`, `nvcsi_pol_test.c`: early experiments, not needed for the working setup

## License

Open for anyone to use, modify and build. Code is GPL-2.0, the board design is
CERN-OHL-P-2.0, and the documentation and images are CC BY 4.0. See
[LICENSE.md](LICENSE.md).
