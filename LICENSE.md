# License

Copyright (c) 2026 Trenton Place, except where a file says otherwise.

This project is open: anyone may use it, copy it, change it, build the board,
and share or sell what they make. Different parts are under different licenses
because the driver is based on NVIDIA's GPL code.

| Part | Files | License |
|------|-------|---------|
| Driver, device-tree overlays, installer, scripts | `*.c`, `*.h`, `*.dts`, `Makefile`, `install.sh`, `uninstall.sh`, `deployed/`, `scripts/`, `include/`, `platform/` | [GPL-2.0-only](LICENSES/GPL-2.0-only.txt) |
| Conversion board hardware design | `hardware/fab/`, `hardware/cad/*.step` | [CERN-OHL-P-2.0](https://ohwr.org/cern_ohl_p_v2.txt) (CERN Open Hardware Licence Version 2, Permissive) |
| Documentation and images | `*.md`, `docs/`, `hardware/cad/*.png` | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |

## Notes

- The driver (`nv_ev9500m.c`) and several headers are derived from NVIDIA's
  Linux for Tegra sources. Those files keep NVIDIA's copyright notice and
  licence header; a header inside a file takes precedence over the table above
  (for example `include/nvidia/conftest.h` is MIT).
- For the hardware and the documentation, the only condition is credit: keep
  the copyright notice, and for CC BY material say who made it and link back
  to this repository.
- Everything is provided as-is, with no warranty of any kind. If you build or
  install it, you do so at your own risk.
