extends SceneTree
# smoke: timeout=60s fixed-fps=90
# guards: src/combat/warden_solid.gd follow nearest
# guards: src/presentation/hero_assets.gd _body_chunk _loose_fingers _loose_piece _keep_torn _at_ball

# PLANT --plant-comes-back -> [spires, 60 Hz, finger 3: it stays off through every clip and sign]
# PLANT --plant-no-piece -> [spires, 60 Hz, finger 3: that finger flies beside the ball]
# PLANT --plant-solid-stays -> [spires, 60 Hz, finger 3: a ball meets the fingers he has and none he lost]
# PLANT --plant-nearest-stays -> [spires, 60 Hz, finger 3: his nearest point is on the fingers he has and on none he lost]
# PLANT --plant-from-afar -> [spires, ball far off, finger 3: it hangs on him, is solid and none flies]

# The ball tears a finger off the hand: it flies beside the ball, never comes back, and leaves nothing solid in the air.
# With the ball far off the finger only goes limp. The dress, the Warden, his solid, the ball and the camera are the
# game's. Only the floor is made up. Each step rate takes its turn.
# Evidence limit: no fight runs, so the test starts his clips and his signs itself.
const T := preload("res://tests/support/t.gd")
const Ball := preload("res://src/movement/player_ball.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Events := preload("res://src/core/game_events.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const Intent := preload("res://src/movement/intent.gd")
const MindGestures := preload("res://src/presentation/mind_gestures.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Warden := preload("res://src/combat/warden.gd")
const WardenMind := preload("res://src/combat/warden_mind.gd")
const WonPieces := preload("res://src/presentation/won_piece.gd")

const RATES := [60, 90, 120, 90]
# In the order he loses them.
const FINGERS := [3, 2, 1, 0]
const OUTER := [1, 2]
const HANGS := Vector3(0.0, 60.0, 0.0)
const NEAR_M := 1.0
const FAR_M := 30.0
# The piece is beside the ball from here to there, no nearer than this and no further off.
const BESIDE_S := [0.12, 0.35]
const BESIDE_M := [3.0, 10.0]
const SETTLES_S := 0.2
const CLIP_S := 0.35
const GUARD_S := 30.0

var t := T.new("hand_loses_finger_test")
var world := Node3D.new()
var player: Ball
var ball_at := HANGS
var hook: Dress


class Floor:
	func height(_x: float, _z: float) -> float:
		return 0.0

	func drop_point(x: float, z: float, over: float) -> Vector3:
		return Vector3(x, over, z)


# The game's dress, with the planted faults in it.
class Dress extends HeroAssets:
	# While he plays his clips and signs.
	var moving := false

	func _at_ball(warden: Warden) -> bool:
		return T.plant_active("--plant-from-afar") or super(warden)

	func _fly_piece(warden: Warden, lost: Dictionary) -> void:
		if not T.plant_active("--plant-no-piece"):
			super(warden, lost)

	func _keep_torn(rec: Dictionary) -> void:
		if not (moving and T.plant_active("--plant-comes-back")):
			super(rec)
			return
		var skel: Skeleton3D = rec.skeleton
		for entry: Dictionary in rec.lost:
			if entry.has("torn"):
				var joint: int = entry.torn
				skel.set_bone_pose_scale(joint, Vector3.ONE)


# Reads the bones once everything in the picture has taken its place.
class Watch extends Node:
	var skel: Skeleton3D
	var torn: Array[int] = []
	var largest := 0.0
	var seen := 0

	func _init() -> void:
		process_priority = 1000

	func _process(_delta: float) -> void:
		for bone in torn:
			seen += 1
			largest = maxf(largest, skel.get_bone_global_pose(bone).basis.x.length())


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	root.add_child(world)
	var events := Events.new()
	world.add_child(events)
	var tuning := Tuning.new()
	player = Ball.new()
	world.add_child(player)
	player.setup(tuning, events, HANGS)
	player.source = Intent.Scripted.new()
	var camera := ChaseCamera.new()
	world.add_child(camera)
	camera.setup(player, tuning)
	hook = Dress.new()
	world.add_child(hook)
	var rate := Engine.physics_ticks_per_second
	# A planted fault shows at the first finger.
	var planted := not T.own_words().is_empty()
	for mounting: String in ["spires"] if planted else ["spires", "under_island"]:
		await _torn(mounting, FINGERS.size() if mounting == "spires" and not planted else 1)
		await _afar(mounting)
	Engine.physics_ticks_per_second = rate
	world.queue_free()
	await process_frame
	await process_frame
	quit(t.verdict())


# He loses so many fingers to a ball beside him.
func _torn(mounting: String, count: int) -> void:
	var warden := _warden(mounting)
	await _wait(SETTLES_S)
	var rec := hook.warden_of(warden)
	var skel: Skeleton3D = rec.skeleton
	var watch := Watch.new()
	watch.skel = skel
	world.add_child(watch)
	var lost: Array[int] = []
	var _ok := t.check(mounting + ": before the blow every finger is solid", _unlike(warden, skel, lost, false) == ""
		and _unlike(warden, skel, lost, true) == "", _unlike(warden, skel, lost, false) + _unlike(warden, skel, lost, true))
	for n in count:
		Engine.physics_ticks_per_second = RATES[n]
		var finger: int = FINGERS[n]
		var id := "%s, %d Hz, finger %d" % [mounting, RATES[n], finger]
		await _blow(warden, NEAR_M)
		lost.append(finger)
		await _flies(id, warden, rec, n)
		await _wait(SETTLES_S)
		_solid(id, warden, skel, lost)
		for joint: int in OUTER:
			watch.torn.append(skel.find_bone("Finger%d_%d" % [finger, joint]))
		watch.largest = 0.0
		watch.seen = 0
		hook.moving = true
		var moved := await _moves(warden, rec)
		hook.moving = false
		_ok = t.check(id + ": it stays off through every clip and sign", watch.seen > 0 and watch.largest < 0.01 and moved,
			"largest %.3f of its size in %d looks, he moved: %s" % [watch.largest, watch.seen, moved])
		await _wait(SETTLES_S)
		var after := _unlike(warden, skel, lost, false)
		_ok = t.check(id + ": nor is it solid after them", after == "", after)
	watch.free()
	warden.queue_free()
	await process_frame


func _afar(mounting: String) -> void:
	var warden := _warden(mounting)
	await _wait(SETTLES_S)
	var rec := hook.warden_of(warden)
	var skel: Skeleton3D = rec.skeleton
	await _blow(warden, FAR_M)
	var flew := _flying().size()
	await _wait(1.0)
	var none: Array[int] = []
	var wrong := _unlike(warden, skel, none, false) + _unlike(warden, skel, none, true)
	var size := INF
	for joint: int in OUTER:
		size = minf(size, skel.get_bone_global_pose(skel.find_bone("Finger%d_%d" % [FINGERS[0], joint])).basis.x.length())
	var _ok := t.check("%s, ball far off, finger %d: it hangs on him, is solid and none flies" % [mounting, FINGERS[0]],
		warden.chunks_lost() == 1 and flew == 0 and size > 0.9 and wrong == "",
		"%d lost, %d flew, %.2f of its size%s" % [warden.chunks_lost(), flew, size, wrong])
	warden.queue_free()
	await process_frame


# One blow takes one piece, with so much air between him and the ball.
func _blow(warden: Warden, air_m: float) -> void:
	ball_at = warden.global_position + Vector3.RIGHT * 50.0
	for i in 4:
		var at := warden.nearest_point(ball_at)
		ball_at = at + (ball_at - at).normalized() * (Tuning.RADIUS + air_m)
	await _wait(SETTLES_S)
	# A blow in the step that opens his guard takes nothing.
	warden.open_guard(GUARD_S)
	await _tick()
	warden.apply_posture_hit(warden.judge_hit("ram", 30.0, false, 9))
	await process_frame
	await process_frame


func _flies(id: String, warden: Warden, rec: Dictionary, n: int) -> void:
	var pieces: Array = rec.get("pieces", [])
	var mesh: Mesh = pieces[n].mesh if n < pieces.size() else null
	var out := _flying()
	var own := false
	if out.size() == 1 and mesh != null:
		own = out[0].find_children("*", "MeshInstance3D", true, false).any(func(view: MeshInstance3D) -> bool:
			return view.mesh == mesh and view.is_visible_in_tree())
	# A finger's two outer bones are some five metres long.
	var long := mesh.get_aabb().get_longest_axis_size() if mesh != null else 0.0
	await _wait(BESIDE_S[0])
	var least := INF
	var most := 0.0
	for i in roundi((BESIDE_S[1] - BESIDE_S[0]) * Engine.physics_ticks_per_second):
		await _tick()
		for piece: Node3D in _flying():
			var apart := piece.global_position.distance_to(player.shown_position())
			least = minf(least, apart)
			most = maxf(most, apart)
	var _ok := t.check(id + ": that finger flies beside the ball", warden.chunks_lost() == n + 1 and own and long > 3.0 and long < 8.0
		and least > BESIDE_M[0] and most < BESIDE_M[1],
		"%d lost, %d flew, its own: %s, %.1f m long, %.1f to %.1f m from the ball" % [warden.chunks_lost(), out.size(), own, long, least, most])


func _solid(id: String, warden: Warden, skel: Skeleton3D, lost: Array[int]) -> void:
	for part: Dictionary in warden._solid._parts:
		var bone: int = part.bone
		if not _is_lost(skel.get_bone_name(bone), lost):
			continue
		if T.plant_active("--plant-solid-stays"):
			var owner: int = part.owner
			warden.shape_owner_set_disabled(owner, false)
		if T.plant_active("--plant-nearest-stays"):
			part.gone = false
	var wrong := _unlike(warden, skel, lost, false)
	var _ok := t.check(id + ": a ball meets the fingers he has and none he lost", wrong == "", wrong)
	wrong = _unlike(warden, skel, lost, true)
	_ok = t.check(id + ": his nearest point is on the fingers he has and on none he lost", wrong == "", wrong)


# The bones of his fingers that are solid and should not be, or the other way round. Asks for his nearest point or for his shapes.
func _unlike(warden: Warden, skel: Skeleton3D, lost: Array[int], nearest: bool) -> String:
	var wrong := ""
	for part: Dictionary in warden._solid._parts:
		var bone: int = part.bone
		var name := skel.get_bone_name(bone)
		if not name.begins_with("Finger"):
			continue
		var owner: int = part.owner
		var middle := warden.global_transform * warden.shape_owner_get_transform(owner).origin
		var there := warden.nearest_point(middle).distance_to(middle) < 0.01 if nearest else not warden.is_shape_owner_disabled(owner)
		if there == _is_lost(name, lost):
			wrong += " " + name
	return wrong


func _is_lost(bone: String, lost: Array[int]) -> bool:
	return lost.any(func(finger: int) -> bool: return OUTER.any(func(joint: int) -> bool: return bone == "Finger%d_%d" % [finger, joint]))


# Every clip he has, then every sign. Says whether the clips turned the finger's root and the signs the fingers left.
func _moves(warden: Warden, rec: Dictionary) -> bool:
	var skel: Skeleton3D = rec.skeleton
	var players: Array = rec.players
	var clips: AnimationPlayer = players[0]
	var root_bone := skel.find_bone("Finger0_0")
	var played := 0
	for clip in clips.get_animation_list():
		clips.play(clip)
		await _wait(0.05)
		played += int(clips.current_animation == clip)
		await _wait(CLIP_S)
	clips.play("idle")
	await _wait(CLIP_S)
	var driver: Object = warden.mount_driver
	var mind := driver as WardenMind
	if warden.mounting != "spires":
		return played == clips.get_animation_list().size()
	var still := skel.get_bone_pose_rotation(root_bone)
	var turned := 0
	for what: int in MindGestures.BODY:
		var most := 0.0
		for i in ceili(MindGestures.SECONDS * Engine.physics_ticks_per_second):
			mind.show_sign(what, float(i) / Engine.physics_ticks_per_second)
			await _tick()
			most = maxf(most, skel.get_bone_pose_rotation(root_bone).angle_to(still))
		turned += int(most > 0.1)
	mind.show_sign(0, 0.0)
	# With his last finger gone no sign moves one.
	return played == clips.get_animation_list().size() and (turned == MindGestures.BODY.size() or warden.chunks_left() == 0)


func _flying() -> Array[Node]:
	return hook.get_children().filter(func(node: Node) -> bool: return node is WonPieces and not node.is_queued_for_deletion())


func _wait(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await _tick()


# The ball hangs where it was put.
func _tick() -> void:
	player.reset_to(ball_at, Vector3.ZERO)
	await physics_frame


# He strikes at nobody here, so he moves only when the test says so.
func _warden(mounting: String) -> Warden:
	var warden := Warden.new()
	world.add_child(warden)
	warden.setup(player, Floor.new(), world, func() -> bool: return false, 1.0,
		{"family": "mind", "stage": 6 if mounting == "spires" else 5, "mounting": mounting, "harpoon_anchor": true})
	warden.global_position = HANGS
	return warden
