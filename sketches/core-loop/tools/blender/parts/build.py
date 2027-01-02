"""Writes the shapes of the parts into assets/models/part_shapes, one file each, named as the part.

  blender -b -P build.py -- [long_barrel cache_key ...]
"""
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import guns
import moves
import rules
import things
from shape import Shape

ALL = {make.__name__: make for make in guns.ALL + moves.ALL + things.ALL + rules.ALL}
want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
for name in want or ALL:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    shape = Shape(name)
    ALL[name](shape)
    shape.write()
