# MIPI Conversion Board — Sony EV9500M → Jetson Orin Nano J21

A small adapter board that carries a **Sony FCB-EV9500M block camera's 4-lane MIPI
CSI output** onto the **Jetson Orin Nano devkit's J21 22-pin CSI connector**, plus a
4-pin side channel for the camera's VISCA control serial and reset line.

The EV9500M is not a raw image sensor — it's a full camera block (ISP, optical zoom,
IR-cut filter) that happens to speak 4-lane MIPI D-PHY out and VISCA serial in. No
off-the-shelf adapter exists for putting one on a Jetson 22-pin CSI connector, so
this board bridges the two, with the J21 pinout custom-remapped to make the lane
geometry work.

![Board mounting on the camera, exploded view](cad/mounting-exploded.png)

![Board V2.1](cad/board-v2.1-hero.png)

| Top | Bottom | Angle |
|-----|--------|-------|
| ![Top](cad/board-v2.1-top.png) | ![Bottom](cad/board-v2.1-bottom.png) | ![Angle](cad/board-v2.1-hero2.png) |

*PCB V2.1 with red solder mask. Connectors: camera-side 30-pin micro-coax
receptacle (KEL USL00-30L-C, top), Jetson J21-side FFC (22-pin, below it), DC barrel jack for 12 V, 4-pin
UART/reset header (H1), and a 4-pin 2.0 mm JST-style right-angle connector (U6)
carrying the same four signals as H1 (use either one). The owl logo is **exposed copper** (copper fill +
solder-mask opening), so it finishes as bare gold with ENIG.
3D model: [`cad/mipi-conversion-board-v2.1.step`](cad/mipi-conversion-board-v2.1.step).*

## Cabling

![Camera to conversion board to Jetson](cad/wiring-overview.png)

Two cables are needed:

| From | To | Cable |
|------|----|-------|
| Camera 30-pin connector (KEL USL00-30L-C) | Board U2 (KEL USL00-30L-C) | **KEL USL20-30SS** 30-pin micro-coax cable assembly, **N type** |
| Board CN23 (22-pin FPC, bottom contact) | Jetson J21 / CAM1 (22-pin) | 22-pin FFC, 0.5 mm pitch |

**Make sure the micro-coax cable is the KEL USL20-30SS in the N type.** These
cables are sold in more than one wiring variant, and the board is laid out for
the N type; another variant will not line the camera's pins up with the board's.

The render is illustrative: the camera is a simplified block drawn to Sony's
outline dimensions (56 × 64 × 125 mm), and cable lengths are not to scale. Use
the J21 pin table below, and the `J21`/`CAM1` silkscreen on the Jetson, to
confirm which of the two Jetson camera connectors to use.

## Mounting on the camera

The exploded view at the top of this page shows the assembly. The board is sized to backpack on the rear of the camera. Its four corner holes
(2.1 mm, for M2) sit on a 44 × 43.3 mm pattern, the same as the four M2 threaded
holes on the back of the FCB-EV9500M, so it fastens with four M2 screws.

Sony's drawing limits the usable thread depth in those holes to **3 mm from the
back surface**, so pick a screw length that does not go deeper than that after
passing through the 1.6 mm board (and any spacer). The through-hole parts have
leads sticking out of the underside, so a short spacer or washer under each
corner keeps them off the camera body.

The render is illustrative: the camera is a simplified block.

## PCB V2.1 (EasyEDA Pro)

Designed in EasyEDA Pro (project "CSI Interface Board"). **Four-layer** board:
signals on top and bottom with GND pours, and both inner layers solid GND planes
(stitched by the ground vias), giving the CSI pairs an unbroken reference. The MIPI differential pairs (4 data + clock) are
length-matched and never re-routed by tooling — everything else (12 V, VISCA
TX/RX, reset, power LED) is ordinary 45° routing.

Changes in V2.1:
- Solid **power LED** (LED1 + 2 kΩ R4 across 12 V, ~5 mA) replaces the earlier
  555 blinker idea. **Both are optional**: they only show that 12 V is present,
  so the board works the same with LED1 and R4 left unpopulated.
- **H1 4-pin 2.54 mm header** for jumper-wire access to RESET / VIS_TX /
  VIS_RX / GND (silk-labeled Rst / Tx→Jetson GPIO 10 / Rx→Jetson GPIO 8 / GND).
- RC reset network (100 Ω + 100 nF) next to the jack.
- Owl logo converted from silkscreen to exposed copper.

Schematic and PCB netlists match exactly; DRC is clean (0 errors, 0 unrouted).

### Ordering from JLCPCB

Fab files are in [`fab/`](fab/):

| File | Upload where |
|------|--------------|
| [`MIPI-Conversion-Board-V2.1_Gerber.zip`](fab/MIPI-Conversion-Board-V2.1_Gerber.zip) | PCB order: Gerber upload |
| [`MIPI-Conversion-Board-V2.1_BOM.csv`](fab/MIPI-Conversion-Board-V2.1_BOM.csv) | PCB Assembly: BOM |
| [`MIPI-Conversion-Board-V2.1_CPL.csv`](fab/MIPI-Conversion-Board-V2.1_CPL.csv) | PCB Assembly: pick-and-place |

Options: **4 layers**, 1.6 mm, **red solder mask**, **ENIG** finish (makes the
owl gold; HASL leaves it silver), 1 oz outer copper. (BOM/CPL are UTF-16 tab-separated,
as EasyEDA exports them; JLCPCB accepts them as-is.)

**The two cable connectors are not stocked by JLCPCB**, so expect to buy them
separately and solder them by hand (the working board was hand-soldered):

| Ref | Part | Notes |
|-----|------|-------|
| U2 | **KEL USL00-30L-C**, 30-pin, 0.4 mm pitch micro-coax connector | Same connector as on the camera. The BOM row names the footprint `USL00-30L-A`; the part fitted was the `-C`. |
| CN23 | **22-pin FPC/FFC socket, 0.5 mm pitch, bottom contact** | Generic part, sold in mixed-pin-count packs. |

**Optional parts:** LED1 and the resistor beside it (R4, 2 kΩ) are only a power
indicator. Leave both off if you don't want it. Don't confuse R4 with R1
(100 Ω), which is part of the reset network and is required.

Both connectors came from eBay. Searching these listing titles finds them:

- `KEL Connector USL00-30L-C 0.4mm Pitch 30pin Coaxial Connector` (sold in packs of 5)
- `0.5mm Pitch 4 - 60Pin FPC FFC Connector Socket Flat Cable Bottom Contact` (choose the 22-pin option)

Both are fine-pitch, so use flux and a fine tip or hot air, and check for
bridges under magnification. If you do order assembly for the rest, check the
orientation of the barrel jack in the assembly preview before confirming.

---

## J21 pinout (custom remap — NOT the standard RPi-cam pinout)

| J21 Pin | Signal | | J21 Pin | Signal |
|---------|-----------|-|---------|-----------|
| 1–3 | NC | | 13 | GND |
| 4 | GND | | 14 | CSI_CLK_N |
| 5–6 | NC | | 15 | CSI_CLK_P |
| 7 | GND | | 16 | GND |
| 8 | CSI_D3_N | | 17 | CSI_D1_N |
| 9 | CSI_D3_P | | 18 | CSI_D1_P |
| 10 | GND | | 19 | GND |
| 11 | CSI_D2_N | | 20 | CSI_D0_N |
| 12 | CSI_D2_P | | 21 | CSI_D0_P |
| | | | 22 | GND |

Jetson-side pad mapping (from the Orin Nano carrier spec, SP-11324-001): the four
data lanes land on CSI2_D0/D1 + CSI3_D0/D1 (x4 mode combines the two bricks), clock
on CSI2_CLK. The board's routing leaves the **four data pairs P/N-swapped** relative
to the Jetson pads; the clock pair lands true. This is corrected in software, not
hardware — the device tree sets `lane_polarity = "15"` (0b01111: 4 data pairs
inverted, clock not).

On V2.1 the clock swap is in copper: camera CSICP (camera pin 19) lands on J21
pin 14 and CSICN (camera pin 18) on J21 pin 15, while each data pair runs N to
the lower J21 pin and P to the higher one. Verified against the PCB pad nets.

> **Which CSI connector matters.** The Orin Nano devkit has two 22-pin CSI
> connectors on different CSI bricks: one is `serial_b` / `port-index 1`, the other
> is `serial_c` / `port-index 2`. This board's working configuration uses the
> **`serial_c`** connector. Plugging into the other one arms the capture pipeline
> and then never receives frames.

## UART / reset connector (4-pin)

Separate from the CSI path. Carries the camera's VISCA control serial (3.3 V) and a
reset line.

There are **two ways to connect it**, wired in parallel to the same four signals.
Use whichever suits your wiring; you only need one, and can leave the other
unpopulated:

- **H1**: 4-pin 2.54 mm pin header, for ordinary jumper wires.
- **U6**: 4-pin 2.0 mm JST-style right-angle connector, for a latching plug.

| Pin | Signal | Goes to |
|-----|--------|---------|
| 4 | RESET | Jetson 40-pin header pin 12 (GPIO), via RC network below |
| 3 | VIS_TX | Jetson pin 10 (UART1 RX) |
| 2 | VIS_RX | Jetson pin 8 (UART1 TX) |
| 1 | GND | GND |

Pin numbers are the V2.1 footprint pad numbers, identical on H1 and U6 (read off
the PCB). H1 is also silk-labeled by function. Older notes number this connector
from the opposite end (RESET = pin 1); the physical order is the same.

VISCA runs at 9600 baud on the Jetson's `/dev/ttyTHS1` (UART1) — note UART1 needs a
pinmux overlay on JetPack 6 (`deployed/tegra234-uart1-pins.dtbo`) because the pins
default to GPIO mode.

### Reset line RC network

```
Jetson GPIO ──[100 Ω series]──●── camera RESET (camera pin 26)
                              │
                           [100 nF]
                              │
                             GND
```

The camera's RESET is active-LOW and the camera will not boot unless the line is
held HIGH — a Jetson GPIO defaults LOW at boot, which leaves the camera dead (0 V on
VISCA TX, no CSI). The `deployed/systemd/camera-reset.service` unit holds the line
HIGH at boot. The RC network slows the edge and keeps cable noise from causing
spurious resets. After a reset release the block takes up to ~10 s to boot, then
announces itself with a VISCA Network Change message.

## Power

The camera block is powered from 12 V, delivered through the board's power
connector. Power and VISCA share the board's solder joints with the CSI path — a
useful diagnostic fact: if VISCA responds and the camera powers up, the board-level
joints are good, and a dead video pipeline is a software/connector-selection
problem, not a soldering problem.

## Firmware that makes it work (in this repo)

| File | Role |
|------|------|
| [`../tegra234-camera-ev9500m.dts`](../tegra234-camera-ev9500m.dts) | CSI device-tree overlay: `serial_c`, 4-lane, UYVY 1920×1080, `lane_polarity "15"` |
| [`../nv_ev9500m.c`](../nv_ev9500m.c) | Tegracam passthrough V4L2 driver (`sony,ev9500m`) — no I2C probe, control is VISCA |
| [`../deployed/tegra234-uart1-pins.dts`](../deployed/tegra234-uart1-pins.dts) | UART1 pinmux overlay for VISCA on `/dev/ttyTHS1` |
| [`../deployed/systemd/camera-reset.service`](../deployed/systemd/camera-reset.service) | Holds the camera reset line HIGH from boot |
| [`../deployed/boot/extlinux.conf`](../deployed/boot/extlinux.conf) | Boot entry wiring the overlays in (with a no-overlay fallback entry) |

Build + install steps are in the [top-level README](../README.md); the full
reproduce-from-scratch walkthrough is in [`../docs/NOTES.md`](../docs/NOTES.md).
