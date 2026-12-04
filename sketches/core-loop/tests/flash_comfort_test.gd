extends SceneTree
# fast-lane sources: res://src/presentation/display.gd

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Pod := preload("res://src/combat/splitter_pod.gd")
const AbilityBar := preload("res://src/ui/ability_bar.gd")
const AimReticle := preload("res://src/ui/aim_reticle.gd")
const GapNet := preload("res://src/combat/gap_net.gd")
const Comfort := preload("res://src/core/comfort.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("flash_comfort_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _sim(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


# Upward crossings of the series through its midpoint.
static func _cycles(series: Array) -> int:
	var lo: float = series.min()
	var hi: float = series.max()
	var mid := (lo + hi) * 0.5
	var n := 0
	for i in range(1, series.size()):
		if series[i - 1] < mid and series[i] >= mid:
			n += 1
	return n


func _run() -> void:
	FlashGuard.on = false
	# --- The runtime part ---------------------------------------------------------------
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(2)
	await _sim(0.5)
	var combat = _game.combat

	# The splitter pod's seam blink: burn held at ~1 by a huge warn_seconds, a second of fuse sampled.
	var spawn: Vector3 = _game.ctx.terrain.spawn_point(1)
	var pod = combat.spawn_enemy("splitter_pod", _game.ctx.terrain.drop_point(spawn.x + 6.0, spawn.z, 1.0))
	pod.set_physics_process(false)
	pod.warn_seconds = 1000.0
	pod.phase = Pod.Phase.WARN
	var rest: float = pod._glow.emission_energy_multiplier
	var off := []
	var on := []
	for state in [false, true]:
		FlashGuard.on = state
		var series := []
		for i in 480:
			pod._t = 999.0 + i / 480.0
			pod._pose()
			series.append(pod._glow.emission_energy_multiplier)
		(on if state else off).assign(series)
	FlashGuard.on = false
	_t.check("04 off: the pod blinks faster than 3 Hz (%d cycles in a second)" % _cycles(off), _cycles(off) >= 9)
	_t.check("05 on: the pod blinks at 3 Hz or slower (%d cycles)" % _cycles(on), _cycles(on) <= 3)
	_t.check("05b on: the pod's seam spike is smaller than off", (on.max() - on.min()) < (off.max() - off.min()) * 0.5 and on.max() < off.max(),
		"%s vs %s" % [on.max(), off.max()])
	_t.check("05c the pod rested at a real glow", rest > 0.0)

	# The gap net's crackle: a live net held mid wind-up, sampled over a second of clock.
	var gap = combat.spawn_enemy("gap_net", _game.ctx.terrain.drop_point(spawn.x + 10.0, spawn.z, 1.0))
	await _sim(0.2)
	gap.set_physics_process(false)
	gap.warn_seconds = 1000.0
	gap.phase = GapNet.Phase.WARN
	var gap_mats := {false: [], true: []}
	for state in [false, true]:
		FlashGuard.on = state
		for i in 480:
			gap._t = 900.0 + i / 480.0
			gap._pose()
			for net in gap.nets:
				if net["live"] and is_instance_valid(net["mesh"]) and net["mesh"].get_child_count() > 0:
					gap_mats[state].append(1.0 if (net["mesh"].get_child(0) as MeshInstance3D).material_override == gap._mat_live else 0.0)
					break
	FlashGuard.on = false
	_t.check("06b the gap net has a live net to sample", gap_mats[false].size() == 480, str(gap_mats[false].size()))
	_t.check("06c off: the crackle strobes faster than 3 Hz (%d cycles)" % _cycles(gap_mats[false]), _cycles(gap_mats[false]) >= 9)
	_t.check("06d on: the crackle beats at 3 Hz or slower (%d cycles)" % _cycles(gap_mats[true]), _cycles(gap_mats[true]) <= 3)
	Comfort.reduced_motion = true
	var still := true
	for i in 20:
		gap._t = 999.0 + i * 0.013
		gap._pose()
		for net in gap.nets:
			if net["live"] and is_instance_valid(net["mesh"]) and not (net["mesh"].global_position as Vector3).is_equal_approx(net["origin"]):
				still = false
	Comfort.reduced_motion = false
	_t.check("06e Reduced motion: the net holds still through the wind-up", still)

	# The Kest fuse: loaded and not ready, so it blinks; sampled over a second of clock.
	var ult = combat.ultimate
	ult.set_physics_process(false)
	_t.check("06 the ultimate is the Kest kit", ult.has_method("kest_cage_state"))
	combat._line_load = {"id": "probe", "left": 999.0}
	var fuse := {false: [], true: []}
	for state in [false, true]:
		FlashGuard.on = state
		for i in 16:
			ult._clock = i * 0.0625
			fuse[state].append(float(ult.kest_cage_state()["fuse_glow"]))
	FlashGuard.on = false
	_t.check("07 off: the fuse blinks between 0 and 1", fuse[false].has(0.0) and fuse[false].has(1.0), str(fuse[false]))
	_t.check("08 on: the fuse holds steady at 1", fuse[true].all(func(v): return v == 1.0), str(fuse[true]))

	# The two UI shakes follow Reduced motion, and the refusal flash follows Reduce flashes.
	var bar := AbilityBar.new()
	bar.refuse("line")
	bar._clock = 0.01
	var reticle := AimReticle.new()
	reticle._shake_left = 0.2
	reticle._shake_clock = 0.01
	Comfort.reduced_motion = false
	_t.check("09 off: a refusal and a dry fire shake", bar.shake_offset("line") != Vector2.ZERO and reticle.shake_offset() != Vector2.ZERO)
	Comfort.reduced_motion = true
	_t.check("10 Reduced motion: neither shakes", bar.shake_offset("line") == Vector2.ZERO and reticle.shake_offset() == Vector2.ZERO)
	Comfort.reduced_motion = false
	var full_alpha := bar.flash_color("line").a
	FlashGuard.on = true
	var dim_alpha := bar.flash_color("line").a
	FlashGuard.on = false
	_t.check("11 Reduce flashes: the refusal wash keeps INFO_SHARE of its alpha", full_alpha > 0.0 and is_equal_approx(dim_alpha, full_alpha * FlashGuard.INFO_SHARE),
		"%s -> %s" % [full_alpha, dim_alpha])
	_t.check("12 Display.set_reduced_motion stills both", _set_reaches_ui(bar, reticle))
	_t.check("12b Display.set_reduced_motion sets the one owner, Comfort", _set_reaches_owner())
	bar.free()
	reticle.free()
	quit(_t.verdict())


func _set_reaches_ui(bar, reticle) -> bool:
	var saved: bool = Comfort.reduced_motion
	_game.display.set_reduced_motion(true)
	var still: bool = bar.shake_offset("line") == Vector2.ZERO and reticle.shake_offset() == Vector2.ZERO
	_game.display.set_reduced_motion(saved)
	return still and not Comfort.reduced_motion and bar.shake_offset("line") != Vector2.ZERO and reticle.shake_offset() != Vector2.ZERO


func _set_reaches_owner() -> bool:
	_game.display.set_reduced_motion(true)
	var on: bool = Comfort.reduced_motion and Comfort.motion_scale() == 0.0
	_game.display.set_reduced_motion(false)
	return on and not Comfort.reduced_motion and Comfort.motion_scale() == 1.0
