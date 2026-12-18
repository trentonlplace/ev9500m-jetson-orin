# Sony EV9500M camera block on Jetson Orin Nano Super (4-lane MIPI CSI)

Getting a **Sony EV9500M** camera block (VISCA-controlled, YUV output over 4-lane
MIPI CSI) streaming on a **Jetson Orin Nano Super** through a custom conversion
board wired to the J21 22-pin CSI connector.

**Status: working.** Live 1920×1080 UYVY frames captured off `/dev/video0` on
2026-07-04.

![MIPI conversion board](hardware/cad/mipi-conversion-board-render.png)

**→ [`hardware/`](hardware/README.md)** — the conversion board itself: what it does,
the custom J21 pin remap, the VISCA/reset side channel and its RC network, CAD
renders and STEP model, and the map of which firmware files in this repo make it work.

---

## Working configuration

| Item | Value |
|------|-------|
| **CSI connector** | **`serial_c` / `port-index = 2`** ← this was the whole ballgame |
| MIPI lanes | 4-lane D-PHY, `bus-width = 4`, `num_lanes = 4` |
| Lane polarity | `lane_polarity = "15"` (0b01111 — 4 data pairs inverted on the board, CLK not) |
| Format | `mode_type = yuv`, `pixel_phase = uyvy`, `csi_pixel_bit_depth = 16`, 1920×1080 |
| Sensor node | `sony,ev9500m` on `i2c@3180000` (tegracam passthrough — no real I2C sensor to probe; control is VISCA serial) |
| Reset | GPIO `gpiochip0` line 50 (header pin 12), held HIGH by `camera-reset.service` |
| VISCA control | `/dev/ttyTHS1` (UART1, header pins 8/10) @ 9600 baud, enabled by the UART1 pinmux overlay |
| Boot entry | `LABEL csi_test` (DEFAULT) = uart1 + ev9500m overlays; `LABEL primary` kept as a no-overlay safe fallback |

Capture test that confirms it:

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

---

## Debugging post-mortem — the assistant (me, Claude) was wrong for a long time, and the human called it

I'll be blunt, because the human asked me to be and because it's true: I burned a
lot of time chasing the wrong thing, and **the human solved this, not me.**

**What I kept doing wrong:**

- I repeatedly concluded the overlay "was working" because a device-tree node
  existed, the driver bound, and the capture pipeline *armed*. Those are necessary,
  not sufficient. Armed-and-silent is exactly what a **wrong physical connector**
  looks like, and I didn't take that seriously for far too long.
- I fixated on the camera and the MIPI signal — polarity, lane order, settle times,
  the conversion board's soldering — and kept implying the hardware was the
  suspect.
- When a Raspberry Pi HQ cam streamed 4K on `serial_b`, I treated that as proof
  that `serial_b` was correct for *our* camera. It only proved `serial_b` was right
  for **the connector the RPi cam happened to be plugged into.** The Orin Nano has
  **two** CSI connectors. That distinction was the entire bug and I glossed over it.

**What the human did right:**

- Insisted the soldering was fine and pointed out the obvious logic I kept ignoring:
  **VISCA and 12 V power run through the same solder joints and both worked** — so
  the joints were good.
- Flatly told me the overlay wasn't doing what I thought and to **stop guessing and
  go read the docs.** That was correct. It forced me to actually decompile the
  *live* kernel device tree and verify the graph end-to-end instead of trusting my
  own source file.
- That verification is what finally isolated the one unverified variable — **which
  of the two physical connectors the board was in.** Switching `serial_b → serial_c`
  produced frames on the first try.

**Lesson for future me:** "the DT node is present and the driver bound" ≠ "the
pipeline is pointed at the right hardware." When a MIPI capture arms but stays
silent, verify the **physical connector / `port-index` / `tegra_sinterface`** against
where the camera is *actually plugged in* before blaming the sensor, the polarity,
or someone's soldering. And when the human who built and soldered the hardware says
the hardware is fine — listen to them earlier.

Credit where it's due: **the human debugged this. I was the rubber duck that kept
quacking the wrong answer.**

---

## Files

- `tegra234-camera-ev9500m.dts` — the working CSI overlay (serial_c / port-index 2)
- `nv_ev9500m.c` / `nv_ev9500m.ko` — tegracam passthrough V4L2 driver for the block
- `platform/`, `include/` — supporting headers
- `dt_patcher.c`, `nvcsi_pol_test.c` — earlier runtime experiments (superseded; kept for history)
