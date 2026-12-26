# smoke: solo timeout=2100s fixed-fps=60
extends SceneTree

# Whoever breaks the Lamp Warden out of a real flight sees him go down. The ball rolls into a tube at its mouth, rides all of it
# and flies into him with his last piece on him, through each tube, with four ways to hold the stick after it, at 60, 90 and 120
# steps a second. He crashes in the picture and lies beside the ball's way, clear of hut, gates and rock.
# The third tube turns half round, so whoever does not turn his view looks back at him when the ball is thrown out, and that is
# how it is played with the keys. There the view is left as it was, and in other rides it is turned part of the way or all of it.
# A moment only counts if his middle is in the picture, he is solid there and large enough to be read.
# The last piece always lights the third tube, so that is where the player meets this, and there it holds for every ball. Behind
# the other two the wall is near and some balls catch up with him: there most of them have to see him crash.
# Every ride has its number, so it goes the same way each time. A ball that misses him rides once more with the next number.
# -- --tubes=2 --hz=60 --seed=5 rides only those, with other numbers.
# PLANT --plant-old-place -> [he is seen for a second]
# PLANT --plant-no-lens -> [he is seen for a second]
# PLANT --plant-thin -> [he goes through nothing solid]
# PLANT --plant-clear -> [he is seen for a second]
# PLANT --plant-on-the-way -> [nothing of him lies on the ball's way]
# PLANT --plant-in-rock -> [no torn cell lies in rock]
# PLANT --plant-few -> [more than six cells tore off]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Wreck := preload("res://src/presentation/warden_wreck.gd")
const T := preload("res://tests/support/t.gd")

const STICKS: Array[Vector2] = [Vector2(0, 1), Vector2(-1, 0.3), Vector2(1, 0.3), Vector2.ZERO]
const LAST_TUBE := 2
# Degrees from the ball's way out, to both sides. AS_IT_WAS leaves the view alone.
const AS_IT_WAS := -1000
const VIEWS: Array[int] = [0, 30, 60, 90, 135, 180, -135, -90, -60, -30]
const FALLS_S := 1.5
const SEEN_S := 1.0
# He lies about this high, and has to be at least this share of the picture's height.
const HIGH_M := 5.6
const READ := 0.1
const FASTEST := 80.0
const PICTURE := 16.0 / 9.0
const RIDE_S := 25.0
# He is hit within this time after the ball left the tube, or not at all.
const FLIES_S := 4.0
const ROLLS_IN_MPS := 14.0
# With the stick held aside some balls miss him.
const HITS := 6
const MOST := 0.8
const FIRST_NUMBER := 11
const HUT_M := 5.0
const GATE_M := 12.0
const WAY_M := 2.0
const IN_ROCK_M := 0.6
const BODY_M := 1.8
const STAYS := 0.05

var t := T.new("warden_fall_seen_test")
var _number := FIRST_NUMBER
var _crashes := {}
var _game
var _fight
var _warden


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	StageLocks.active = false
	var before := Engine.physics_ticks_per_second
	var hits := {}
	for hz: int in _asked("--hz=", [60, 90, 120]):
		Engine.physics_ticks_per_second = hz
		for tube: int in _asked("--tubes=", [0, 1, 2]):
			var rides := STICKS.map(func(stick: Vector2) -> Array: return [stick, AS_IT_WAS if tube == LAST_TUBE else 0])
			if tube == LAST_TUBE:
				for i in VIEWS.size():
					rides.append([STICKS[i % STICKS.size()], VIEWS[i]])
			for ride: Array in rides:
				if not ride[1] in _asked("--views=", [ride[1]]):
					continue
				var hit := false
				for again in 2:
					_number = _asked("--seed=", [FIRST_NUMBER])[0] + again
					hit = hit or await _ride(hz, tube, ride[0], ride[1])
				hits[tube] = hits.get(tube, 0) + int(hit)
	Engine.physics_ticks_per_second = before
	for tube: int in hits:
		t.check("tube %d: most balls see him crash" % tube, hits[tube] > 0 and _crashes.get(tube, 0) >= hits[tube] * MOST, "%d of %d" % [_crashes.get(tube, 0), hits[tube]])
		if _asked("--hz=", []).is_empty():
			t.check("tube %d: enough balls hit him" % tube, hits[tube] >= HITS, "%d" % hits[tube])
	await _every_place()
	quit(t.verdict())


func _asked(key: String, all: Array) -> Array:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key):
			return Array(arg.trim_prefix(key).split(",")).map(func(part: String) -> int: return int(part))
	return all


func _pass(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		_game.run.hp = _game.run.max_hp
		await physics_frame


func _begin() -> void:
	seed(_number)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.run.run_seed_override = _number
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


# He has only his last piece on him.
func _to_the_last() -> void:
	_game.camera.snap(Vector3.FORWARD)
	_game.player.reset_to(_game.ctx.terrain.drop_point(_fight.centre.x, _fight.centre.z + 22.0, 1.4), Vector3.ZERO)
	await _pass(1.0)
	for i in 30:
		if _warden.chunks_left() == 1:
			break
		_warden.open_guard(4.0)
		_warden.fleet.combat.strike(_warden, "ram", 60.0)
		await _pass(0.3)
	await _pass(1.5)


func _plant() -> void:
	var rig = _fight.rig
	if T.plant_active("--plant-no-lens"):
		# Only the place that is best for whoever looks along the ball's way.
		_warden.spec["resting_places"] = func(struck: Vector3, ball: Vector3, flies: Vector3) -> PackedVector3Array: return rig.resting_places(struck, ball, flies).slice(0, 1)
	if T.plant_active("--plant-old-place"):
		_warden.spec["resting_places"] = func(_struck: Vector3, _ball: Vector3, _flies: Vector3) -> PackedVector3Array: return [rig.global_position + Vector3(-21, 0, -9)]
	if T.plant_active("--plant-on-the-way"):
		_warden.spec["resting_places"] = func(_struck: Vector3, ball: Vector3, flies: Vector3) -> PackedVector3Array: return [ball + flies.slide(Vector3.UP).normalized() * 28.0]
	if T.plant_active("--plant-in-rock"):
		_warden.spec["resting_clear"] = Callable()
		_warden.spec["resting_places"] = func(_struck: Vector3, _ball: Vector3, _flies: Vector3) -> PackedVector3Array: return [rig.global_position + Vector3(-31, 0, 4)]


func _ride(hz: int, tube: int, stick: Vector2, view: int) -> bool:
	await _begin()
	var label := "tube %d, stick %s, view %s, %d a second: " % [tube, stick, "as it was" if view == AS_IT_WAS else str(view), hz]
	var rec: Dictionary = _game.presentation.hero_assets.warden_of(_warden)
	await _to_the_last()
	_plant()
	_fight.lit = tube
	var way = _fight.ways[tube]
	var at: Vector3 = way.frame(-way.mouth_m + 1.0).origin
	at.y = way.bed(at) + Tuning.RADIUS + 0.16
	_game.camera.snap(way.first.z.slide(Vector3.UP).normalized())
	_game.player.reset_to(at, way.first.z * ROLLS_IN_MPS)
	_game.player.source.hold = {"move": Vector2(0, 1)}
	var flew := false
	var left := roundi(RIDE_S * hz)
	while left > 0:
		left -= 1
		await _pass(1.0 / hz)
		if _fight.flying >= 0 and not flew:
			flew = true
			left = roundi(FLIES_S * hz)
			if view != AS_IT_WAS:
				_game.camera.snap(_game.player.body().linear_velocity.slide(Vector3.UP).normalized().rotated(Vector3.UP, deg_to_rad(view)))
			_game.player.source.hold = {"move": stick}
		if not is_instance_valid(_warden) or _warden.is_dead():
			break
	if is_instance_valid(_warden) and not _warden.is_dead():
		_game.free()
		await physics_frame
		return false
	for i in 3:
		if rec.has("lain"):
			break
		await process_frame
	var ball: Vector3 = _game.player.ball_position()
	var line: Vector3 = _game.player.body().linear_velocity.slide(Vector3.UP).normalized()
	var seen := 0.0
	var before := 0.0
	var crash_seen := false
	var down := false
	var quickest := 0.0
	var was: Vector3 = rec.wreck.middle()
	while rec.lain < FALLS_S:
		var here := _reads(rec)
		if here:
			seen += rec.lain - before
		if rec.wreck.landed and not down:
			down = true
			crash_seen = here
		if rec.lain > before:
			quickest = maxf(quickest, was.distance_to(rec.wreck.middle()) / (rec.lain - before))
		was = rec.wreck.middle()
		before = rec.lain
		await process_frame
		_game.run.hp = _game.run.max_hp
	print("WENT %s thrown %.1f m bears %.1f" % [label, rec.struck_at.distance_to(rec.get("spot", rec.struck_at)), rec.get("bears", 0.0)])
	print("SEEN %s%.2f s of the first %.1f" % [label, seen, FALLS_S])
	if tube == LAST_TUBE:
		t.check(label + "he is seen for a second", seen >= SEEN_S, "%.2f s of the first %.1f" % [seen, FALLS_S])
		t.check(label + "he crashes in the picture", crash_seen, "%.2f s seen" % seen)
	_crashes[tube] = _crashes.get(tube, 0) + int(crash_seen)
	t.check(label + "and gets there without a jump", quickest < FASTEST, "%.0f m/s" % quickest)
	await _pass(2.0)
	_lies(label, rec, ball, line)
	_game.free()
	await physics_frame
	return true


# Whether the player has him before him now: in the picture, solid, and large enough.
func _reads(rec: Dictionary) -> bool:
	var lens := root.get_camera_3d()
	var at: Vector3 = rec.wreck.middle()
	var off := lens.global_transform.affine_inverse() * at
	var high := tan(deg_to_rad(lens.fov) * 0.5) * -off.z
	if off.z >= 0.0 or absf(off.y) > high or absf(off.x) > high * PICTURE:
		return false
	return HIGH_M * 0.5 / off.length() / tan(deg_to_rad(lens.fov) * 0.5) > READ and _solid(rec, off.length())


# None of the paint on his hull is see-through at this distance.
func _solid(rec: Dictionary, off: float) -> bool:
	if T.plant_active("--plant-clear"):
		return false
	var hull: MeshInstance3D = rec.body.find_child("SwarmHive", true, false)
	if hull.transparency > 0.0 or not hull.is_visible_in_tree():
		return false
	for i in hull.mesh.get_surface_count():
		var paint := hull.get_active_material(i) as BaseMaterial3D
		if paint != null and paint.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED and off < paint.distance_fade_max_distance:
			return false
	return true


# Wherever he is struck, whichever way the ball flies and wherever the player looks, there is a place for him, and he goes
# through nothing solid on his way there.
func _every_place() -> void:
	await _begin()
	var rig = _fight.rig
	var space := root.world_3d.direct_space_state
	var lens := Camera3D.new()
	root.add_child(lens)
	lens.fov = root.get_camera_3d().fov
	var tried := 0
	var stays := 0
	var bad: Array[String] = []
	var through: Array[String] = []
	var times := PackedFloat32Array()
	for ring: float in [0.0, 8.0, 15.0]:
		for i in 8 if ring > 0.0 else 1:
			var struck: Vector3 = rig.global_position + Vector3(0, 6, ring).rotated(Vector3.UP, TAU * i / 8)
			for k in 24:
				var flies := Vector3.BACK.rotated(Vector3.UP, TAU * k / 24) * 38.0
				var ball := struck - flies * 0.1
				var looks := flies.normalized().rotated(Vector3.UP, TAU * tried / 7.0)
				lens.look_at_from_position(ball - looks * 9.0 + Vector3.UP * 3.0, ball)
				tried += 1
				rig.resting_places(struck, ball, flies)
				var from := Time.get_ticks_usec()
				var spots: PackedVector3Array = rig.resting_places(struck, ball, flies)
				var goes := Wreck.way_down(space, lens, struck, ball, flies, spots, rig.floor_at)
				times.append((Time.get_ticks_usec() - from) / 1000.0)
				if goes.is_empty():
					stays += 1
					continue
				if T.plant_active("--plant-thin"):
					goes = {"spot": spots[0], "way": flies.normalized(), "bears": 1.0}
				if not rig.clear_at(goes.spot, HUT_M) or goes.spot.y > rig.global_position.y + 8.0:
					bad.append("%s from %s" % [goes.spot, struck])
				if _touches(space, struck, goes):
					through.append("%s to %s" % [struck, goes.spot])
	times.sort()
	print("CHOICE takes %.1f ms, one in ten over %.1f ms, at most %.1f ms" % [times[times.size() / 2], times[times.size() * 9 / 10], times[-1]])
	t.check("there is a free place for him from everywhere", bad.is_empty() and tried > 300, "%d of %d: %s" % [bad.size(), tried, bad.slice(0, 3)])
	t.check("he seldom has to fall where he is", stays <= tried * STAYS, "%d of %d" % [stays, tried])
	t.check("he goes through nothing solid", through.is_empty(), "%d of %d: %s" % [through.size(), tried, through.slice(0, 3)])
	lens.free()
	_game.free()
	await physics_frame


# A ball of his size less what gives way, along the way he goes.
func _touches(space: PhysicsDirectSpaceState3D, struck: Vector3, goes: Dictionary) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = BODY_M
	query.shape = ball
	query.collision_mask = 1
	for i in range(1, 27):
		var on := Wreck.flown(i * 0.05, struck, goes.spot, goes.way, goes.bears)
		var floor_y: float = _fight.rig.floor_at(on.x, on.z)
		if i * 0.05 > Wreck.CRASHES_S:
			on.y = floor_y + BODY_M + 0.8
		query.transform.origin = on
		if on.y - floor_y > BODY_M + 0.4 and space.intersect_shape(query).any(func(hit: Dictionary) -> bool: return hit.collider is StaticBody3D):
			return true
	return false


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
