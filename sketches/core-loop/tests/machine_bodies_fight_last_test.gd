extends "res://tests/machine_bodies_test.gd"  # old map: a machine is compared with itself in another body, on the same ground
# smoke: solo timeout=400s fixed-fps=60
# slow: ten seconds of fight for each of its machines, once in its own body and once in the one it replaced
# guards: src/combat/dispatcher.gd _build_tool
# guards: src/combat/lobber.gd _step_attack proxy_transform setup
# guards: src/combat/horde_skin.gd capture
# guards: src/combat/gap_net.gd _build_tool _work_mast
# guards: src/presentation/machine_body.gd built

# The third part of the fights of machine_bodies_test.gd: SHARES there says which machines.
