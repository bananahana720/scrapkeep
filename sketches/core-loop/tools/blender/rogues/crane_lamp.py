"""The warning lamp of Gate Crane No. 14: a round lamp on a hoop over its mast.

blender -b --factory-startup --python-exit-code 1 -P crane_lamp.py
Its origin is the crane's own (gate_crane.py). The lamp itself is lamp.py.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lamp

# The axis of the lamp, over the mast, and the foot of its glass: the ball looks up at it past the plate on the crane's crown.
AXIS_Y, FOOT = -0.40, 4.72
machine, p = lamp.start("crane_lamp")

# Two hoops of pipe, from the sides of the counterweight out round the governor and the crown plate, and in again under the lamp.
for y in (-0.70, -0.10):
    for s in (-1, 1):
        p.tube([(s * 0.42, y, 2.93), (s * 0.98, y, 2.97), (s * 1.09, y, 3.12), (s * 1.09, y, 4.20), (s * 1.00, y, 4.36), (s * 0.26, y, 4.54)], 0.055, 8, "steel", steps=2)
        p.disc((s * 0.475, y, 2.93), (1, 0, 0), 0.12, 0.05, 10, "cast")
        p.disc((s * 1.09, y, 3.55), (0, 0, 1), 0.075, 0.09, 10, "brass")
for s in (-1, 1):
    p.beam((s * 1.09, -0.70, 3.95), (s * 1.09, -0.10, 3.95), 0.05, 0.05, "steel")

lamp.head(p, (0, AXIS_Y), FOOT)
# Its cable runs down one leg.
p.tube([(0.20, AXIS_Y, 4.49), (0.62, -0.62, 4.40), (1.01, -0.62, 4.30), (1.02, -0.62, 3.20), (0.50, -0.56, 2.98)], 0.024, 6, "rubber", steps=3)

lamp.export(machine, "crane_lamp")
