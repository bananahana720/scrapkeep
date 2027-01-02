# smoke: solo fixed-fps=60 timeout=360s
# slow: a ball rides three parks from the start to the Warden
# guards: src/core/park_first.gd leading _follow _take _let_go _cost
# guards: src/world/park_lead.gd leading offers _pass_stops _behind_rock _on_road _nearest_road
# guards: src/core/flow.gd goal_stop
# PLANT --plant-looks-back -> [park_sinkhole 11: every place the lamp shows lies before the ball]
extends "res://tests/goal_line_test.gd"
# The last three parks: this file's share of goal_line_test.gd, see SHARES there.
