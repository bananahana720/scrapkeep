"""The warning lamp of Cable Tender No. 7: a round lamp on four legs of pipe over its spool.

blender -b --factory-startup --python-exit-code 1 -P tender_lamp.py
Its origin is the tender's own (cable_tender.py). The lamp itself is lamp.py.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lamp  # puts the machine kit on the path
import kit

# The foot of its glass, clear of the spool, which turns up to 2.77 m.
FOOT = 3.30
# The legs are strapped to the outer faces of the four struts of the frame, clear of the discs of the spool, of the hatch and
# of the balls of the governor.
OUT, ALONG = 1.86, 1.15
machine, p = lamp.start("tender_lamp")

for s in (-1, 1):
    for e in (-1, 1):
        x, y = s * OUT, e * ALONG
        p.tube([(x, y, -1.50), (x, y, 2.40), (s * 1.70, e * 1.06, 2.62), (s * 0.62, e * 0.42, 3.02), (s * 0.24, e * 0.16, 3.10)], 0.055, 5, "steel", steps=2)
        for z, inner, outer in ((-1.10, 0.80, 1.24), (-1.38, 0.88, 1.32)):
            kit.COARSE = True
            p.beam((s * 1.84, e * inner, z), (s * 1.84, e * outer, z), 0.15, 0.09, "cast")
            kit.COARSE = False
        p.disc((x, y, 0.95), (0, 0, 1), 0.075, 0.09, 8, "brass", ch=0.0)
    p.beam((s * OUT, -ALONG, 2.20), (s * OUT, ALONG, 2.20), 0.05, 0.05, "steel")

lamp.head(p, (0, 0), FOOT)
# Its cable runs down one leg.
p.tube([(-0.20, 0.10, 3.07), (-0.66, 0.36, 2.92), (-1.66, 1.00, 2.54), (-1.80, 1.09, 2.36), (-1.80, 1.09, -1.00)], 0.024, 5, "rubber", steps=2)

lamp.export(machine, "tender_lamp")
