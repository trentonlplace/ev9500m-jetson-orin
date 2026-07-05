#!/usr/bin/env python3
"""Blit the EV9500M camera feed into the RIGHT HALF of the framebuffer console
(/dev/fb0, simplefb) without touching the left half where the terminal/dialog is.

Shares the framebuffer with fbcon by writing only the video's pixels; we rewrite
every frame at camera rate so any console redraw over our region self-heals.

Usage: fb_cam.py [seconds]   (0 or omitted = run until killed)
"""
import sys, os, mmap, struct, fcntl, signal, time
import numpy as np
import cv2

# ---- framebuffer geometry (queried live) ----
FBIOGET_VSCREENINFO = 0x4600
with open('/dev/fb0','rb') as f:
    vi = bytearray(160); fcntl.ioctl(f, FBIOGET_VSCREENINFO, vi)
XRES, YRES = struct.unpack('<2I', vi[:8])
BPP = struct.unpack('<I', vi[24:28])[0]
STRIDE = int(open('/sys/class/graphics/fb0/stride').read().strip())
PXPERROW = STRIDE // 4                      # padded pixels per row
FBSIZE = STRIDE * YRES
assert BPP == 32, f"expected 32bpp, got {BPP}"

# ---- placement: right half, video 960x540, vertically centered ----
VW, VH = 960, 540
X0 = XRES // 2                              # 960 -> right half
Y0 = (YRES - VH) // 2                       # 270 -> centered

dur = float(sys.argv[1]) if len(sys.argv) > 1 else 0.0

fbf = os.open('/dev/fb0', os.O_RDWR)
fb = mmap.mmap(fbf, FBSIZE, mmap.MAP_SHARED, mmap.PROT_READ | mmap.PROT_WRITE)
fbarr = np.frombuffer(fb, dtype=np.uint8).reshape(YRES, PXPERROW, 4)  # BGRX

def clear_region():
    fbarr[Y0:Y0+VH, X0:X0+VW, :] = 0

running = [True]
def stop(*_):
    running[0] = False
signal.signal(signal.SIGTERM, stop)
signal.signal(signal.SIGINT, stop)

cap = cv2.VideoCapture(0, cv2.CAP_V4L2)
cap.set(cv2.CAP_PROP_FOURCC, cv2.VideoWriter_fourcc(*"UYVY"))
cap.set(cv2.CAP_PROP_FRAME_WIDTH, 1920)
cap.set(cv2.CAP_PROP_FRAME_HEIGHT, 1080)
cap.set(cv2.CAP_PROP_BUFFERSIZE, 1)          # lowest latency: freshest frame
if not cap.isOpened():
    print("ERROR: cannot open /dev/video0", flush=True); sys.exit(1)

bgrx = np.empty((VH, VW, 4), dtype=np.uint8)
bgrx[:, :, 3] = 0                            # X byte
t0 = time.time(); n = 0; last = t0
try:
    while running[0]:
        ok, frame = cap.read()               # BGR, 1920x1080
        if not ok:
            time.sleep(0.005); continue
        small = cv2.resize(frame, (VW, VH), interpolation=cv2.INTER_LINEAR)
        bgrx[:, :, 0:3] = small              # BGR -> BGRX (alpha stays 0)
        fbarr[Y0:Y0+VH, X0:X0+VW, :] = bgrx
        n += 1
        now = time.time()
        if now - last >= 2.0:
            print(f"fps={n/(now-t0):.1f}", flush=True); last = now
        if dur > 0 and now - t0 >= dur:
            break
finally:
    cap.release()
    clear_region()
    fb.flush(); fb.close(); os.close(fbf)
    print("stopped, region cleared", flush=True)
