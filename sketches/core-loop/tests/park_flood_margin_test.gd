extends SceneTree

const Director := preload("res://src/world/event_director.gd")
const T := preload("res://tests/support/t.gd")

# W1-162 (PF-3): a ball parked 6 m outside a flood footprint (inside hold_clear_m) holds
# ANNOUNCED landing safely, caps LIVE rise hold at PARK_FLOOD_HOLD_CAP_S, and never blocks
# flood end past live_s, while NeverEndsUnderBall (0.0 m footprint) remains strict.

const DT := 0.05
const FAR := Vector3(1000.0, 1.0, 1000.0)
const MARGIN_BALL := Vector3(16.0, 1.0, 0.0)
const NEAR_MARGIN_BALL := Vector3(11.0, 1.0, 0.0)
const FOOTPRINT_BALL := Vector3(0.0, 1.0, 0.0)

class Map:
	extends RefCounted
	var park := {}

var _t := T.new("park_flood_margin_test")


func _initialize() -> void:
	_run()
	quit(_t.verdict())


func _make_director(live_s := 6.0, fill_s := 4.0) -> Director:
	var map := Map.new()
	var row := {
		"id": "margin_flood", "kind": "flood_fill", "family": "natural", "site": "site",
		"trigger": {"on": "clock_tier", "value": 1}, "weight": 1.0,
		"telegraph": {"lead_s": 5.0, "form": "flood_rising", "on_bar": false},
		"live_s": live_s, "effect": {"depth_m": 1.2, "fill_s": fill_s, "material": "water"},
		"route_change": {"closes": [], "opens": []}, "hold_clear_m": 12.0,
		"cooldown_s": 2.0, "once": true, "music_cue": {"telegraph": "riser_natural", "land": "drop_natural"},
	}
	map.park = {
		"map": "fixture", "event_rows": [row], "weather_rows": [],
		"park_rows": [{"id": "site", "at": [0, 0], "y": 0.0, "size": [20, 2, 20], "yaw_deg": 0}],
		"routes": [{"id": "main", "from": "drop_in", "to": "landmark", "via": []}],
	}
	return Director.new(814, {}, map, 14.0, func(_x, _z): return 0.0)


func _step(d: Director, ball: Vector3) -> Array:
	return d.advance(DT, ball, Vector3.ZERO, {"clock_tier": 4, "grounded": true, "bar_s": 1.4, "bar_origin_s": 0.0})


func _run() -> void:
	# 1. Ball 6 m outside footprint holds ANNOUNCED landing safely, then rises & ends while parked 6 m out.
	var d := _make_director(6.0, 4.0)
	var rise := {"steps": 0, "max": 0.0}
	d.register_family("natural", func(action, _r, ctx):
		if action == "step":
			rise.steps = int(rise.steps) + 1
			rise.max = maxf(float(rise.max), float(ctx.rise_s)))
	var started_early := false
	for _i in 160:
		for f in _step(d, MARGIN_BALL):
			if f.kind == "started":
				started_early = true
	_t.check("W1-162: ball 6 m outside footprint holds ANNOUNCED landing", not started_early)

	var landed_at := -1.0
	var ended_at := -1.0
	var rise_at_1s := -1.0
	for _i in 400:
		var ball := FAR if landed_at < 0.0 else MARGIN_BALL
		for f in _step(d, ball):
			if f.kind == "started" and landed_at < 0.0:
				landed_at = float(f.time_s)
			elif f.kind == "ended":
				ended_at = float(f.time_s)
		if landed_at >= 0.0 and rise_at_1s < 0.0 and float(d.park_states()[0].live_elapsed_s) >= 1.0 - 0.001:
			rise_at_1s = float(d.park_states()[0].rise_s)
	var state: Dictionary = d.park_states()[0]
	_t.check("W1-162: flood landed once clear and finished rising with ball 6 m out",
		landed_at >= 0.0 and int(rise.steps) > 0 and rise_at_1s > 0.0 and float(state.rise_s) >= 4.0 - 0.05 and float(rise.max) >= 3.9 and is_zero_approx(float(state.waited_s)),
		"landed=%.2f rise_1s=%.2f rise_steps=%d max_rise=%.2f rise_s=%.2f waited=%.2f" % [landed_at, rise_at_1s, int(rise.steps), float(rise.max), float(state.rise_s), float(state.waited_s)])
	_t.check("W1-162: flood ended at live_s without stalling for ball 6 m outside footprint",
		ended_at >= 0.0 and ended_at - landed_at <= 6.0 + 0.15,
		"landed=%.2f ended=%.2f" % [landed_at, ended_at])

	# 2. Ball inside footprint (0.0 m margin) still holds ending (NeverEndsUnderBall).
	var d2 := _make_director(6.0, 4.0)
	var landed2 := -1.0
	var ended_under := false
	var ended_after := false
	for i in 400:
		var ball := FAR if landed2 < 0.0 or i >= 320 else FOOTPRINT_BALL
		if i >= 320:
			ball = MARGIN_BALL
		for f in _step(d2, ball):
			if f.kind == "started" and landed2 < 0.0:
				landed2 = float(f.time_s)
			elif f.kind == "ended":
				if i < 320:
					ended_under = true
				else:
					ended_after = true
	_t.check("W1-162: NeverEndsUnderBall holds inside 0 m footprint and ends once outside footprint",
		landed2 >= 0.0 and not ended_under and ended_after,
		"landed2=%.2f under=%s after=%s" % [landed2, ended_under, ended_after])

	# 3. Ball parked 1.0 m outside footprint on live_s=5.0/fill_s=4.0 does not stall rise or block end.
	var d3 := _make_director(5.0, 4.0)
	var landed3 := -1.0
	var ended3 := -1.0
	var rise3_1s := -1.0
	for _i in 400:
		var ball := FAR if landed3 < 0.0 else NEAR_MARGIN_BALL
		for f in _step(d3, ball):
			if f.kind == "started" and landed3 < 0.0:
				landed3 = float(f.time_s)
			elif f.kind == "ended":
				ended3 = float(f.time_s)
		if landed3 >= 0.0 and rise3_1s < 0.0 and float(d3.park_states()[0].live_elapsed_s) >= 1.0 - 0.001:
			rise3_1s = float(d3.park_states()[0].rise_s)
	var state3: Dictionary = d3.park_states()[0]
	_t.check("W1-162: ball 1 m outside footprint on live_s=5.0/fill_s=4.0 finishes rise with zero waited_s",
		landed3 >= 0.0 and rise3_1s > 0.0 and is_zero_approx(float(state3.waited_s)) and float(state3.rise_s) >= 4.0 - 0.05 and ended3 >= 0.0 and ended3 - landed3 <= 5.0 + 0.15,
		"landed=%.2f rise_1s=%.2f rise_s=%.2f waited=%.2f ended=%.2f" % [landed3, rise3_1s, float(state3.rise_s), float(state3.waited_s), ended3])

	# 4. Ball parked outside footprint for 2.5 s still receives full 2.0 s NeverRisesUnderBall hold upon entry.
	var d4 := _make_director(8.0, 6.0)
	var landed4 := -1.0
	for _i in 400:
		for f in _step(d4, FAR):
			if f.kind == "started" and landed4 < 0.0:
				landed4 = float(f.time_s)
		if landed4 >= 0.0:
			break
	for _i in 50:
		_step(d4, MARGIN_BALL)
	var state4: Dictionary = d4.park_states()[0]
	var waited_outside := float(state4.waited_s)
	var rise_at_entry := float(state4.rise_s)
	for _i in 40:
		_step(d4, FOOTPRINT_BALL)
	var rise_after_hold := float(state4.rise_s)
	var waited_after_hold := float(state4.waited_s)
	_step(d4, FOOTPRINT_BALL)
	var rise_after_cap := float(state4.rise_s)
	_t.check("W1-162: deferred footprint entry after 2.5 s outside still gets full 2.0 s NeverRisesUnderBall hold",
		landed4 >= 0.0 and is_zero_approx(waited_outside) and rise_at_entry >= 2.45 and is_equal_approx(rise_after_hold, rise_at_entry) and waited_after_hold >= Director.PARK_FLOOD_HOLD_CAP_S - 0.001 and rise_after_cap > rise_after_hold,
		"waited_out=%.2f rise_entry=%.2f rise_hold=%.2f waited_hold=%.2f rise_cap=%.2f" % [waited_outside, rise_at_entry, rise_after_hold, waited_after_hold, rise_after_cap])
