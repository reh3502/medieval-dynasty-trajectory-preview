#!/usr/bin/env python3
"""Deterministic textures for the world line and outline drawn without the paks.

U fades in over the first three quarters; across V the strip is most opaque
in the middle and fades to nothing at the edges. The line copies the
thread material's look: amber edges and an ivory core.
"""
import struct,zlib
from pathlib import Path
root=Path(__file__).resolve().parents[1]/'mod/TrajectoryPreview/Textures'
def smooth(t):
    t=max(0,min(1,t));return t*t*(3-2*t)
def step(lo,hi,x): return smooth((x-lo)/(hi-lo))
# Most opaque along the centre line, fading out to clear at both edges.
def glow(across): return (1-step(0.0,1.0,across))**1.5
def srgb(c): return round(255*max(0,min(1,c))**(1/2.2))
def chunk(kind,data):
    return struct.pack('>I',len(data))+kind+data+struct.pack('>I',zlib.crc32(kind+data)&0xffffffff)
AMBER,IVORY=(0.82,0.58,0.26),(1.0,0.91,0.72)
def arc(across):
    core=1-step(0.0,0.5,across)
    tint=[srgb(a+(b-a)*core*0.8) for a,b in zip(AMBER,IVORY)]
    return tint,0.8*glow(across)
def box(across):
    return [round(255*c) for c in (1.0,0.52,0.08)],0.8*glow(across)
for name,style in [('world-arc',arc),('world-box',box)]:
    rows=[]
    for y in range(64):
        tint,edge=style(abs(2*y/63-1))
        row=bytearray([0])
        for x in range(128):
            row.extend([*tint,round(255*edge*smooth((x/127)/0.75))])
        rows.append(row)
    data=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',128,64,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(b''.join(rows),9))+chunk(b'IEND',b'')
    (root/(name+'.png')).write_bytes(data)
