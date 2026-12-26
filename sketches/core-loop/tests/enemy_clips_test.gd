extends SceneTree
# PLANT --plant-doubled-windup -> [seated clip enemy skips double WindupPoses transform]

const MachineBody := preload("res://src/presentation/machine_body.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")
const WindupRows := preload("res://src/presentation/windup_rows.gd")
const T := preload("res://tests/support/t.gd")

# The field crew's baked clips (field_motion.py, specials_field_motion.py, dig_field_motion.py,
# highdraft_field_motion.py, procedural_clips_motion.py, enemy_clips.gd): all 39 kinds have six
# clips, wind-up and attack match TelegraphRecord within one 30 fps frame across 60/90/120 Hz,
# windup is sampled by attack progress, joints wrap parts cleanly, death plays its clip then
# scatters, and headless runs seat nothing by default.

const KINDS := ["chaser", "lobber", "mag_trapper", "plated_brute", "winch_drone", "jolt_layer", "hooker", "ramp_flipper",
	"boom_tender", "netcaster", "bola_thrower", "swatter", "catch_trap", "deflector", "gyro_jammer"]
const W1_SPECIALS := ["dispatcher", "foreman", "linker", "miniboss", "reactor_relic", "splitter", "swarm_remnant", "vault"]
const W2_KINDS := ["burrower", "drill_crew", "lamp_swarm", "pit_jaw", "prop_crew"]
const W3_KINDS := ["line_cutter", "anchor_crew", "kite_drone", "ballast_heavy", "gap_net"]
const UPGRADED_KINDS := ["warden", "mind_hand", "splitter_pod", "rogue_crane", "rogue_skip", "rogue_tender"]
const SPILLWAY_RIGS := {
	"mag_trapper": "cart", "jolt_layer": "body", "hooker": "body", "ramp_flipper": "body",
	"boom_tender": "hull", "foreman": "body", "dispatcher": "body",
}
const TICK_RATES := [60.0, 90.0, 120.0]
const FRAME := 1.0 / 30.0
var _game
var _t := T.new("enemy_clips_test")


func _initialize() -> void:
	# The pack rat and the owl still stand behind the "machines off" switch. This is their test.
	MachineBody.enabled = false
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.ctx.rng.seed = 11
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	await _frames(3)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()


func _spawn(kind: String, x := -100.0):
	var enemy = _game.combat.spawn_enemy(kind, _game.ctx.terrain.drop_point(x, -90.0, 1.6))
	enemy.hp = 100000.0
	return enemy


func _headless_default() -> void:
	var enemy = _spawn("chaser")
	await _frames(2)
	_t.check("headless seats nothing", enemy.seated_clips() == null and enemy.find_child("EnemyClips", true, false) == null,
		"EnemyClips.headless false: no driver, no joints")
	enemy.free()


func _library() -> void:
	var all_kinds: Array = []
	all_kinds.append_array(KINDS)
	all_kinds.append_array(W1_SPECIALS)
	all_kinds.append_array(W2_KINDS)
	all_kinds.append_array(W3_KINDS)
	all_kinds.append_array(UPGRADED_KINDS)
	_t.eq("full clip registry covers all 39 kinds", all_kinds.size(), 39)
	for kind in all_kinds:
		_t.check("%s has baked clip GLB" % kind, EnemyClips.has_clips(kind), EnemyClips.path_for(kind))
		var lib := EnemyClips.library(kind)
		var names: Array = lib.get("anims", {}).keys()
		names.sort()
		var want: Array = EnemyClips.CLIPS.duplicate()
		want.sort()
		_t.check("%s six clips" % kind, names == want, "%s" % [names])
		var seamless := true
		for loop in ["idle", "move"]:
			var entry: Dictionary = lib.anims.get(loop, {})
			if entry.is_empty():
				seamless = false
				continue
			var anim: Animation = entry.anim
			for track in entry.tracks:
				var i: int = track[2]
				match int(track[1]):
					Animation.TYPE_POSITION_3D:
						seamless = seamless and anim.position_track_interpolate(i, 0.0).is_equal_approx(anim.position_track_interpolate(i, anim.length))
					Animation.TYPE_ROTATION_3D:
						seamless = seamless and anim.rotation_track_interpolate(i, 0.0).is_equal_approx(anim.rotation_track_interpolate(i, anim.length))
					Animation.TYPE_SCALE_3D:
						seamless = seamless and anim.scale_track_interpolate(i, 0.0).is_equal_approx(anim.scale_track_interpolate(i, anim.length))
		_t.check("%s idle and move loop without a seam" % kind, seamless)
		var cw := TelegraphRecord.clip_window(kind)
		var anims: Dictionary = lib.get("anims", {})
		var w_len := float(anims.get("windup", {}).get("length", -1.0))
		var a_len := float(anims.get("attack", {}).get("length", -1.0))
		var tick_ok := true
		for hz in TICK_RATES:
			var hz_f := float(hz)
			var qw := float(roundi(float(cw.windup) * hz_f)) / hz_f
			var qa := float(roundi(float(cw.attack) * hz_f)) / hz_f
			tick_ok = tick_ok and TelegraphRecord.within_one_frame(w_len, qw, hz_f) \
				and TelegraphRecord.within_one_frame(a_len, qa, hz_f)
		_t.check("%s clip timing matches TelegraphRecord across 60/90/120 Hz" % kind,
			tick_ok and w_len >= 0.0 and a_len >= 0.0,
			"w=%.4f (rec %.4f) a=%.4f (rec %.4f)" % [w_len, float(cw.windup), a_len, float(cw.attack)])


func _lead(kind: String, enemy) -> float:
	var spec: Dictionary = WindupRows.ROWS[kind]
	return float(WindupRows.row(kind, enemy, String(spec.attacks.keys()[0])).get("lead_seconds", 0.0))


# Seat, part names, windup length and progress sampling, per kind.
func _per_kind() -> void:
	for kind in KINDS:
		var enemy = _spawn(kind)
		var parts := []
		for bone in EnemyClips.ROWS[kind].parts:
			for part_path in EnemyClips.ROWS[kind].parts[bone]:
				parts.append(enemy.reaction_pivot.get_node_or_null(NodePath(part_path)))
		await _frames(2)
		var driver = enemy._clips
		_t.check("%s seated" % kind, driver != null, "driver under the pivot")
		if driver == null:
			enemy.free()
			continue
		var reachable := true
		for node in parts:
			reachable = reachable and node != null and is_instance_valid(node) and node.is_inside_tree() \
				and String(node.get_parent().name) == EnemyClips.JOINT_PREFIX + String(node.name)
		_t.check("%s parts keep their names under joints" % kind, reachable)
		var lead := _lead(kind, enemy)
		var length := float(driver.lib.anims.windup.length)
		_t.check("%s windup is its lead" % kind, absf(length - lead) <= FRAME + 0.0001, "clip %.4f s, lead %.4f s" % [length, lead])
		enemy.set_physics_process(false)
		var exact := true
		for progress in [0.0, 0.25, 0.5, 1.0]:
			enemy._atk = {"phase": "windup", "progress": progress, "tele": null}
			driver._physics_process(1.0 / 60.0)
			exact = exact and driver.clip == "windup" and absf(driver.clip_time - progress * length) < 0.0001
		_t.check("%s windup follows progress" % kind, exact, "clip time = progress x length at 0, 0.25, 0.5, 1")
		enemy._atk = {"phase": "strike", "progress": 1.0, "tele": null}
		driver._on_attack_phase({"phase": "strike"})
		for i in 90:
			driver._physics_process(1.0 / 60.0)
		var held: bool = driver.clip == "attack" and is_equal_approx(driver.clip_time, float(driver.lib.anims.attack.length))
		_t.check("%s long live phase holds the attack's last pose" % kind, held, "1.5 s into an open strike: %s at %.3f s" % [driver.clip, driver.clip_time])
		enemy._atk = {}
		driver._on_attack_phase({"phase": "strike"})
		driver._physics_process(1.0 / 60.0)
		var struck: bool = driver.clip == "attack" and is_zero_approx(driver.clip_time)
		for i in 60:
			driver._physics_process(1.0 / 60.0)
		_t.check("%s strike plays attack from frame 0, then idles" % kind, struck and driver.clip in ["idle", "move"], "now %s" % driver.clip)
		enemy.free()


# A real chaser lunge: every wind-up tick samples the lane's own progress and the strike tick
# shows attack frame 0; the code pose (the 42 degree rear-up) is untouched under the joint.
func _added_turn(driver, joint: Node3D, delta: float) -> Vector3:
	EnemyMotion.motion_scale = 0.0
	driver._physics_process(0.0)
	var authored := joint.basis.orthonormalized()
	EnemyMotion.motion_scale = 1.0
	driver._physics_process(delta)
	return (authored.inverse() * joint.basis.orthonormalized()).get_euler()


func _spillway_rigs() -> void:
	for kind in SPILLWAY_RIGS:
		var enemy = _spawn(kind)
		var parts: Dictionary = EnemyClips.ROWS[kind].parts
		var body := EnemyClips.resolve_part(enemy.reaction_pivot, parts[SPILLWAY_RIGS[kind]][0])
		await _frames(2)
		var driver = enemy.seated_clips()
		_t.check("%s articulated chassis" % kind, body != null and driver != null and not driver.is_procedural())
		if body == null or driver == null or driver.is_procedural():
			enemy.free()
			continue
		enemy.set_physics_process(false)
		var enamel := false
		for paint in enemy.owned_materials():
			if paint.rim_enabled and paint.rim > 0.5 and paint.metallic > 0.2 and paint.roughness < 0.4:
				enamel = true
		_t.check("%s enamel catches light independently of attack flash" % kind, enamel)
		var joint := body.get_parent() as Node3D
		var length := float(driver.lib.anims.attack.length)
		for rate in TICK_RATES:
			enemy.attack_phase.emit({"phase": "strike"})
			var delta := 1.0 / float(rate)
			var load_turn := _added_turn(driver, joint, delta)
			var kick := Vector3.ZERO
			var settle := Vector3.ZERO
			for tick in range(1, roundi(length * rate)):
				settle = _added_turn(driver, joint, delta)
				if tick == roundi(length * rate * 0.25):
					kick = settle
			_t.check("%s braces, recoils and settles at %d Hz" % [kind, rate],
				load_turn.length() > 0.1 and kick.dot(load_turn) < -0.5 * load_turn.length_squared() and settle.length() < 0.005,
				"load=%s kick=%s settle=%s" % [load_turn, kick, settle])
		enemy.set_windup_fact_progress(0.0)
		var start := _added_turn(driver, joint, 0.0)
		enemy.set_windup_fact_progress(0.9)
		var loaded := _added_turn(driver, joint, 0.0)
		_t.check("%s leans into the end of its actual warning" % kind, start.length() < 0.005 and loaded.length() > 0.1)
		enemy.free()


func _chaser_cycle() -> void:
	var enemy = _spawn("chaser")
	await _frames(2)
	var driver = enemy._clips
	var length := float(driver.lib.anims.windup.length)
	var matched := true
	var windup_ticks := 0
	var struck_at := -1
	var lunge_at := -1
	var braced := false
	enemy._begin_windup(Vector3.FORWARD)
	for i in 90:
		await physics_frame
		if enemy.state == enemy.State.WINDUP:
			var lane = enemy.telegraph()
			windup_ticks += 1
			matched = matched and driver.clip == "windup" and lane != null and absf(driver.clip_time - lane.progress * length) < 0.0001
		if enemy.state == enemy.State.LUNGE and lunge_at < 0:
			lunge_at = i
			struck_at = i if driver.clip == "attack" and driver.clip_time <= 1.0 / 60.0 + 0.0001 else -1
			var part: Dictionary = enemy._pose_parts["ChaserBody"]
			var relative: Transform3D = part.node.transform * (part.rest as Transform3D).affine_inverse()
			braced = absf(rad_to_deg(relative.basis.get_euler().x) - 42.0) < 0.01
	_t.check("chaser windup tracks the lane", matched and windup_ticks >= 30, "%d wind-up ticks, clip time = lane progress x %.3f s" % [windup_ticks, length])
	_t.check("chaser release frame", lunge_at >= 0 and struck_at == lunge_at and braced, "lunge tick %d, attack frame 0 on it %s, code rear-up kept %s" % [lunge_at, struck_at == lunge_at, braced])
	enemy.free()


# The bola thrower's reticle is held open all wind-up (its telegraph progress stays 0); its body's
# wind-up clip still runs on the wind-up's own clock (W1-87 review).
func _bola_cycle() -> void:
	var enemy = _spawn("bola_thrower")
	enemy.global_position = _game.player.ball_position() + Vector3(10.0, 1.6, 0.0)
	enemy._rest = 0.0
	await _frames(2)
	var driver = enemy._clips
	var length := float(driver.lib.anims.windup.length)
	var matched := true
	var ticks := 0
	var furthest := 0.0
	for i in 900:
		await physics_frame
		if enemy.phase == enemy.Phase.WARN:
			ticks += 1
			matched = matched and driver.clip == "windup" and absf(driver.clip_time - enemy.windup_run() * length) < 0.0001
			furthest = maxf(furthest, driver.clip_time)
		elif ticks > 0:
			break
	_t.check("bola windup runs on its own clock under a held-open reticle", matched and ticks >= 20 and furthest > length * 0.8,
		"%d wind-up ticks, furthest %.2f of %.2f s" % [ticks, furthest, length])
	enemy.free()
	await _frames(2)


# The netcaster's net rides its body's joint; a crew killed while its tool is away (a thrown cup)
# hides the away tool and still plays its baked death clip on the hull before scattering.
func _carried_parts() -> void:
	var net = _spawn("netcaster")
	await _frames(2)
	var hung: Node = net.reaction_pivot.find_child("NetcasterNet", true, false)
	_t.check("the netcaster's net rides its body joint", hung != null and String(hung.get_parent().name).begins_with(EnemyClips.JOINT_PREFIX), str(hung.get_parent().name if hung != null else null))
	net.free()
	var trap = _spawn("catch_trap")
	await _frames(2)
	var parent: Node = trap.get_parent()
	trap._cup.top_level = true
	trap.take_damage(trap.hp + 1.0)
	var holder: Node = parent.get_node_or_null("DeathClip")
	_t.check("a catch trap killed with its cup out hides the away cup and plays its death clip",
		holder != null and not trap._cup.visible and parent.get_node_or_null("DeathScatter") == null)
	await _frames(int(ceil(0.5 * Engine.physics_ticks_per_second)) + 4)
	_t.check("the away-tool death clip scatters and frees its holder",
		parent.get_node_or_null("DeathScatter") != null and not is_instance_valid(holder))
	await _frames(Engine.physics_ticks_per_second)
	var ramp = _spawn("ramp_flipper")
	await _frames(2)
	var ramp_parent: Node = ramp.get_parent()
	ramp._plate.top_level = true
	ramp.take_damage(ramp.hp + 1.0)
	var ramp_holder: Node = ramp_parent.get_node_or_null("DeathClip")
	_t.check("a ramp flipper killed with its plate deployed hides the away plate and plays its death clip",
		ramp_holder != null and not ramp._plate.visible and ramp_parent.get_node_or_null("DeathScatter") == null)
	await _frames(int(ceil(0.5 * Engine.physics_ticks_per_second)) + 4)
	await _frames(Engine.physics_ticks_per_second)


# Death plays its clip on the look, then the usual break-up scatters it and frees the holder.
func _death() -> void:
	for kind in ["chaser", "winch_drone"]:
		var enemy = _spawn(kind)
		await _frames(2)
		var settle := 0
		while kind == "chaser" and not enemy.is_on_floor() and settle < 180:
			await physics_frame
			settle += 1
		var parent: Node = enemy.get_parent()
		var sample := enemy.global_position as Vector3
		var floor_y: float = enemy.terrain.height(sample.x, sample.z)
		enemy.take_damage(enemy.hp + 1.0)
		var holder: Node = parent.get_node_or_null("DeathClip")
		var pivot: Node3D = enemy.reaction_pivot
		var pose: Transform3D = pivot.global_transform if pivot != null else Transform3D()
		await _frames(1)
		# The dead body's last tick leaves the clip's pivot in the pose it died in (W1-86 review).
		_t.check("%s death clip keeps the pose it died in" % kind, pivot != null and pivot.global_transform.is_equal_approx(pose), str(pivot.global_transform if pivot != null else null))
		var driver = holder.find_child("EnemyClips", true, false) if holder != null else null
		_t.check("%s death clip keeps the terrain under the wreck" % kind, driver != null and driver._land.is_valid()
			and is_equal_approx(driver._land.call(sample.x, sample.z), floor_y))
		await _frames(1)
		var playing: bool = holder != null and holder.find_child("EnemyClips", true, false) != null \
			and holder.find_child("EnemyClips", true, false).clip == "death"
		await _frames(int(ceil(0.5 * Engine.physics_ticks_per_second)) + 2)
		var scattered: bool = parent.get_node_or_null("DeathScatter") != null
		await _frames(2)
		_t.check("%s death clip then scatter" % kind, playing and scattered and not is_instance_valid(holder),
			"holder playing death %s; scatter after the clip %s; holder freed %s" % [playing, scattered, not is_instance_valid(holder)])
		await _frames(Engine.physics_ticks_per_second)


func _bowled_death() -> void:
	var previous := Engine.physics_ticks_per_second
	for hz in TICK_RATES:
		Engine.physics_ticks_per_second = int(hz)
		# Godot finishes the current batch of physics steps at the old rate.
		await process_frame
		await physics_frame
		var enemy = _spawn("chaser")
		await _frames(2)
		var parent: Node = enemy.get_parent()
		var from: Transform3D = enemy.global_transform
		var body: Node3D = enemy.reaction_pivot
		enemy.take_damage(enemy.hp + 1.0)
		_game.combat.bowl_hulk(enemy, Vector3.RIGHT, 20.0)
		var hull := parent.get_node_or_null("DeathClip") as Node3D
		var grip := ceili(hz * 0.035)
		var release := roundi(hz * 0.064)
		await _frames(grip)
		var caught := hull.global_basis if is_instance_valid(hull) else Basis.IDENTITY
		await _frames(release - grip)
		_t.check("the intact shell holds its recoil before the casing opens at %d Hz" % hz,
			is_instance_valid(hull) and body.is_visible_in_tree() and not caught.is_equal_approx(from.basis)
			and hull.global_basis.is_equal_approx(caught) and not parent.has_node("DeathScatter"))
		await _frames(roundi(hz * 0.15) - release)
		var at := hull.global_position - from.origin if is_instance_valid(hull) else Vector3.ZERO
		_t.check("bowled hull flies and rolls at %d Hz" % hz, at.x > 1.5 and at.y > 1.0 and absf(at.z) < 0.01
			and not hull.global_basis.is_equal_approx(from.basis), "offset %s" % at)
		var wreck := parent.get_node_or_null("DeathScatter") as Node3D
		var motor := wreck.get_node_or_null("Motor") as Node3D if wreck != null else null
		_t.check("the shell opens and its parts let go together at %d Hz" % hz,
			motor != null and motor.is_visible_in_tree() and not hull.is_visible_in_tree() and not body.is_visible_in_tree()
			and wreck.has_node("RatFace") and wreck.get_node("LeftEar").position.z * wreck.get_node("RightEar").position.z < 0.0)
		await _frames(roundi(hz * 0.4))
		_t.check("the motor flies on, but out of the ball's line, at %d Hz" % hz, not is_instance_valid(hull)
			and is_instance_valid(motor) and motor.is_visible_in_tree() and motor.global_position.x > from.origin.x + at.x
			and absf(motor.global_position.z - from.origin.z) > 1.5)
		await _frames(int(hz))
	Engine.physics_ticks_per_second = previous
	await process_frame


# A hit flinches a body at rest but never a committed wind-up.
func _hits() -> void:
	var enemy = _spawn("plated_brute")
	await _frames(2)
	var driver = enemy._clips
	enemy.react("flinch", Vector3.RIGHT)
	await _frames(1)
	var flinched: bool = driver.clip == "hit"
	enemy.set_physics_process(false)
	enemy._atk = {"phase": "windup", "progress": 0.5, "tele": null}
	driver._physics_process(1.0 / 60.0)
	enemy.react("flinch", Vector3.RIGHT)
	driver._physics_process(1.0 / 60.0)
	enemy._atk = {}
	_t.check("hit flinches a resting body, not a wind-up", flinched and driver.clip == "windup", "after the hit in wind-up: %s" % driver.clip)
	enemy.free()


# Reduced motion drops idle and move: every joint holds identity while idle.
func _reduced_motion() -> void:
	EnemyMotion.motion_scale = 0.0
	var enemy = _spawn("lobber")
	await _frames(20)
	var still := true
	for joint in enemy.reaction_pivot.find_children(EnemyClips.JOINT_PREFIX + "*", "Node3D", true, false):
		still = still and (joint as Node3D).transform.is_equal_approx(Transform3D.IDENTITY)
	_t.check("reduced motion idles still", enemy._clips.clip == "idle" and still)
	EnemyMotion.motion_scale = 1.0
	enemy.free()


# B1: seated clip enemies must never receive stacked WindupPoses transforms on reaction_pivot,
# and seat() must fall through to procedural motion when clip parts fail to resolve.
func _no_double_windup() -> void:
	var before_idle := EnemyMotion.headless_idle
	EnemyMotion.headless_idle = true
	root.remove_meta("attack_budget_last")
	# On level ground and held still: a ball left where the checks before it rolled it may lie in a dip, and
	# a chaser put down beside it at its height starts inside the slope and falls through the park.
	var flat: Vector3 = _game.ctx.terrain.spawn_point(1)
	_game.player.reset_to(_game.ctx.terrain.drop_point(flat.x, flat.z, 1.05))
	_game.player.set_frozen(true)
	await _frames(3)
	var beside: Vector3 = _game.ctx.terrain.drop_point(flat.x, flat.z + 4.0, 1.6)
	var enemy = _spawn("chaser")
	enemy.global_position = beside
	await _frames(2)
	var seated_clips: Node = enemy.seated_clips()
	if T.plant_active("--plant-doubled-windup"):
		enemy._clips = null
	var seated_wound := false
	var seated_tilted := false
	for _i in 240:
		await physics_frame
		if enemy.winding_up():
			seated_wound = true
			if not enemy.idle_pose_basis().is_equal_approx(Basis.IDENTITY):
				seated_tilted = true
		elif seated_wound:
			break
	_t.check("seated clip enemy skips double WindupPoses transform",
		seated_clips != null and seated_wound and not seated_tilted,
		"clips=%s wound=%s tilted=%s" % [seated_clips != null, seated_wound, seated_tilted])
	enemy.free()
	# Planted-fault control: unseated chaser (headless = false) tilts reaction_pivot via WindupPoses.
	EnemyClips.headless = false
	root.remove_meta("attack_budget_last")
	var unseated = _spawn("chaser")
	unseated.global_position = beside
	var unseated_wound := false
	var unseated_tilted := false
	for _i in 240:
		await physics_frame
		if unseated.winding_up():
			unseated_wound = true
			if not unseated.idle_pose_basis().is_equal_approx(Basis.IDENTITY):
				unseated_tilted = true
		elif unseated_wound:
			break
	_t.check("planted control: unseated enemy tilts via WindupPoses",
		unseated.seated_clips() == null and unseated_wound and unseated_tilted,
		"clips=%s wound=%s tilted=%s" % [unseated.seated_clips() == null, unseated_wound, unseated_tilted])
	unseated.free()
	_game.player.set_frozen(false)
	EnemyClips.headless = true
	# Missing GLB part must fall through to has_procedural() instead of returning null.
	for kind in ["lamp_swarm", "chaser"]:
		var fallback_host := Node3D.new()
		var pivot := Node3D.new()
		pivot.name = "ReactionPivot"
		var dummy_mesh := MeshInstance3D.new()
		pivot.add_child(dummy_mesh)
		fallback_host.add_child(pivot)
		var fake_script := GDScript.new()
		fake_script.source_code = "extends Node3D\nvar kind := \"\"\nvar reaction_pivot: Node3D\n"
		fake_script.reload()
		var body := Node3D.new()
		body.set_script(fake_script)
		body.set("kind", kind)
		body.set("reaction_pivot", pivot)
		fallback_host.remove_child(pivot)
		body.add_child(pivot)
		fallback_host.free()
		root.add_child(body)
		var fb_driver = EnemyClips.seat(body)
		_t.check("%s moves procedurally when GLB parts are missing" % kind,
			fb_driver != null and fb_driver.is_procedural(),
			"driver=%s procedural=%s" % [fb_driver != null, fb_driver.is_procedural() if fb_driver != null else false])
		body.free()
	EnemyMotion.headless_idle = before_idle


func _upgraded_combatants() -> void:
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	for kind in UPGRADED_KINDS:
		var enemy = _spawn(kind)
		var parts := []
		for bone in EnemyClips.ROWS[kind].parts:
			for part_spec in EnemyClips.ROWS[kind].parts[bone]:
				var found := EnemyClips.resolve_part(enemy.reaction_pivot, part_spec)
				if found != null:
					parts.append(found)
		await _frames(2)
		var driver = enemy.seated_clips()
		_t.check("%s seated non-procedural clip rig" % kind,
			driver != null and not driver.is_procedural(),
			"driver=%s procedural=%s" % [driver != null, driver.is_procedural() if driver != null else true])
		if driver == null or driver.is_procedural():
			enemy.free()
			continue
		var reachable := not parts.is_empty()
		for node in parts:
			reachable = reachable and is_instance_valid(node) and node.is_inside_tree() \
				and String(node.get_parent().name) == EnemyClips.JOINT_PREFIX + String(node.name)
		_t.check("%s articulated parts keep names under joints" % kind, reachable, "parts=%d" % parts.size())
		var lead := _lead(kind, enemy)
		var length := float(driver.lib.anims.windup.length)
		_t.check("%s windup matches TelegraphRecord & lead" % kind,
			TelegraphRecord.within_one_frame(length, lead, 60.0)
			and TelegraphRecord.within_one_frame(length, TelegraphRecord.clip_window(kind).windup, 120.0),
			"clip %.4f s, lead %.4f s" % [length, lead])
		enemy.set_physics_process(false)
		var exact := true
		for progress in [0.0, 0.25, 0.5, 1.0]:
			enemy.set_windup_fact_progress(progress)
			driver._physics_process(dt)
			exact = exact and driver.clip == "windup" and absf(driver.clip_time - progress * length) < 0.0001
		_t.check("%s windup follows TelegraphRecord progress" % kind, exact)
		enemy.free()
		await _frames(1)


# A machine without a crew body breaks up along its row: every part after the
# first comes off by itself, also one whose row names two places for it.
func _parts_come_loose() -> void:
	var seen: Array[String] = []
	for kind: String in EnemyClips.ROWS:
		var rows: Dictionary = EnemyClips.ROWS[kind].parts
		if rows.size() < 2:
			continue
		var enemy = _spawn(kind)
		var wanted: Array[Node3D] = []
		for part_name in rows.keys().slice(1):
			for spec in rows[part_name]:
				var part := EnemyClips.resolve_part(enemy.reaction_pivot, spec)
				if part != null:
					wanted.append(part)
		await _frames(2)
		var driver = enemy.seated_clips()
		# The Warden's parts stand beside the model, where a search by name does not look.
		var inside: bool = not wanted.is_empty() and enemy.reaction_pivot.is_ancestor_of(wanted[0])
		if driver != null and not wanted.is_empty() and driver.die(Vector3.FORWARD):
			seen.append(kind)
			var loose: Array[Node3D] = driver.loose_parts()
			_t.check("%s breaks into the parts of its row" % kind,
				wanted.all(func(part): return part in loose) and (not inside or driver.part_named(rows.keys()[1]) in wanted),
				"%d loose, %d in the row" % [loose.size(), wanted.size()])
			enemy.get_parent().get_node("DeathClip").free()
		enemy.free()
		await _frames(1)
	var two_places := EnemyClips.ROWS.keys().filter(func(kind):
		return EnemyClips.ROWS[kind].parts.values().any(func(specs): return specs.any(func(spec): return spec is Array)))
	_t.eq("no machine with two places for a part was left out",
		two_places.filter(func(kind): return not kind in seen), [])


func _run() -> void:
	await _boot()
	await _headless_default()
	EnemyClips.headless = true
	_library()
	await _per_kind()
	await _spillway_rigs()
	await _upgraded_combatants()
	await _parts_come_loose()
	await _chaser_cycle()
	await _bola_cycle()
	await _carried_parts()
	await _death()
	await _bowled_death()
	await _hits()
	await _reduced_motion()
	await _no_double_windup()
	EnemyClips.headless = false
	quit(_t.verdict())
