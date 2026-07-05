#!/usr/bin/env python3
"""Keyboard zoom control for the Sony EV9500M over VISCA (/dev/ttyTHS1).

Hold a key to zoom continuously; release and it stops. Runs in your terminal.

  w / + / Up      zoom IN  (tele)
  s / - / Down    zoom OUT (wide)
  [               jump to full WIDE
  ] hold          (use w/s for tele; ] not needed)
  , / .           slower / faster zoom speed
  q / Ctrl-C      quit
"""
import serial, sys, termios, tty, select, time

PORT, BAUD = '/dev/ttyTHS1', 9600
speed = 5                      # 0..7 VISCA zoom speed

if not sys.stdin.isatty():
    print("Run this in a real terminal (it reads live keypresses)."); sys.exit(1)

s = serial.Serial(PORT, BAUD, timeout=0.05)

def w(b): s.write(bytes(b))
def tele():  w([0x81,0x01,0x04,0x07,0x20|speed,0xFF])
def wide():  w([0x81,0x01,0x04,0x07,0x30|speed,0xFF])
def stop():  w([0x81,0x01,0x04,0x07,0x00,0xFF])
def gowide(): w([0x81,0x01,0x04,0x47,0x00,0x00,0x00,0x00,0xFF])
def pos():
    s.reset_input_buffer(); w([0x81,0x09,0x04,0x47,0xFF]); time.sleep(0.05)
    r = s.read(16)
    if len(r) >= 7 and r[1] == 0x50:
        return (r[2]<<12)|(r[3]<<8)|(r[4]<<4)|r[5]
    return None

def status(msg=""):
    p = pos()
    sys.stdout.write(f"\r\033[Kzoom: 0x{p:04X}  speed:{speed}  {msg}   ")
    sys.stdout.flush()

print(__doc__)
fd = sys.stdin.fileno(); old = termios.tcgetattr(fd)
tty.setcbreak(fd)
state = None; last = 0.0
try:
    status("ready")
    while True:
        r,_,_ = select.select([sys.stdin], [], [], 0.12)
        if r:
            c = sys.stdin.read(1)
            key = c
            if c == '\x1b':                       # arrow escape seq
                seq = ''
                r2,_,_ = select.select([sys.stdin], [], [], 0.02)
                if r2: seq = sys.stdin.read(2)
                if   seq == '[A': key = 'w'       # up
                elif seq == '[B': key = 's'       # down
                else: key = 'q'                   # bare Esc = quit
            if key in ('q', '\x03'):
                break
            elif key in ('w', '+', '='):
                if state != 't': tele(); state = 't'
                last = time.time()
            elif key in ('s', '-', '_'):
                if state != 'w': wide(); state = 'w'
                last = time.time()
            elif key == '[':
                stop(); state = None; gowide(); time.sleep(0.1); status("-> wide")
            elif key == ',':
                speed = max(0, speed-1); status("speed down")
            elif key == '.':
                speed = min(7, speed+1); status("speed up")
        else:
            if state and time.time()-last > 0.14:
                stop(); state = None; status()
finally:
    stop()
    termios.tcsetattr(fd, termios.TCSADRAIN, old)
    s.close()
    print("\nzoom control exited.")
