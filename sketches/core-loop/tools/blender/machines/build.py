"""Writes the crew machines into assets/models.

  blender -b -P build.py -- [chaser lobber ...]
  blender -b -P build.py -- tables     only the .json of each machine, and what stands apart from them
"""
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit
import world_one
import world_three
import world_two

ALL = {**world_one.ALL, **world_two.ALL, **world_three.ALL}
want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def fresh():
    bpy.ops.wm.read_factory_settings(use_empty=True)


if want != ["tables"]:
    for kind in want or ALL:
        for kit.COARSE in (False, True):
            fresh()
            machine = ALL[kind]()
            if kit.COARSE:
                machine.export_far()
            else:
                machine.export_near()
                fresh()
                machine.export_parts()

kit.COARSE = False
fresh()
built = [make() for make in ALL.values()]
for machine in built:
    if machine.seat:
        machine.export_table()
kit.export_loose("crest_brackets", [machine.bracket for machine in built if machine.bracket])
fresh()
kit.export_loose("ballast_stake", world_three.ballast_stake().parts.values())
