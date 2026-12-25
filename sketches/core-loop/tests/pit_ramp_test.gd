# smoke: timeout=300s fixed-fps=90 (the real Pit, the real ball, headless)
extends SceneTree

# Rolls the ball onto the foot of each of the hoist's ramps and counts how many it keeps: free and with forward held, straight and
# askew, down the middle and near an edge. Nothing steers a ball here and nothing holds it. A ball that runs out of
# speed and rolls back down inside the ramp was kept. One that leaves over a side was not.
# Then it rolls the ball from the shaft at the inner lip of each skip, over its whole width: none may be thrown back.
# `ramp0` or `ramp1` after `--` rolls onto that one alone, `lip` rolls at the lips alone. `lip hz=60` runs that on another clock.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")

const SPEEDS := [10.0, 18.0, 25.0]
# Metres beside the middle where it crosses the foot, and degrees askew.
const WAYS := [[0.0, 0.0], [-11.0, 0.0], [11.0, 0.0], [0.0, -15.0], [0.0, 15.0]]
const BEFORE_FOOT := 8.0
const MOST_SECONDS := 7.0
# Of the 15 rolls of a kind onto one ramp, at least this many stay on. A ramp that is flat at its foot kept 9 and 3.
const KEPT := {"free": 11, "driven": 13}
# Metres beside the middle where it meets the lip, and speeds. The ball starts this far out from the shaft.
const LIP_WAYS := [-7.0, -4.0, 0.0, 4.0, 7.0]
const LIP_SPEEDS := [8.0, 22.0]
const LIP_FROM := 16.0
const LIP_SECONDS := 2.5

var t := T.new("pit_ramp_test")
var game
var player


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("hz="):
			Engine.physics_ticks_per_second = int(arg.trim_prefix("hz="))
	seed(1)
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(3, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(3):
			break
	game.run.set_max_hp(99999.0)
	var warden = game.flow.warden
	var rig = warden.mount_driver.pit.rig if is_instance_valid(warden) and warden.mount_driver != null else null
	if rig != null:
		warden.mount_driver.pit.begin_with_cage(warden, false)
	if t.check("the Pit stands its hoist", rig != null):
		for ramp in rig.bearings.size():
			if T.plays("ramp%d" % ramp):
				for kind: String in KEPT:
					await _table(rig, ramp, kind)
		if T.plays("lip"):
			for ramp in rig.bearings.size():
				await _lip(rig, ramp)
	quit(t.verdict())


func _lip(rig, ramp: int) -> void:
	var out: Vector3 = rig.bearings[ramp]
	var side := out.cross(Vector3.UP)
	var thrown := []
	player.source.hold = {"move": Vector2(0, 1)}
	for speed: float in LIP_SPEEDS:
		for beside: float in LIP_WAYS:
			var from: Vector3 = rig.global_position + out * LIP_FROM + side * beside
			from.y = rig.ground.height(from.x, from.z) + 1.05
			player.reset_to(from, out * speed)
			var least := INF
			var far := 0.0
			for i in roundi(LIP_SECONDS * Engine.physics_ticks_per_second):
				game.camera.snap(out)
				await physics_frame
				far = maxf(far, (player.shown_position() - rig.global_position).dot(out))
				least = minf(least, player.state.velocity.dot(out))
				if far > Rig.BAIL_R:
					break
			if least < 0.0 or far <= Rig.BAIL_R:
				thrown.append("%.0f m/s %+.0f m: %.1f m/s, %.0f m out" % [speed, beside, least, far])
	t.eq("skip %d lets a ball from the shaft on over its whole width" % ramp, thrown, [])


func _table(rig, ramp: int, kind: String) -> void:
	var lost := []
	var tally := {"up": 0, "back": 0, "off": 0}
	for speed: float in SPEEDS:
		for way: Array in WAYS:
			var end: Array = await _roll(rig, ramp, kind == "driven", speed, way[0], way[1])
			tally[end[0]] += 1
			if end[0] == "off":
				lost.append("%.0f m/s %+.0f m %+.0f deg: over the side %.0f m out" % [speed, way[0], way[1], end[1]])
	print("RAMP %d %s: %s; %s" % [ramp, kind, tally, "; ".join(PackedStringArray(lost))])
	var kept: int = tally["up"] + tally["back"]
	t.check("ramp %d keeps a ball that rolls on %s" % [ramp, kind], kept >= KEPT[kind], "%d of %d, %d reach the skip" % [kept, SPEEDS.size() * WAYS.size(), tally["up"]])


func _roll(rig, ramp: int, driven: bool, speed: float, beside: float, askew: float) -> Array:
	var out: Vector3 = rig.bearings[ramp]
	var side := out.cross(Vector3.UP)
	var heading := (-out).rotated(Vector3.UP, deg_to_rad(askew))
	var from: Vector3 = rig.global_position + out * Rig.FOOT + side * beside - heading * BEFORE_FOOT
	from.y = game.ctx.terrain.height(from.x, from.z) + 1.05
	player.source.hold = {}
	player.reset_to(from, heading * speed)
	game.camera.snap(heading)
	var hz := Engine.physics_ticks_per_second
	var on := false
	var r := Rig.FOOT
	for i in roundi(MOST_SECONDS * hz):
		player.source.hold = {"move": Vector2(0, 1)} if driven else {}
		game.camera.snap(heading)
		await physics_frame
		var local: Vector3 = player.shown_position() - rig.global_position
		r = local.dot(out)
		on = on or r < Rig.FOOT - 1.0
		if not on:
			continue
		if r <= Rig.CREST:
			return ["up", r]
		if r > Rig.FOOT:
			return ["back", r]
		if absf(local.dot(side)) > Rig.half_width(r):
			return ["off", r]
	return ["back", r]
