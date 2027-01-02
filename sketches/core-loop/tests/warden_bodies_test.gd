# smoke: timeout=360s
extends SceneTree
# guards: src/combat/enemy.gd dies_in_crowd _die
# guards: src/combat/warden.gd dies_in_crowd

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const WardenScript := preload("res://src/combat/warden.gd")
const WardenKit := preload("res://src/combat/warden_kit.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const T := preload("res://tests/support/t.gd")

# KF8a (wave 13): a park Warden of each kind (spec "harpoon_anchor": true) wears its recipe body
# (warden_reactor.glb, warden_swarm.glb plus warden_swarm_kit_drones.glb, warden_mind.glb) in
# place of the clamp base and kit, through hero_assets.gd's WARDEN_BODIES. A stepped headless
# fight on the alpha table checks, per kind and mounting:
#   body      HeroWarden at y -HALF_HEIGHT, the swarm's drone kit under it, no clamp or HeroKit;
#   point     the body's WeakPoint within 0.05 m of warden.family_point_at(), and the point where
#             the rows put it from the Warden's centre (reactor 5.2 = 6.8 in the body, swarm 5.1 =
#             6.7, mind hang -8, mind perch 6.086 with the perch clip held);
#   draws     mesh surfaces under HeroWarden equal the authored GLBs' and fit the class budget;
#   clips     a recorder on every AnimationPlayer sees, in order: pulse_warn on the charge (the
#             swarm's 2.4 s pulse is its charge), pulse then the mounting's extra (gates_open,
#             pour) then active on the pulse, hoist_ride on a ride, takeoff then land on a flight,
#             stagger_open or grip_falter on a stagger (the reactor's open seam lit), each chunk's
#             own clip, and final_quiet or break on the last chunk;
#   held      a lost chunk stays lost 2 s after its clip and again after a whole idle loop
#             (reactor jacket hidden, swarm shed ring at zero scale, mind finger at its end pose);
#   mind      the Pose node yaws to face the ball, the Lens bone looks at the ball, and on the
#             spires Pose carries PosePerch's transform with the perch pose under idle.
# A non-anchor Warden keeps the clamp (hero_warden_assets_test covers that path in full).

const AWAY := Vector3(70.0, 0.0, 70.0)
const HIGH_M := 12.0
const BALL_OUT := Vector3(10.0, 1.2, 0.0)
const CASES := [
	{"family": "reactor", "stage": 1, "mounting": "dam_face", "point": 5.2, "body_point": 6.8, "fight": true},
	{"family": "reactor", "stage": 2, "mounting": "flume", "point": 5.2, "body_point": 6.8, "pulse_only": true},
	{"family": "swarm", "stage": 3, "mounting": "headframe", "point": 5.1, "body_point": 6.7, "fight": true},
	{"family": "swarm", "stage": 4, "mounting": "sinkhole", "point": 5.1, "body_point": 6.7},
	{"family": "mind", "stage": 5, "mounting": "under_island", "point": -8.0, "fight": true},
	{"family": "mind", "stage": 6, "mounting": "spires", "point": 6.086, "pulse_only": true},
]
const GLBS := {
	"reactor": ["res://assets/models/warden_reactor.glb"],
	"swarm": ["res://assets/models/warden_swarm.glb", "res://assets/models/warden_swarm_kit_drones.glb"],
	"mind": ["res://assets/models/warden_mind.glb"],
}
const CLASS_DRAWS := {"warden_base": 32, "warden_kit": 18}
const PULSE_EXTRA := {"dam_face": "gates_open", "flume": "pour"}
const STAGGER_CLIP := {"swarm": "stagger_open", "mind": "grip_falter"}
# How many shapes stop the ball while he lives: a hand has one on each bone, the others a single one.
# The swarm is its hull and the eight small drones that sit on it.
const SHAPES := {"reactor": 1, "swarm": 9, "mind": 21}
# His lamps take a second and a half to go out.
const LAMPS_OUT_S := 1.6
const FINAL_CLIP := {"reactor": "final_quiet", "swarm": "break", "mind": "final_quiet"}

var _t := T.new("warden_bodies_test")
var _game
var _player
var _combat
var _hook
var _source := Intent.Scripted.new()
var _seen: Array = []


func _initialize() -> void:
	_run()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _ticks(seconds: float) -> int:
	return roundi(seconds * Engine.physics_ticks_per_second)


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "alpha"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_player.source = _source
	_combat = _game.ctx.spawner
	_game.flow.press_start()
	_game.flow.choose_class(1)
	await _frames(_ticks(0.4))
	_game.run.set_max_hp(99999.0)
	for enemy in get_nodes_in_group("enemy"):
		if enemy != _game.flow.warden and enemy.get("kind") != "vault":
			enemy.queue_free()
	await _frames(2)
	_hook = _game.presentation.hero_assets
	_t.check("WARDEN_BODIES names the three bodies", "WARDEN_BODIES" in _hook and _hook.WARDEN_BODIES.has("reactor")
			and _hook.WARDEN_BODIES.has("swarm") and _hook.WARDEN_BODIES.has("mind"), "")
	if not ("WARDEN_BODIES" in _hook):
		_finish()
		return
	for case in CASES:
		await _case(case)
		if case.get("fight", false):
			await _death(case, false)
			await _death(case, true)
		if case.mounting == "spires":
			await _death(case, true)
		if case.family == "swarm" and case.get("fight", false):
			await _death(case, true, float(ParkDefs.of(4)["warden_lies_s"]))
			await _death(case, true, 8.0, false)
			await _leaves_nothing(case)
	await _clamp_stays()
	await _clamp_stays(true)
	await _moving_lens()
	await _clamp_dies("reactor", 1, "dam_face")
	await _clamp_dies("swarm", 3, "headframe")
	await _clamp_dies("mind", 5, "under_island")
	await _own_pictures()
	_finish()


func _finish() -> void:
	_t.check("the body test ran its checks", _t.checks >= 60, "%d checks" % _t.checks)
	_game.free()
	quit(_t.verdict())


func _spawn(case: Dictionary, anchor := true) -> Node3D:
	var base: Vector3 = _game.flow.warden.global_position if is_instance_valid(_game.flow.warden) else Vector3.ZERO
	var warden = WardenScript.new()
	_game.ctx.root.add_child(warden)
	warden.global_position = base + AWAY
	var spec := {"family": case.family, "stage": case.stage, "plating": 90.0, "hp": 650.0, "reach": 30.0}
	spec = _combat.fleet.dress("warden", spec)
	spec.merge({"harpoon_anchor": anchor, "family": case.family, "mounting": case.mounting, "variant": ""}, true)
	warden.setup(_player, _game.ctx.terrain, _game.ctx.root, Callable(_game.flow, "in_play"), 1.0, spec)
	warden.hit_player.connect(_combat._on_player_hit.bind("warden"))
	return warden


func _sit_ball(warden: Node3D) -> void:
	var at: Vector3 = warden.global_position + BALL_OUT
	_player.reset_to(_game.ctx.terrain.drop_point(at.x, at.z, 1.2))


func _label(case: Dictionary) -> String:
	return "%s %s" % [case.family, case.mounting]


func _record(name: StringName, player: AnimationPlayer) -> void:
	_seen.append([String(name), player.name, Engine.get_physics_frames()])


# The non-idle clip names seen since `from`, in order, once per name per run of repeats.
func _names(from: int) -> Array:
	var out: Array = []
	for i in range(from, _seen.size()):
		var n: String = _seen[i][0]
		if n == "idle":
			continue
		if out.is_empty() or out.back() != n:
			out.append(n)
	return out


func _in_order(got: Array, want: Array) -> bool:
	var at := 0
	for n in got:
		if at < want.size() and n == want[at]:
			at += 1
	return at == want.size()


func _wait_clip(name: String, from: int, seconds: float) -> bool:
	for i in _ticks(seconds):
		if _names(from).has(name):
			return true
		await physics_frame
	return _names(from).has(name)


func _case(case: Dictionary) -> void:
	var label := _label(case)
	var warden := _spawn(case)
	await _frames(3)
	_sit_ball(warden)
	await _frames(3)
	var rec: Dictionary = _hook.warden_of(warden)
	var body := warden.get_node_or_null("HeroWarden") as Node3D
	_t.check(label + ": the body dresses the Warden", not rec.is_empty() and body != null and rec.get("body") == body,
			"rec %s, body %s" % [not rec.is_empty(), body])
	if rec.is_empty() or body == null or rec.get("body") != body:
		warden.queue_free()
		await _frames(2)
		return
	_t.near(label + ": HeroWarden at -HALF_HEIGHT", body.position.y, -WardenScript.HALF_HEIGHT, 0.0001)
	_t.check(label + ": no clamp base or kit", body.find_child("Tower", true, false) == null and body.find_child("HeroKit", true, false) == null
			and warden.find_children("HeroWarden", "", false, false).size() == 1, "")
	if case.family == "swarm":
		_t.check(label + ": the drone kit rides under the body", body.find_child("SwarmDrones", true, false) != null, "")
	if case.family == "reactor":
		var dam: bool = case.mounting == "dam_face"
		_t.check(label + ": only this mounting's parts show", body.find_child("GateL", true, false).visible == dam
				and body.find_child("GateR", true, false).visible == dam and body.find_child("PourLip", true, false).visible == not dam, "")
	_check_draws(label, case, body)
	var players: Array = rec.get("players", [])
	_t.check(label + ": the body's players are driven", not players.is_empty(), "%d players" % players.size())
	for p in players:
		(p as AnimationPlayer).animation_started.connect(_record.bind(p))
	await _frames(_ticks(0.3))
	_check_point(label, case, warden, rec)
	if case.family == "mind":
		warden.set_harpoon_anchor(false)
		_t.check(label + " keeps its lens when latching is disabled",
			rec.weak.global_position.distance_to(warden.family_point_at()) <= 0.05)
		warden.set_harpoon_anchor(true)
		_check_mind_pose(label, case, warden, rec)
	if case.get("fight", false) or case.get("pulse_only", false):
		await _pulse(label, case, warden)
	if case.family == "swarm" and case.get("fight", false):
		var from := _seen.size()
		warden.mount_driver.rides += 1
		_t.check(label + ": a ride plays hoist_ride", await _wait_clip("hoist_ride", from, 1.0), str(_names(from)))
	if case.mounting == "spires":
		await _flight(label, warden)
		_check_point(label + " after the flight", case, warden, rec)
		_check_mind_pose(label + " after the flight", case, warden, rec)
	if case.get("fight", false):
		await _fight(label, case, warden, rec)
	var id := warden.get_instance_id()
	warden.queue_free()
	await _frames(3)
	_t.check(label + ": the record and body go with the Warden", not _hook._wardens.has(id) and not is_instance_valid(body), "")


func _check_draws(label: String, case: Dictionary, body: Node3D) -> void:
	var want := 0
	var cap := 0
	for path in GLBS[case.family]:
		var scene := (load(path) as PackedScene).instantiate()
		want += _surfaces(scene)
		scene.free()
		cap += CLASS_DRAWS["warden_kit" if path.ends_with("_kit_drones.glb") else "warden_base"]
	var got := _surfaces(body)
	_t.check(label + ": draws match the authored body and fit the class budget", got == want and got <= cap,
			"%d surfaces, authored %d, cap %d" % [got, want, cap])


func _surfaces(node: Node) -> int:
	var n := 0
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		n += (mi as MeshInstance3D).mesh.get_surface_count()
	return n


func _check_point(label: String, case: Dictionary, warden: Node3D, rec: Dictionary) -> void:
	var weak := rec.get("weak") as Node3D
	var at: Vector3 = warden.family_point_at()
	_t.check(label + ": the body's WeakPoint sits on the fight's point", weak != null and weak.global_position.distance_to(at) <= 0.05,
			"weak %s, point %s" % [weak.global_position if weak != null else Vector3.INF, at])
	var offset: Vector3 = at - warden.global_position
	_t.check(label + ": the point sits where the rows put it", offset.distance_to(Vector3(0, case.point, 0)) <= 0.05, "offset %s" % offset)
	if case.has("body_point") and weak != null:
		var local: Vector3 = rec.body.to_local(weak.global_position)
		_t.check(label + ": the WeakPoint in the body frame", local.distance_to(Vector3(0, case.body_point, 0)) <= 0.05, "local %s" % local)


func _check_mind_pose(label: String, case: Dictionary, warden: Node3D, rec: Dictionary) -> void:
	var body: Node3D = rec.body
	var pose := body.find_child("Pose", true, false) as Node3D
	var skel := body.find_child("Skeleton3D", true, false) as Skeleton3D
	var ball: Vector3 = _player.ball_position()
	var flat := Vector3(ball.x - warden.global_position.x, 0, ball.z - warden.global_position.z).normalized()
	var facing := -pose.global_basis.z
	facing.y = 0.0
	var yaw_err := rad_to_deg(facing.normalized().angle_to(flat))
	_t.check(label + ": the Pose node faces the ball", yaw_err <= 3.0, "%.2f degrees off" % yaw_err)
	var lens := skel.find_bone("Lens")
	var rest: Basis = skel.get_bone_global_rest(lens).basis
	var axis := rest.inverse() * Vector3.FORWARD
	var lens_xf: Transform3D = skel.global_transform * skel.get_bone_global_pose(lens)
	var look := (lens_xf.basis * axis).normalized()
	var want := (ball - lens_xf.origin).normalized()
	var lens_err := rad_to_deg(look.angle_to(want))
	_t.check(label + ": the Lens bone looks at the ball", lens_err <= 4.0, "%.2f degrees off" % lens_err)
	if case.mounting == "spires":
		var perch := body.find_child("PosePerch", true, false) as Node3D
		_t.check(label + ": Pose carries the perch transform", pose.position.distance_to(perch.position) <= 0.001
				and absf(pose.basis.y.y + 1.0) <= 0.001, "pose %s" % pose.transform)
		var player := body.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var held := _end_pose(player.get_animation("perch"), "Finger1_2")
		var bone := skel.find_bone("Finger1_2")
		var err := rad_to_deg(skel.get_bone_pose_rotation(bone).angle_to(held))
		# Positive control: idle alone keys that bone far from the perch grip, so the hold is what holds.
		var idle_gap := rad_to_deg(_end_pose(player.get_animation("idle"), "Finger1_2", 0.0).angle_to(held))
		_t.check(label + ": the perch grip holds under %s" % player.current_animation, err <= 1.0 and idle_gap >= 5.0,
				"%.2f degrees off; idle alone %.1f degrees away" % [err, idle_gap])


# The rotation a clip leaves on `bone` at its last frame (or at `at` seconds).
func _end_pose(anim: Animation, bone: String, at := -1.0) -> Quaternion:
	for t in anim.get_track_count():
		var path := anim.track_get_path(t)
		if anim.track_get_type(t) == Animation.TYPE_ROTATION_3D and path.get_subname_count() > 0 and String(path.get_subname(0)) == bone:
			return anim.rotation_track_interpolate(t, anim.length if at < 0.0 else at)
	return Quaternion.IDENTITY


func _pulse(label: String, case: Dictionary, warden: Node3D) -> void:
	var from := _seen.size()
	var pulses: int = warden.pulses
	warden._pulse_clock = WardenScript.PULSE_CYCLE - WardenScript.PULSE_TELEGRAPH - 0.05
	var guard := 0
	while warden.state_name() != "charging" and guard < _ticks(6.0):
		_sit_ball_if_strayed(warden)
		await physics_frame
		guard += 1
	_t.check(label + ": the charge starts", warden.state_name() == "charging", "after %d ticks" % guard)
	var charge_clip := "pulse" if case.family == "swarm" else "pulse_warn"
	_t.check(label + ": the charge plays " + charge_clip, await _wait_clip(charge_clip, from, 0.5), str(_names(from)))
	if case.family != "swarm":
		warden._charge_time = maxf(warden._charge_time, warden._charge_len - 0.05)
	guard = 0
	while warden.pulses == pulses and guard < _ticks(3.0):
		await physics_frame
		guard += 1
	_t.check(label + ": the pulse lands", warden.pulses == pulses + 1, "")
	await _wait_clip("active", from, 3.0)
	var want: Array = [charge_clip]
	if case.family != "swarm":
		want.append("pulse")
	if PULSE_EXTRA.has(case.mounting):
		want.append(PULSE_EXTRA[case.mounting])
	want.append("active")
	_t.check(label + ": the pulse plays " + " then ".join(want), _in_order(_names(from), want), str(_names(from)))


func _sit_ball_if_strayed(warden: Node3D) -> void:
	var ball: Vector3 = _player.ball_position()
	if Vector2(ball.x - warden.global_position.x, ball.z - warden.global_position.z).length() > 25.0:
		_sit_ball(warden)


func _flight(label: String, warden: Node3D) -> void:
	var from := _seen.size()
	var driver = warden.mount_driver
	driver.perch_clock = driver._cycle
	var guard := 0
	while driver.phase == "perched" and guard < _ticks(4.0):
		await physics_frame
		guard += 1
	while driver.phase != "perched" and guard < _ticks(8.0):
		await physics_frame
		guard += 1
	await _wait_clip("land", from, 1.0)
	_t.check(label + ": a flight plays takeoff then land", _in_order(_names(from), ["takeoff", "land"]), str(_names(from)))
	await _frames(_ticks(0.8))
	# His sign for the next strike moves the fingers on purpose, so the grip is read once the hand has been still.
	var still := 0
	while still < _ticks(0.5) and guard < _ticks(30.0):
		await physics_frame
		guard += 1
		still = still + 1 if driver.phase == "perched" and driver.sign_shown == 0 else 0
	var _perched: bool = _t.check(label + ": he perches without a sign for half a second", still >= _ticks(0.5), "")


func _stagger(warden: Node3D) -> void:
	warden._apply_posture({"gain": 1000.0})


func _shatter(warden: Node3D) -> void:
	warden._apply_posture({"shatter": true, "dealt": 0.0})


func _fight(label: String, case: Dictionary, warden: Node3D, rec: Dictionary) -> void:
	var from := _seen.size()
	_stagger(warden)
	await _frames(_ticks(0.2))
	_t.check(label + ": the stagger opens", warden.staggered(), "")
	if case.family == "reactor":
		var light: StandardMaterial3D = rec.materials.get("ancient_light")
		_t.check(label + ": the stagger lights the open seam", light != null and is_equal_approx(light.emission_energy_multiplier, WardenKit.SEAM_OPEN),
				"emission %s" % (light.emission_energy_multiplier if light != null else -1.0))
	else:
		_t.check(label + ": the stagger plays " + STAGGER_CLIP[case.family], _names(from).has(STAGGER_CLIP[case.family]), str(_names(from)))
	for n in range(1, 5):
		from = _seen.size()
		if not warden.staggered():
			_stagger(warden)
			await _frames(2)
		_shatter(warden)
		var clip := _chunk_clip(case.family, n)
		_t.check(label + ": chunk %d plays %s" % [n, clip], await _wait_clip(clip, from, 0.5), str(_names(from)))
		var waited := 0.0
		if case.family == "swarm" and n < 4:
			# Only the lost ring falls: the rings still on keep their rest place and size.
			var length: float = rec.body.find_child("AnimationPlayer", true, false).get_animation(clip).length
			await _frames(_ticks(0.5))
			_check_unlost(label + ": chunk %d mid-clip, the other rings stay on" % n, rec, n)
			await _frames(_ticks(maxf(length - 0.55, 0.0)))
			_check_unlost(label + ": chunk %d clip end, the other rings stay on" % n, rec, n)
			waited = maxf(length - 0.05, 0.5)
		if n == 1:
			await _frames(_ticks(maxf(1.0 + 2.0 - waited, 0.0)))
			_check_held(label + ": chunk 1 held 2 s after its clip", case, rec, 1)
			await _frames(_ticks(4.5))
			_t.check(label + ": an idle loop ran after chunk 1", _seen.slice(from).any(func(e): return e[0] == "idle"), "")
			_check_held(label + ": chunk 1 held after an idle loop", case, rec, 1)
		else:
			await _frames(_ticks(maxf(1.2 - waited, 0.0)))
	_t.check(label + ": the last chunk plays " + FINAL_CLIP[case.family], await _wait_clip(FINAL_CLIP[case.family], from, 1.5)
			and _in_order(_names(from), [_chunk_clip(case.family, 4), FINAL_CLIP[case.family]]), str(_names(from)))
	_check_held(label + ": every chunk held at the end", case, rec, 4)
	if case.family == "mind":
		var thumb: StandardMaterial3D = rec.materials.get("ancient_light_thumb")
		_t.check(label + ": the last seam goes out", thumb != null and thumb.emission_energy_multiplier <= 0.001, "")


func _chunk_clip(family: String, n: int) -> String:
	match family:
		"reactor":
			return "chunk_lost" if n == 1 else "chunk_lost_%d" % (n - 1)
		"swarm":
			return "chunk_shed"
		"mind":
			return _hook.MIND_CHUNK_FINGERS[n - 1].clip
	return ""


func _check_held(label: String, case: Dictionary, rec: Dictionary, lost: int) -> void:
	var body: Node3D = rec.body
	var ok := true
	var detail := ""
	for n in range(1, lost + 1):
		match case.family:
			"reactor":
				var jacket := body.find_child("Jacket%d" % (n - 1), true, false) as Node3D
				ok = ok and jacket != null and not jacket.is_visible_in_tree()
				detail += "Jacket%d %s " % [n - 1, jacket.visible if jacket != null else null]
			"swarm":
				var skel := body.find_child("Skeleton3D", true, false) as Skeleton3D
				var ring: String = _hook.WARDEN_BODIES.swarm.shed_rings[n - 1]
				var s := skel.get_bone_pose_scale(skel.find_bone(ring))
				ok = ok and s.length() <= 0.01
				detail += "%s %s " % [ring, s]
			"mind":
				var skel := body.find_child("Skeleton3D", true, false) as Skeleton3D
				var player := body.find_child("AnimationPlayer", true, false) as AnimationPlayer
				var finger: Dictionary = _hook.MIND_CHUNK_FINGERS[n - 1]
				var digit: String = String(finger.seam).right(1)
				var bone := "Finger%s_2" % digit
				var held := _end_pose(player.get_animation(finger.clip), bone)
				var err := rad_to_deg(skel.get_bone_pose_rotation(skel.find_bone(bone)).angle_to(held))
				# Positive control: idle's own key for the bone is far from the curled end pose.
				var idle_gap := rad_to_deg(_end_pose(player.get_animation("idle"), bone, 0.0).angle_to(held))
				ok = ok and err <= 1.0 and idle_gap >= 5.0
				detail += "%s %.2f deg (idle %.1f away) " % [bone, err, idle_gap]
	_t.check(label, ok, detail)


# The shed rings not yet lost (shed_rings[lost ..]) sit at their rest place at full size.
func _check_unlost(label: String, rec: Dictionary, lost: int) -> void:
	var skel := (rec.body as Node3D).find_child("Skeleton3D", true, false) as Skeleton3D
	var rings: Array = _hook.WARDEN_BODIES.swarm.shed_rings
	var ok := skel != null and lost < rings.size()
	var detail := ""
	for i in range(lost, rings.size()):
		var bone := skel.find_bone(rings[i])
		var s := skel.get_bone_pose_scale(bone)
		var drift := skel.get_bone_pose_position(bone).distance_to(skel.get_bone_rest(bone).origin)
		ok = ok and bone >= 0 and s.distance_to(Vector3.ONE) <= 0.05 and drift <= 0.25
		detail += "%s scale %s drift %.3f " % [rings[i], s, drift]
	_t.check(label, ok, detail)


# After the killing blow the finished body stays in the picture and plays its last clip. The plain parts it covers never
# show, not on him, not in the death clip and not as flying pieces. Nothing of him is solid. He goes unseen when nobody
# looks, and after eight seconds behind dust when somebody does. His own row can ask for another time.
func _death(case: Dictionary, watched: bool, lies_s := 8.0, clips := true) -> void:
	var label := "%s dead, %s" % [_label(case), "watched for %.1f s" % lies_s if watched else "not watched"]
	if not clips:
		label += ", without a death clip"
	EnemyClips.headless = clips
	EnemyMotion.headless_idle = true
	var warden := _spawn(case)
	await _frames(4)
	var rec: Dictionary = _hook.warden_of(warden)
	var body := warden.get_node_or_null("HeroWarden") as Node3D
	if not _t.check(label + ": it was dressed", body != null and not rec.is_empty() and not rec.hidden.is_empty()):
		return
	var plain: Array = rec.hidden.map(func(item): return item.mesh)
	var meshes: Array = plain.map(func(part): return part.mesh)
	warden.global_position.y += HIGH_M
	if lies_s != 8.0:
		warden.spec["lies_s"] = lies_s
	var own: Array = body.find_children("*", "MeshInstance3D", true, false).map(func(part): return part.mesh)
	var at := body.global_position
	var before := root.get_camera_3d()
	var eye := Camera3D.new()
	_game.ctx.root.add_child(eye)
	eye.look_at_from_position(at + Vector3(40.0, 0.0, 0.0), at + (Vector3.ZERO if watched else Vector3(80.0, 0.0, 0.0)))
	eye.make_current()
	var from := _seen.size()
	var alive := _hull_light(rec) if case.family == "swarm" else 0.0
	for p in rec.players:
		(p as AnimationPlayer).animation_started.connect(_record.bind(p))
	await _frames(2)
	var place := warden.get_parent()
	var old := place.get_children()
	var walls := _walls(warden)
	var stopping: int = walls.filter(func(wall): return _stops_ball(wall, warden, place, old)).size()
	_t.eq(label + ": every shape of him stops the ball while he lives", [walls.size(), stopping], [SHAPES[case.family], SHAPES[case.family]])
	for blow in 4:
		_stagger(warden)
		_shatter(warden)
	_kill(warden, watched)
	stopping = walls.filter(func(wall): return _stops_ball(wall, warden, place, old)).size()
	_t.eq(label + ": no shape of him stops the ball in the tick of the last hit", stopping, 0)
	var stopped := 0
	var hz := Engine.physics_ticks_per_second
	var lain := 0
	var aside := 0.0
	var air := INF
	var solid := {}
	var bare := {}
	var flown := {}
	var dust := false
	var stood := body.global_basis.y
	var lit := []
	for i in 12 * hz:
		await physics_frame
		if not is_instance_valid(body) or not body.is_inside_tree() or not body.is_visible_in_tree():
			break
		lain += 1
		if case.family == "swarm" and lain <= roundi(LAMPS_OUT_S * hz):
			lit.append(_lit_lamps(rec.skeleton))
			if lain == roundi(LAMPS_OUT_S * hz):
				_t.check(label + ": he lies on his side soon after the last hit", body.global_basis.y.angle_to(stood) > 1.2)
				_t.check(label + ": all his lamps are out by then", lit[0] > 0 and lit[-1] == 0, "%d, then %d" % [lit[0], lit[-1]])
				var steps := range(1, lit.size()).map(func(at_tick): return lit[at_tick - 1] - lit[at_tick])
				_t.check(label + ": they went out one after another", steps.min() >= 0 and steps.max() * 4 < lit[0], str(steps.max()))
				var wreck := _hull_light(rec)
				_t.check(label + ": his hull is darker than while he lived", wreck < alive, "%.3f alive, %.3f then" % [alive, wreck])
		aside = maxf(aside, Vector2(body.global_position.x - at.x, body.global_position.z - at.z).length())
		var box: AABB = _box(body)
		air = box.position.y - _game.ctx.terrain.height(box.get_center().x, box.get_center().z)
		var whole := BoxShape3D.new()
		whole.size = box.size
		var left = warden if is_instance_valid(warden) else null
		if (walls + [{"shape": whole, "at": Transform3D(Basis.IDENTITY, box.get_center())}]).any(
				func(wall): return _stops_ball(wall, left, place, old)):
			stopped += 1
		for part in plain:
			if is_instance_valid(part) and part.is_inside_tree() and (part.layers & eye.cull_mask) != 0 and part.is_visible_in_tree():
				bare[part.name] = true
		for child in place.get_children():
			if old.has(child) and child != warden:
				continue
			dust = dust or child.name == "FallenWardenDust"
			for thing in child.find_children("*", "CollisionObject3D", true, false) + [child]:
				if thing is CollisionObject3D and thing.collision_layer != 0:
					solid[thing.name] = true
		for piece in _flying(place, old):
			flown[piece.get_instance_id()] = "plain" if meshes.has(piece.mesh) else "own" if own.has(piece.mesh) else "shard"
			if meshes.has(piece.mesh) and (piece.layers & eye.cull_mask) != 0 and piece.is_visible_in_tree():
				bare["a flying piece"] = true
	EnemyClips.headless = false
	EnemyMotion.headless_idle = false
	var seconds := float(lain) / hz
	var clip_s: float = {"reactor": 2.0, "swarm": 3.0, "mind": 2.0}[case.family]
	_t.check(label + ": the finished body comes straight down", lain > 0 and aside < 0.05, "%.2f m aside" % aside)
	_t.check(label + ": it does not end in the air", lain > 0 and air < 0.3, "%.2f m above the ground" % air)
	_t.check(label + ": no plain part shows", lain > 0 and bare.is_empty(), str(bare.keys()))
	_pieces(label, flown)
	_t.check(label + ": nothing of him is solid", lain > 0 and solid.is_empty(), str(solid.keys()))
	_t.eq(label + ": the ball passes where he was and where he lies", stopped, 0)
	_t.check(label + ": it plays its last clip", _names(from).has(FINAL_CLIP[case.family]), str(_names(from)))
	if watched:
		_t.check(label + ": he lies as long as he should", absf(seconds - lies_s) < 0.2, "%.2f s" % seconds)
		_t.check(label + ": he goes behind dust", dust)
		_t.check(label + ": his last clip is over before he goes", rec.get("over", false))
	else:
		_t.check(label + ": he goes after his last clip, before the eight seconds", seconds >= clip_s and seconds < 7.0, "%.2f s" % seconds)
		_t.check(label + ": no dust without a watcher", not dust)
	eye.queue_free()
	if is_instance_valid(before):
		before.make_current()
	await _frames(2)


# The light his hull gives back and the light it gives by itself.
static func _hull_light(rec: Dictionary) -> float:
	var paint: StandardMaterial3D = rec.materials.ancient_enamel
	var own := paint.emission.srgb_to_linear().get_luminance() * paint.emission_energy_multiplier if paint.emission_enabled else 0.0
	var share := 1.0
	if paint.vertex_color_use_as_albedo:
		var colors: PackedColorArray = rec.body.find_child("SwarmHive", true, false).mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		share = 0.0
		for color in colors:
			share += color.get_luminance() / colors.size()
	return paint.albedo_color.srgb_to_linear().get_luminance() * share + own


static func _lit_lamps(skeleton: Skeleton3D) -> int:
	return range(skeleton.get_bone_count()).filter(func(bone):
		return skeleton.get_bone_name(bone).begins_with("Seam") and skeleton.get_bone_pose_scale(bone).length() > 0.01).size()


# The shapes a ball meets on him, where they stand now.
static func _walls(warden: CollisionObject3D) -> Array:
	var out: Array = []
	for id in warden.get_shape_owners():
		if warden.is_shape_owner_disabled(id):
			continue
		for i in warden.shape_owner_get_shape_count(id):
			out.append({"shape": warden.shape_owner_get_shape(id, i), "at": warden.global_transform * warden.shape_owner_get_transform(id)})
	return out


# Asks the physics with the ball's own mask. The ground and whatever stood here before do not count, only he and what came after him.
func _stops_ball(wall: Dictionary, warden, place: Node, old: Array) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = wall.shape
	query.transform = wall.at
	query.collision_mask = _player.body().collision_mask
	for hit in place.get_world_3d().direct_space_state.intersect_shape(query, 32):
		var top: Node = hit.collider
		if is_instance_valid(warden) and top == warden:
			return true
		while top != null and top.get_parent() != place:
			top = top.get_parent()
		if top != null and not old.has(top):
			return true
	return false


# A row that lets him lie for no time: no body, no pieces, no dust.
func _leaves_nothing(case: Dictionary) -> void:
	EnemyClips.headless = true
	EnemyMotion.headless_idle = true
	var warden := _spawn(case)
	await _frames(4)
	warden.spec["lies_s"] = 0.0
	var place := warden.get_parent()
	var old := place.get_children()
	_t.check("the Warden that leaves nothing was dressed", warden.has_node("HeroWarden"))
	_kill(warden, true)
	var left := {}
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		for child in place.get_children():
			if not old.has(child) and (child is Node3D):
				if child.get_script() == EnemyMotion or child.name == "CrowdWreckage":
					left["pieces"] = true
				for word in ["HeroWarden", "DeathClip", "FallenWardenDust"]:
					if String(child.name).begins_with(word):
						left[word] = true
	EnemyClips.headless = false
	EnemyMotion.headless_idle = false
	_t.check("a Warden with no time to lie leaves nothing", left.is_empty() and not is_instance_valid(warden), str(left.keys()))


# Beside the islands there is no ground. His body falls on and goes, it never hangs in the air.
func _open_sky() -> void:
	_game.flow.enter_stage(5, Vector3.ZERO, false)
	await _frames(6)
	var ground = _game.ctx.terrain
	var sky: float = ground.map().sky_below()
	var off := Vector3.INF
	for step in range(0, 700, 10):
		if ground.height(float(step), 0.0) < sky:
			off = Vector3(step + 10.0, sky + 80.0, 0.0)
			break
	if not _t.check("there is open sky beside the islands", off.is_finite()):
		return
	var warden := _spawn({"family": "mind", "stage": 5, "mounting": "under_island"})
	await _frames(4)
	var body := warden.get_node_or_null("HeroWarden") as Node3D
	if not _t.check("a Warden over the open sky was dressed", body != null):
		return
	warden.global_position = off
	_kill(warden)
	var last := body.global_position.y
	var hung := 0
	var ticks := 0
	for i in 12 * Engine.physics_ticks_per_second:
		await physics_frame
		await process_frame
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			break
		ticks += 1
		if ticks > 10 and body.global_position.y > last - 0.001:
			hung += 1
		last = body.global_position.y
	_t.check("over the open sky he falls on and goes", ticks > 10 and hung == 0 and not is_instance_valid(body), "%d of %d ticks hanging" % [hung, ticks])


# The Dam's winch and the Flume's pump bring their own picture and their own end. The dress keeps nothing of them.
func _own_pictures() -> void:
	_game.free()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_combat = _game.ctx.spawner
	_game.flow.force_warden = true
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(1)
	await _frames(4)
	_hook = _game.presentation.hero_assets
	for row in [[1, "GateWinch"], [2, "FlumePump"]]:
		if row[0] != 1:
			_game.flow.enter_stage(row[0], Vector3.ZERO, false)
			await _frames(6)
		var warden = _game.flow.warden
		_t.check("%s brings its own picture" % row[1], is_instance_valid(warden) and warden.has_node(row[1])
			and not warden.has_node("HeroWarden") and _hook.warden_of(warden).is_empty())
		var listeners: Array = warden.died.get_connections().filter(func(link): return link.callable.get_object() == _hook)
		_t.eq("the dress does not listen for the death of %s" % row[1], listeners.size(), 0)
		var place: Node = warden.get_parent()
		var plain: Array = []
		for look in [warden.look_node(), warden.kit_node()]:
			plain.append_array(look.find_children("*", "MeshInstance3D", true, false).map(func(part): return part.mesh))
		var old := place.get_children()
		EnemyClips.headless = true
		EnemyMotion.headless_idle = true
		_kill(warden)
		var flown := {}
		for i in Engine.physics_ticks_per_second:
			await physics_frame
			for piece in _flying(place, old):
				flown[piece.get_instance_id()] = "plain" if plain.has(piece.mesh) else "shard"
		EnemyClips.headless = false
		EnemyMotion.headless_idle = false
		_pieces(row[1], flown)
		_t.check("%s leaves no body of the dress" % row[1], not is_instance_valid(warden)
			and place.find_children("HeroWarden*", "", true, false).is_empty() and place.get_node_or_null("FallenWardenDust") == null)
	await _open_sky()


# `crowded`: more machines about than the game draws wrecks for.
func _kill(warden: Node3D, crowded := false) -> void:
	_game.ctx.root.set_meta("horde_active", crowded)
	warden.hp = 0.0
	warden.take_damage(0.0)


static func _box(body: Node3D) -> AABB:
	var box := AABB(body.global_position, Vector3.ZERO)
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if part.is_visible_in_tree():
			box = box.merge(part.global_transform * part.get_aabb())
	return box


# Printed for the table of what flies. No machine breaks without a piece, and no piece is a plain part.
func _pieces(label: String, flown: Dictionary) -> void:
	var of := {"plain": 0, "own": 0, "shard": 0}
	for id in flown:
		of[flown[id]] += 1
	print("pieces | %s | %d plain | %d own | %d shards" % [label, of.plain, of.own, of.shard])
	_t.check(label + ": pieces fly and none is a plain part", not flown.is_empty() and of.plain == 0, str(of))


# A clamp has no last clip. Its own parts fly apart.
func _clamp_dies(family: String, stage: int, mounting: String) -> void:
	EnemyClips.headless = true
	EnemyMotion.headless_idle = true
	var warden := _spawn({"family": family, "stage": stage, "mounting": mounting}, false)
	await _frames(4)
	var rec: Dictionary = _hook.warden_of(warden)
	var label := "%s clamp dead" % family
	if not _t.check(label + ": it was dressed", not rec.is_empty() and rec.get("body") == null and is_instance_valid(rec.base)):
		return
	var plain: Array = rec.hidden.map(func(item): return item.mesh.mesh)
	var own: Array = rec.base.find_children("*", "MeshInstance3D", true, false).map(func(part): return part.mesh)
	var base: Node3D = rec.base
	var place := warden.get_parent()
	var old := place.get_children()
	_kill(warden)
	var flown := {}
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
		for piece in _flying(place, old):
			flown[piece.get_instance_id()] = "plain" if plain.has(piece.mesh) else "own" if own.has(piece.mesh) else "shard"
	EnemyClips.headless = false
	EnemyMotion.headless_idle = false
	_pieces(label, flown)
	_t.check(label + ": nothing of it stays", not is_instance_valid(base))


func _flying(place: Node, old: Array) -> Array:
	var out: Array = []
	for child in place.get_children():
		if not old.has(child) and child.get_script() == EnemyMotion:
			out.append_array(child.find_children("*", "MeshInstance3D", true, false))
	return out


# A Warden that is no harpoon anchor keeps the clamp base and kit.
func _clamp_stays(early_latch := false) -> void:
	var warden := _spawn({"family": "mind", "stage": 5, "mounting": "under_island"}, false)
	if early_latch:
		warden.set_harpoon_anchor(true)
	await _frames(3)
	var rec: Dictionary = _hook.warden_of(warden)
	var base = rec.get("base")
	_t.check("an authored (non-anchor) Warden keeps the clamp", not rec.is_empty() and rec.get("body") == null and base != null
			and base.find_child("Tower", true, false) != null and rec.get("kit") != null, "")
	_t.check("an authored mind keeps the kit's point", (warden.family_point_at() - warden.global_position).is_equal_approx(Vector3.UP * (WardenKit.DECK + 5.4)), "")
	if not early_latch:
		warden.set_harpoon_anchor(true)
	var weak := rec.get("weak") as Node3D
	_t.check("a latchable clamp keeps its visible lens, early=%s" % early_latch,
		warden.harpoon_anchor and weak != null and weak.global_position.distance_to(warden.family_point_at()) <= 0.05,
		"shown %s, target %s" % [weak.global_position if weak != null else Vector3.INF, warden.family_point_at()])
	warden.queue_free()
	await _frames(2)


# Register an already-opening hand. The driver moves the target, and the pose must
# follow it through a full window and a shatter partway through the next descent.
func _moving_lens() -> void:
	var w := _spawn({"family": "mind", "stage": 5, "mounting": "under_island"})
	w.home += Vector3.UP * 20.0
	w.global_position = w.home
	w.mount_driver.mount_offset(w, 0.0)
	w.apply_posture_hit({"gain": 100.0})
	await _frames(3)
	var rec: Dictionary = _hook.warden_of(w)
	if not _t.check("the opening hand has a lens", rec.get("weak") != null):
		w.queue_free()
		return
	for cut in [false, true]:
		if cut:
			w.apply_posture_hit({"gain": 100.0})
		var active := _ticks(0.2 if cut else w.stagger_left())
		var gap := 0.0
		var travel := 0.0
		for i in active + _ticks(0.8):
			await physics_frame
			gap = maxf(gap, rec.weak.global_position.distance_to(w.family_point_at()))
			travel = maxf(travel, w.home.y - w.global_position.y)
			if not cut and i == _ticks(2.0):
				_t.eq("the open grip holds after the clip", String(rec.players[0].assigned_animation), "grip_falter")
				_t.near("the hand stays on its tether", rec.body.global_position.y, w.home.y - w.HALF_HEIGHT, 0.05)
			if cut and i + 1 == active:
				w.apply_posture_hit({"shatter": true, "dealt": 0.0})
		var label := "early shatter" if cut else "full stagger"
		_t.check(label + " moved and returned", travel > 0.0 and not w.staggered() and absf(w.home.y - w.global_position.y) < 0.05)
		_t.check(label + " keeps the visible lens on its target throughout", gap <= 0.05, "peak %.3f m" % gap)
		if not cut:
			_t.near("the lens descends the full stroke", travel, 10.0, 0.05)
	_t.eq("the interrupted opening lost a chunk", w.chunks_left(), 3)
	w.queue_free()
	await _frames(2)
