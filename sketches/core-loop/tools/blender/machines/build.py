"""Writes the crew machines into assets/models.

  blender -b -P build.py -- [chaser lobber ...]
"""
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit
import world_one

want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
for kind in want or world_one.ALL:
    for kit.COARSE in (False, True):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        machine = world_one.ALL[kind]()
        if kit.COARSE:
            machine.export_far()
        else:
            machine.export_near()
            bpy.ops.wm.read_factory_settings(use_empty=True)
            machine.export_parts()
