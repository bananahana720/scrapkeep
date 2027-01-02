# smoke: solo timeout=1800s fixed-fps=90
# guards: src/core/flow.gd physics_step
# slow: every ride is a game of its own, a shared game would hide what the last ride left behind
extends "res://tests/way_out_test.gd"
# The places that are only won and left two times in one game: this file's share of way_out_test.gd, see SHARES there.
