# smoke: solo timeout=300s fixed-fps=60
extends SceneTree

# Whoever breaks the Lamp Warden out of a real flight sees him go down. Once through each tube the ball flies into him with his
# last piece on him: he is driven on ahead, comes down beside the ball's way and lies there, clear of hut, gates and rock.
# PLANT --plant-behind -> [he is in the picture while he falls]
# PLANT --plant-on-the-way -> [nothing of him lies on the ball's way]
# PLANT --plant-in-rock -> [no torn cell lies in rock]
# PLANT --plant-few -> [more than six cells tore off]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")

const FALLS_S := 1.5
# His middle is in the picture this long. When he always fell to one place it was 0.15, 0.40 and 0.13 seconds.
const SEEN_S := 0.8
const PICTURE := 16.0 / 9.0
const HUT_M := 5.0
const GATE_M := 12.0
const WAY_M := 2.0
const IN_ROCK_M := 0.6

var t := T.new("warden_fall_seen_test")
var _game
var _fight
var _warden


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	StageLocks.active = false
	for tube in 3:
		await _flight(tube)
	quit(t.verdict())


func _pass(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		_game.run.hp = _game.run.max_hp
		await physics_frame


func _begin() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(4, Vector3.ZERO, false)
	for i in 3000:
		await physics_frame
		if i > 40 and _game.ctx.terrain.is_ready(4):
			break
	_warden = _game.flow.warden
	for i in 900:
		if _warden.mount_driver.caisson != null:
			break
		await physics_frame
	_fight = _warden.mount_driver.caisson


func _flight(tube: int) -> void:
	await _begin()
	var label := "tube %d: " % tube
	var rec: Dictionary = _game.presentation.hero_assets.warden_of(_warden)
	_game.player.reset_to(_game.ctx.terrain.drop_point(_fight.centre.x, _fight.centre.z + 22.0, 1.4), Vector3.ZERO)
	await _pass(1.0)
	for i in 30:
		if _warden.chunks_left() == 1:
			break
		_warden.open_guard(4.0)
		_warden.fleet.combat.strike(_warden, "ram", 60.0)
		await _pass(0.3)
	await _pass(1.5)
	var rig = _fight.rig
	if T.plant_active("--plant-behind"):
		_warden.spec["resting_place"] = func(_struck: Vector3, _ball: Vector3, _flies: Vector3) -> Vector3: return rig.global_position + Vector3(-21, 0, -9)
	if T.plant_active("--plant-on-the-way"):
		_warden.spec["resting_place"] = func(_struck: Vector3, ball: Vector3, flies: Vector3) -> Vector3: return ball + flies.slide(Vector3.UP).normalized() * 28.0
	if T.plant_active("--plant-in-rock"):
		_warden.spec["resting_clear"] = Callable()
		_warden.spec["resting_place"] = func(_struck: Vector3, _ball: Vector3, _flies: Vector3) -> Vector3: return rig.global_position + Vector3(-31, 0, 4)
	_fight.lit = tube
	var way = _fight.ways[tube]
	var lip: Transform3D = way.frame(way.total - 14.0)
	_game.camera.snap(lip.basis.z.slide(Vector3.UP).normalized())
	_game.player.reset_to(lip.origin + lip.basis.y * way.lift(way.total - 14.0), lip.basis.z * 30.0)
	_game.player.source.hold = {"move": Vector2(0, 1)}
	for i in 6 * Engine.physics_ticks_per_second:
		await _pass(1.0 / Engine.physics_ticks_per_second)
		if not is_instance_valid(_warden) or _warden.is_dead():
			break
	for i in 3:
		await process_frame
	if not t.check(label + "the ball flew into him and broke him", rec.has("lain")):
		_game.free()
		return
	var ball: Vector3 = _game.player.ball_position()
	var line: Vector3 = _game.player.body().linear_velocity.slide(Vector3.UP).normalized()
	var seen := 0.0
	var before: float = rec.lain
	while rec.lain < FALLS_S:
		await process_frame
		_game.run.hp = _game.run.max_hp
		if _in_picture(rec.wreck.middle()):
			seen += rec.lain - before
		before = rec.lain
	t.check(label + "he is in the picture while he falls", seen > SEEN_S, "%.2f s of the first %.1f" % [seen, FALLS_S])
	await _pass(2.0)
	_lies(label, rec, ball, line)
	_game.free()
	await physics_frame


func _in_picture(at: Vector3) -> bool:
	var lens := root.get_camera_3d()
	var off := lens.global_transform.affine_inverse() * at
	var high := tan(deg_to_rad(lens.fov) * 0.5) * -off.z
	return off.z < 0.0 and absf(off.y) < high and absf(off.x) < high * PICTURE


func _lies(label: String, rec: Dictionary, ball: Vector3, line: Vector3) -> void:
	var at: Vector3 = rec.wreck.middle()
	var solid: Array[String] = []
	var on_way := INF
	var torn: Array = rec.cells.filter(func(cell: Dictionary) -> bool: return cell.tears)
	if T.plant_active("--plant-few"):
		torn.resize(4)
	var space := root.world_3d.direct_space_state
	var skel: Skeleton3D = rec.skeleton
	for bone in skel.get_bone_count():
		var pose := skel.global_transform * skel.get_bone_global_pose(bone)
		if skel.get_bone_name(bone).begins_with("Cell") and pose.basis.get_scale().x > 0.05:
			var off := (pose.origin - ball).slide(Vector3.UP)
			if off.dot(line) > 0.0:
				on_way = minf(on_way, off.slide(line).length())
	for cell: Dictionary in torn:
		var here: Vector3 = (skel.global_transform * skel.get_bone_global_pose(cell.bone)).origin
		var ray := PhysicsRayQueryParameters3D.create(here + Vector3.UP * 15.0, here + Vector3.DOWN * 3.0, 1)
		var hit := space.intersect_ray(ray)
		if not hit.is_empty() and hit.collider is StaticBody3D and hit.position.y > _fight.rig.floor_at(here.x, here.z) + IN_ROCK_M:
			solid.append("%s %.1f m" % [skel.get_bone_name(cell.bone), hit.position.y - _fight.rig.floor_at(here.x, here.z)])
	t.check(label + "nothing of him lies on the ball's way", on_way > WAY_M, "%.1f m beside it" % on_way)
	t.check(label + "no torn cell lies in rock", solid.is_empty(), ", ".join(solid))
	t.check(label + "more than six cells tore off", torn.size() > 6, "%d" % torn.size())
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_sinkhole.json"))
	var near := INF
	for row: Dictionary in map["home_rows"]:
		if row.has("post"):
			near = minf(near, Vector2(row["post"]["at"][0] - at.x, row["post"]["at"][1] - at.z).length())
	t.check(label + "he lies clear of every hut", near > HUT_M + 4.0, "%.1f m" % near)
	var gate := INF
	for slot: Dictionary in _game.ctx.terrain.map().gate_slots:
		gate = minf(gate, slot["at"].distance_to(Vector2(at.x, at.z)))
	t.check(label + "and of every gate", gate > GATE_M, "%.1f m" % gate)
