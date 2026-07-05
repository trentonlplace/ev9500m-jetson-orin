#!/usr/bin/env python3
"""Minimal MJPEG-over-HTTP live preview for the EV9500M on /dev/video0.
Open http://<jetson-ip>:8080/ in any browser on the LAN."""
import cv2, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = 8080
OUT_W, OUT_H = 1280, 720   # downscaled for smooth streaming
JPEG_Q = 80

_lock = threading.Lock()
_latest = {"jpg": None, "n": 0, "fps": 0.0}

def grabber():
    cap = cv2.VideoCapture(0, cv2.CAP_V4L2)
    cap.set(cv2.CAP_PROP_FOURCC, cv2.VideoWriter_fourcc(*"UYVY"))
    cap.set(cv2.CAP_PROP_FRAME_WIDTH, 1920)
    cap.set(cv2.CAP_PROP_FRAME_HEIGHT, 1080)
    if not cap.isOpened():
        print("ERROR: cannot open /dev/video0"); return
    print("camera opened:", cap.get(3), "x", cap.get(4))
    t0, cnt = time.time(), 0
    while True:
        ok, frame = cap.read()
        if not ok:
            time.sleep(0.02); continue
        frame = cv2.resize(frame, (OUT_W, OUT_H))
        ok, jpg = cv2.imencode(".jpg", frame, [cv2.IMWRITE_JPEG_QUALITY, JPEG_Q])
        if not ok:
            continue
        cnt += 1
        dt = time.time() - t0
        fps = cnt/dt if dt > 0 else 0.0
        with _lock:
            _latest["jpg"] = jpg.tobytes(); _latest["n"] += 1; _latest["fps"] = fps
        if dt > 2.0:
            t0, cnt = time.time(), 0

PAGE = b"""<!doctype html><html><head><title>EV9500M live</title>
<style>body{margin:0;background:#111;color:#ddd;font-family:sans-serif;text-align:center}
img{max-width:100%;height:auto}h3{margin:8px}</style></head>
<body><h3>Sony EV9500M &mdash; live /dev/video0 (serial_c, 4-lane MIPI CSI)</h3>
<img src="/stream"></body></html>"""

class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        if self.path == "/stream":
            self.send_response(200)
            self.send_header("Content-Type", "multipart/x-mixed-replace; boundary=frame")
            self.send_header("Cache-Control", "no-cache")
            self.end_headers()
            last = -1
            try:
                while True:
                    with _lock:
                        jpg = _latest["jpg"]; n = _latest["n"]
                    if jpg is None or n == last:
                        time.sleep(0.005); continue
                    last = n
                    self.wfile.write(b"--frame\r\nContent-Type: image/jpeg\r\n")
                    self.wfile.write(("Content-Length: %d\r\n\r\n" % len(jpg)).encode())
                    self.wfile.write(jpg); self.wfile.write(b"\r\n")
            except (BrokenPipeError, ConnectionResetError):
                pass
        else:
            self.send_response(200)
            self.send_header("Content-Type", "text/html"); self.end_headers()
            self.wfile.write(PAGE)

if __name__ == "__main__":
    threading.Thread(target=grabber, daemon=True).start()
    time.sleep(2.0)
    srv = ThreadingHTTPServer(("0.0.0.0", PORT), H)
    print(f"serving on http://0.0.0.0:{PORT}/")
    srv.serve_forever()
