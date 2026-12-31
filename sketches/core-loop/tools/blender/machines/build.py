"""Writes the crew machines into assets/models.

  blender -b -P build.py -- [chaser lobber ...]
"""
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit
import big_drum
import five_stamp
import tail_loader
import pourer
import powder_car
import toller
import world_one
import world_two

ALL = {**world_one.ALL, **world_two.ALL, **tail_loader.ALL, **toller.ALL, **pourer.ALL, **powder_car.ALL, **big_drum.ALL, **five_stamp.ALL}
want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
for kind in want or ALL:
    for kit.COARSE in (False, True):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        machine = ALL[kind]()
        if kit.COARSE:
            machine.export_far()
        else:
            machine.export_near()
            bpy.ops.wm.read_factory_settings(use_empty=True)
            machine.export_parts()
