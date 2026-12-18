# Sony EV9500M on Jetson Orin Nano Super — complete working notes

Everything we did to get the Sony EV9500M block camera fully working over 4-lane
MIPI CSI on a Jetson Orin Nano Super: video capture, live display, IR-cut filter
control, and optical zoom. Written so it can be reproduced from scratch.

**Final state (2026-07-05):** live 1080p UYVY capture on `/dev/video0`; local
low-latency display on the framebuffer console (right half, terminal on the left);
VISCA control for IR-cut filter and optical zoom.

---

## Hardware

- **Camera:** Sony EV9500M block camera — VISCA-controlled, YUV output, 4-lane MIPI CSI.
- **Board:** Jetson Orin Nano Super (p3768 + p3767-0005), JetPack 6.2 / L4T R36.4.3 (kernel 5.15.148-tegra).
- **Conversion board:** takes the block's MIPI + control pins to the Jetson J21 22-pin CSI
  connector (custom-remapped pinout) plus a 4-pin UART (VISCA + reset).
- Connections: 12 V camera power; VISCA TX/RX on 40-pin header pins 8/10; reset on pin 12
  via RC network; CSI 4 data lanes + clock on J21.

---

## 1. CSI capture — the device-tree overlay (the hard part)

The camera outputs 4-lane MIPI YUV. It is **not** an I2C sensor (control is VISCA serial),
so the DT uses a `sony,ev9500m` tegracam **passthrough** node with no real I2C probe.

### THE bug that cost days: wrong CSI connector

The Orin Nano has **two** physical 22-pin CSI connectors. They map to different CSI
bricks: one is `serial_b` / `port-index 1`, the other is `serial_c` / `port-index 2`.

Every early version of the overlay used `serial_b`. The pipeline would **arm and bind
the subdev, then go dead silent** — because NVCSI was listening on the wrong physical
connector. A Raspberry Pi HQ cam that "proved serial_b works" only proved it for the
slot *it* was plugged into; the EV9500M was in the other slot.

**Fix:** `tegra_sinterface = "serial_c"`, `port-index = 2` on all three graph endpoints.
Frames appeared on the first try.

> Lesson: "DT node present + driver bound + pipeline arms" ≠ "pointed at the right
> hardware." When a MIPI capture arms but yields no frames, verify the physical
> connector / `port-index` / `tegra_sinterface` against where the camera is actually
> plugged in — decompile the **live** tree (`dtc -I fs -O dts /proc/device-tree`), don't
> trust the source.

### Working overlay values (`tegra234-camera-ev9500m.dts`)

| Property | Value |
|----------|-------|
| `tegra_sinterface` | `serial_c` |
| `port-index` (all 3 endpoints) | `2` |
| `num_lanes` / `bus-width` | `4` |
| `lane_polarity` | `"15"` (0b01111 — 4 data pairs inverted on the board, CLK not) |
| format | `mode_type=yuv`, `pixel_phase=uyvy`, `csi_pixel_bit_depth=16`, 1920×1080 |
| sensor node | `sony,ev9500m` @ `i2c@3180000`, reset-gpios `<&gpio 50 0>` |

Overlay structure that actually merges on this bootloader: a **single `fragment@0`
targeting `/`** with all nodes nested inline (matches the stock imx477-dual-4lane
overlay). Multi-fragment overlays with `&phandle` targets were silently ignored.

Build & deploy:
```bash
dtc -@ -I dts -O dtb -o tegra234-camera-ev9500m.dtbo tegra234-camera-ev9500m.dts
sudo cp tegra234-camera-ev9500m.dtbo /boot/
# add to the OVERLAYS line of the csi_test LABEL in /boot/extlinux/extlinux.conf
```

Boot entry (persistent): `LABEL csi_test` (set as `DEFAULT`) carries
`OVERLAYS .../tegra234-uart1-pins.dtbo,.../tegra234-camera-ev9500m.dtbo`.
Always keep a `LABEL primary` with no overlays as a safe fallback.

**`FDT` and `OVERLAYS` must both be in the same `LABEL`.** Without an explicit
`FDT /boot/dtb/kernel_tegra234-p3768-0000+p3767-0005-nv-super.dtb` line, L4TLauncher
hands the kernel UEFI's built-in device tree and silently skips every overlay.

Capture test:
```bash
v4l2-ctl -d /dev/video0 --set-fmt-video=width=1920,height=1080,pixelformat=UYVY \
  --stream-mmap=5 --stream-count=5 --stream-to=/tmp/frames.raw
# 5 frames = 20,736,000 bytes, exit 0, zero CSI errors
```

---

## 2. VISCA serial control (UART1)

- Device `/dev/ttyTHS1`, **9600 baud**, 8N1. User is in `dialout` → no sudo needed.
- Requires the **UART1 pinmux overlay** (`tegra234-uart1-pins.dtbo`) — pins 8/10 default to
  GPIO after a fresh flash; the overlay pins `pinctrl-0` onto `serial@3100000`.
  Working register values after kernel pinctrl: TX=`0x400`, RX=`0x440`.
  Writing the pinmux registers at runtime with `devmem` does **not** work on
  Tegra234 (pin 8 stays at 0 V); only the overlay, applied by pinctrl at probe, does.
- **Reset line must be held HIGH** or the camera never boots. Header pin 12 =
  `soc_gpio41_ph7` = **gpiochip0 line 50**. `camera-reset.service` holds it:
  `gpioset --mode=signal gpiochip0 50=1`. Camera takes up to 10 s to boot after reset release,
  then sends a VISCA Network Change message; a reset pulse must be LOW for at least 10 ms
  (Sony technical manual, camera pin 26).
- Sanity: version reply `90 50 00 20 07 0D 01 02 02 FF`.

VISCA reply framing: `90 4x FF` = ACK, `90 5x FF` = completion, `90 50 ... FF` = inquiry reply.

---

## 3. IR-cut filter (day/night) — software, no teardown

The block has a **motorized IR-cut filter** switchable over VISCA (ICR = InfraRed
Cut-filter Removal). No need to physically open the camera.

| Command | Bytes | Effect |
|---------|-------|--------|
| CAM_ICR On | `81 01 04 01 02 FF` | filter **removed** → **IR sensitive** (night) |
| CAM_ICR Off | `81 01 04 01 03 FF` | filter in place → normal color (day) |
| CAM_AutoICR On | `81 01 04 51 02 FF` | camera auto-switches by light level |
| ICR inquiry | `81 09 04 01 FF` | reply `90 50 02 FF`=On / `90 50 03 FF`=Off |

⚠️ **ICR state resets to filter-ON (color) on every camera power cycle.** Confirmed after
reboot. To always boot IR-sensitive, send CAM_ICR On from a startup service after the
camera finishes booting (~10 s after reset release).

Pair with the rig's IR LED illuminator for real night vision.

---

## 4. Optical zoom over VISCA — `scripts/zoom.py`

The block has optical zoom; range `0x0000` (wide) → ~`0x4000` (full tele).

| Command | Bytes |
|---------|-------|
| Tele (in), variable speed p=0–7 | `81 01 04 07 2p FF` |
| Wide (out), variable speed | `81 01 04 07 3p FF` |
| Stop | `81 01 04 07 00 FF` |
| Direct position pqrs | `81 01 04 47 0p 0q 0r 0s FF` |
| Zoom inquiry | `81 09 04 47 FF` → `90 50 0p 0q 0r 0s FF` |

**`scripts/zoom.py`** = interactive keyboard control. Run in a terminal (2nd VT is handy:
Ctrl+Alt+F2). Keys: `w`/`↑`/`+` in, `s`/`↓`/`-` out (hold to zoom continuously, stops
~0.14 s after release), `[` full wide, `,`/`.` speed, `q` quit. Holds continuous zoom by
relying on keyboard auto-repeat + an idle-stop timeout.

---

## 5. Displaying the video

### Local, on the Jetson's own monitor — `scripts/fb_cam.py`  (lowest practical latency)

Key hardware facts discovered:
- **The Orin Nano has NO hardware video encoder (NVENC is fused off).** The NVIDIA V4L2
  GStreamer plugin exposes only `nvv4l2decoder`, no `...enc`. Only NVDEC + NVJPG exist.
  So any H.264/H.265 must be **software** encoded — this, plus client buffering, is what
  blows past 30 ms, *not* MIPI (CSI capture itself is ~2–3 ms).
- The console is a **`simplefb`** framebuffer (`/proc/fb: 0 simple`), no X/Wayland, and
  NVIDIA DRM is not running KMS → **no overlay planes**, so `nvdrmvideosink`/`kmssink`
  can't open a usable DRM device ("Could not open DRM").

So to show video on **one half** of the console while keeping the terminal on the other
half, `fb_cam.py` **blits camera frames directly into the right-half pixels of `/dev/fb0`**
and never touches the left half. They share the framebuffer on disjoint pixels; we rewrite
every frame so any console redraw over our region self-heals. No driver reload, no KMS, no
risk to the console you're typing in.

Framebuffer format (query with `FBIOGET_VSCREENINFO`): 1920×1080, 32bpp, byte order
**BGRX** (matches OpenCV BGR — no swap), **stride 8192** (rows padded past 1920×4=7680 —
must honor it or the image shears).

Run:
```bash
sudo python3 /home/jetson/fb_cam.py 0    # 0 = run until killed; arg = seconds
sudo pkill -f fb_cam.py                   # stop (clears its region on exit)
```
~30 fps (bottleneck is OpenCV's single-threaded capture + UYVY→BGR convert; a raw V4L2
mmap reader with threaded capture would roughly double it and cut latency).

### Over the network (browser) — `scripts/mjpeg_server.py`

MJPEG-over-HTTP, any browser, no client software. ~52 fps @ 720p, ~150–300 ms latency.
```bash
nohup python3 /home/jetson/mjpeg_server.py &   # open http://<jetson-ip>:8080/
```
Higher latency than local because it re-encodes JPEG and the browser buffers. On this
board a lower-latency network path would use the HW JPEG engine (`nvjpegenc`) + UDP + an
mpv client (~50–70 ms) — still not sub-30 (no HW video encoder).

---

## Critical safety rules (kept throughout)

- Never `depmod` untested modules — `insmod`/runtime only.
- Always keep a no-overlay `LABEL primary` fallback in `extlinux.conf`; back it up before edits.
- Never reload display drivers on the console you're using to talk to the machine.
- Test at runtime before making anything persistent.

## Files

- `tegra234-camera-ev9500m.dts` — working CSI overlay (serial_c / port-index 2)
- `nv_ev9500m.c` — tegracam passthrough V4L2 driver
- `scripts/fb_cam.py` — local framebuffer split-screen preview
- `scripts/zoom.py` — keyboard optical-zoom control (VISCA)
- `scripts/mjpeg_server.py` — network MJPEG preview
- `README.md` — quick start + the original debugging post-mortem
