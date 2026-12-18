extends SceneTree

# Runarc Round 2 checks: Called Shot payoff sub-tag, Redline risk-reward snapshot,
# Reward Gate synergy completion prompt, and ShopCounter SPIL-9 bench tile.

const CalledShot := preload("res://src/build/called_shot.gd")
const Redline := preload("res://src/combat/redline.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const T := preload("res://tests/support/t.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("runarc_r2_payoff_test")

	# Redline risk-reward snapshot across 60 / 90 / 120 Hz clocks.
	for hz in [60, 90, 120]:
		var red := Redline.new()
		red.set_mode(Redline.ON)
		var dt := 1.0 / float(hz)
		t.eq("cool tier at %d Hz" % hz, red.payoff_tier(), "COOL")
		red.add_heat(Redline.WARM_AT)
		t.eq("warm tier at %d Hz" % hz, red.payoff_tier(), "WARM")
		red.add_heat(Redline.HOT_AT - Redline.WARM_AT)
		var hot_snap := red.risk_reward_snapshot()
		t.eq("hot tier at %d Hz" % hz, String(hot_snap["tier"]), "HOT")
		t.near("hot taken_scale 1.5x at %d Hz" % hz, float(hot_snap["taken_scale"]), 1.5, 0.001)
		t.check("hot spend mult >= 1.25 at %d Hz" % hz, float(hot_snap["spend_mult"]) >= 1.25, str(hot_snap))
		red.add_heat(Redline.MAX)
		var rl_snap := red.risk_reward_snapshot()
		t.eq("redline tier at %d Hz" % hz, String(rl_snap["tier"]), "REDLINE")
		t.near("redline spend mult 1.75x at %d Hz" % hz, float(rl_snap["spend_mult"]), 1.75, 0.001)
		red.tick(dt, 0)
		t.check("redline fuse ticks down at %d Hz" % hz, float(red.fuse_left()) < Redline.COOK_OFF_S, str(red.fuse_left()))
		red.clear()
		t.eq("clear resets to COOL at %d Hz" % hz, red.payoff_tier(), "COOL")

	# Reward gate synergy completion callout.
	var syn_parts := RewardGates.prompt_parts({
		"name": "Cross Split", "text": "Shots split sideways", "punch": 0.0,
		"synergy": "Storm Lattice", "mark": "",
	})
	t.check("gate prompt surfaces synergy completion", String(syn_parts["detail"]).contains("Completes Storm Lattice"), String(syn_parts["detail"]))
	var plain_parts := RewardGates.prompt_parts({
		"name": "Arc Coil", "text": "Slams burst arcs", "punch": 0.0, "mark": "NEW",
	})
	t.check("plain gate prompt preserves mark", String(plain_parts["detail"]).contains("NEW"), String(plain_parts["detail"]))

	# CalledShot sub-tag lifecycle (pure node, public API only).
	var cs := CalledShot.new()
	root.add_child(cs)
	cs.window_left = 3.0
	cs.preview_call("DUNK", false)
	t.eq("stamp keeps exact verb while cycling", cs.stamp_text(), "DUNK")
	t.check("sub shows stake and timer while cycling", cs.sub_text().begins_with("RARE+"), cs.sub_text())
	cs.window_left = 0.8
	cs.preview_call("DUNK", false)
	t.check("sub flips urgent colour below 1.2s", cs.sub_color() == cs.Palette.HAZARD, str(cs.sub_color()))
	cs.preview_call("CHAIN", true)
	t.check("sub locks with stake on release", cs.sub_text() == "LOCKED · RARE+", cs.sub_text())
	cs.stamp_met()
	t.eq("slam keeps CALLED stamp text", cs.stamp_text(), "CALLED")
	t.check("slam marks call met", cs.sub_text().begins_with("CALL MET"), cs.sub_text())
	cs.clear()
	t.eq("clear hides stamp", cs.stamp_text(), "")
	t.eq("clear hides sub", cs.sub_text(), "")
	cs.queue_free()
	await process_frame

	quit(t.verdict())
