#!/usr/bin/env python3
import sys, os, mmap, struct, fcntl, signal, time
import numpy as np
import cv2

FBIOGET_VSCREENINFO = 0x4600
with open('/dev/fb0','rb') as f:
    vi = bytearray(160); fcntl.ioctl(f, FBIOGET_VSCREENINFO, vi)
XRES, YRES = struct.unpack('<2I', vi[:8])
BPP = struct.unpack('<I', vi[24:28])[0]
STRIDE = int(open('/sys/class/graphics/fb0/stride').read().strip())
PXPERROW = STRIDE // 4
FBSIZE = STRIDE * YRES
assert BPP == 32

fbf = os.open('/dev/fb0', os.O_RDWR)
fb = mmap.mmap(fbf, FBSIZE, mmap.MAP_SHARED, mmap.PROT_READ | mmap.PROT_WRITE)
fbarr = np.frombuffer(fb, dtype=np.uint8).reshape(YRES, PXPERROW, 4)

running = [True]
def stop(*_): running[0] = False
signal.signal(signal.SIGTERM, stop)
signal.signal(signal.SIGINT, stop)

cap = cv2.VideoCapture(0, cv2.CAP_V4L2)
cap.set(cv2.CAP_PROP_FOURCC, cv2.VideoWriter_fourcc(*"UYVY"))
cap.set(cv2.CAP_PROP_FRAME_WIDTH, 1920)
cap.set(cv2.CAP_PROP_FRAME_HEIGHT, 1080)
cap.set(cv2.CAP_PROP_BUFFERSIZE, 1)
if not cap.isOpened():
    print("ERROR: cannot open /dev/video0", flush=True); sys.exit(1)

bgrx = np.empty((YRES, XRES, 4), dtype=np.uint8)
bgrx[:, :, 3] = 0

t0 = time.time(); n = 0; last = t0
try:
    while running[0]:
        ok, frame = cap.read()
        if not ok:
            time.sleep(0.005); continue
        if frame.shape[1] != XRES or frame.shape[0] != YRES:
            frame = cv2.resize(frame, (XRES, YRES), interpolation=cv2.INTER_LINEAR)
        bgrx[:, :, 0:3] = frame
        fbarr[:, :XRES, :] = bgrx
        n += 1
        now = time.time()
        if now - last >= 2.0:
            print(f"fps={n/(now-t0):.1f}", flush=True); last = now
finally:
    fbarr[:] = 0
    fb.flush(); fb.close(); os.close(fbf)
    cap.release()
    print("stopped", flush=True)
