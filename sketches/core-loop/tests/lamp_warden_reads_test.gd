# smoke: solo timeout=300s fixed-fps=120
extends SceneTree

# What the Lamp Warden's fight tells a newcomer without a word. A blow on him while his cage is shut has no look of a hit
# and rings the cage; one on the open Warden breaks him, and the ball that leans on him just after is not told no. His cage falls
# open before he can be struck and shuts again. Of two lit tubes one is pointed out, and it stays so while the ball swings
# between them, until the ball is clearly at the other. The first choice is the one the ball rolls towards. A mouth that
# gives no answer has torn strips before it; they hold nothing, and part for a ball that comes anyway. And the torn plate's lid lies flat. Beaten, he lies beside the plate on the rising floor until the stage goes.
# PLANT --plant-never-shut -> [60 Hz: a blow on the shut Warden is refused]
# PLANT --plant-mark-jumps -> [60 Hz, 3 pieces: the mark stays on its tube while the ball swings]
# PLANT --plant-no-curtain -> [60 Hz, 3 pieces: strips hang in the dark mouth]
# PLANT --plant-goes -> [5.0 s after the last blow he still lies there]
# PLANT --plant-stuck -> [and four seconds after it they may come]
# PLANT --plant-solid -> [and gave it no push]
# PLANT --plant-column -> [his scrap lies scattered, and all of it where it flies after the ball]
# PLANT --plant-in-hut -> [he lies clear of every hut]
# PLANT --plant-sinks -> [5.0 s: on the floor, neither over it nor sunk in it]
# Evidence limit: the blows are struck by the test and the ball is placed. How it looks is for the drawn run
# (scripts/caisson-moments.mjs reads).

const LIES_WATCHED_S := 12.0
# From the middle of a hut to its farthest corner, and room beside it.
const HUT_M := 5.0
# Planted faults of his fall. Such a run leaves out the rounds before it, which take minutes and ask nothing about it.
const IN_HIS_FALL: Array[String] = ["--plant-goes", "--plant-stuck", "--plant-solid", "--plant-column", "--plant-in-hut", "--plant-sinks"]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ScreenCards := preload("res://src/core/screen_cards.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("lamp_warden_reads_test")
var _game
var _warden
var _fight
var _refused := 0
# Where scrap lay before the last blow: small machines that died in his bowl leave theirs, and it is not his.
var _lay_before: Dictionary[Vector2, bool] = {}


func _initialize() -> void:
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	var locks := StageLocks.active
	StageLocks.active = false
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
	for i in 2000:
		await physics_frame
		if i > 40 and _game.ctx.terrain.is_ready(4):
			break
	_warden = _game.flow.warden
	for i in 900:
		if _warden.mount_driver.caisson != null:
			break
		await physics_frame
	_fight = _warden.mount_driver.caisson
	var rate := Engine.physics_ticks_per_second
	if t.check("the park uses the caisson", _fight != null):
		if T.plant_active("--plant-never-shut"):
			_warden.spec.erase("is_shut")
		if T.plant_active("--plant-mark-jumps"):
			_fight.point_gain = 0.0
		if T.plant_active("--plant-no-curtain"):
			_fight.rig.hangs_curtains = false
		_game.events.strike_deflected.connect(func(enemy: Node3D, _kind: String, _punch: float, _plating: float) -> void:
			_refused += int(enemy == _warden))
		await _pass(0.1)
		var sides: Array = _fight.cage.find_children("CageSide*", "MeshInstance3D", true, false)
		t.check("his cage is there before the first blow", sides.size() == 6
			and sides.all(func(side: MeshInstance3D) -> bool: return side.global_transform.is_finite() and side.is_visible_in_tree()))
		for hz in [] if IN_HIS_FALL.any(T.plant_active) else [60, 90, 120]:
			Engine.physics_ticks_per_second = hz
			await _shut_and_open(hz)
			for left in [3, 2]:
				await _one_mark(hz, left)
		_lid()
		await _anew()
		await _lies(120)
	Engine.physics_ticks_per_second = rate
	StageLocks.active = locks
	_game.free()
	quit(t.verdict())


func _shut_and_open(hz: int) -> void:
	var cage = _fight.cage
	_fight.rig.drain(4)
	_fight.lose(4)
	_warden.posture_model().chunks = 4
	_at_rest(_fight.centre + Vector3(0, 2, 26))
	await _pass(1.5)
	t.eq("%d Hz: his cage stands shut" % hz, cage.open_share(), 0.0)
	var hp: float = _warden.hp
	_refused = 0
	_strike()
	t.check("%d Hz: a blow on the shut Warden is refused" % hz, _refused == 1 and _warden.hp == hp and _warden.chunks_left() == 4,
		"%d refused, %d pieces left" % [_refused, _warden.chunks_left()])
	t.check("%d Hz: and the cage rings" % hz, cage.ringing())
	await _pass(1.0)
	t.check("%d Hz: once" % hz, not cage.ringing())
	_warden.open_guard(3.0)
	await _pass(0.3)
	t.eq("%d Hz: his cage is down when he can be struck" % hz, cage.open_share(), 1.0)
	_refused = 0
	_strike()
	t.check("%d Hz: a blow on the open Warden breaks him" % hz, _refused == 0 and _warden.chunks_left() == 3, "%d pieces left" % _warden.chunks_left())
	await _pass(0.1)
	_strike()
	t.check("%d Hz: the ball that has just broken him is not told no" % hz, not cage.ringing())
	await _pass(1.5)
	t.eq("%d Hz: then the cage is shut again" % hz, cage.open_share(), 0.0)


# The ball swings across the line on which both mouths are equally far, then goes to the mouth that is not pointed out.
func _one_mark(hz: int, left: int) -> void:
	var label := "%d Hz, %d pieces" % [hz, left]
	_fight.rig.drain(left)
	_warden.posture_model().chunks = left
	_fight.lose(left)
	_at_rest(_fight.centre + Vector3(0, 2, 10))
	await _pass(1.2)
	if not t.check(label + ": two tubes are lit", _fight.lit >= 0 and _fight.alternate >= 0 and _fight.lit != _fight.alternate):
		return
	var dark := 3 - int(_fight.lit) - int(_fight.alternate)
	t.check(label + ": strips hang in the dark mouth", _fight.rig.curtained[dark] == 1.0 and _fight.rig.curtains[dark].all(func(half): return half.is_visible_in_tree()))
	t.check(label + ": the lit ones are free", _fight.rig.curtained[_fight.lit] == 0.0 and _fight.rig.curtained[_fight.alternate] == 0.0)
	t.eq(label + ": the strips hold nothing", _fight.rig.curtains[dark].filter(func(half): return not half.find_children("*", "CollisionObject3D", true, false).is_empty()).size(), 0)
	_at_rest(_over(_fight.mouth(dark) - _fight.ways[dark].first.z * 4.0))
	await _pass(0.45)
	t.eq(label + ": they part for a ball that comes anyway", _fight.rig.curtained[dark], 0.0)
	_at_rest(_fight.centre + Vector3(0, 2, 10))
	await _pass(0.8)
	t.eq(label + ": and hang again behind it", _fight.rig.curtained[dark], 1.0)
	var here: Vector3 = _fight.mouth(_fight.lit)
	var there: Vector3 = _fight.mouth(_fight.alternate)
	var across := (there - here).slide(Vector3.UP).normalized()
	var middle := (here + there) * 0.5
	for choice: int in [_fight.lit, _fight.alternate]:
		var to: Vector3 = _fight.mouth(choice) - middle
		_game.player.reset_to(_over(middle), to.slide(Vector3.UP).normalized() * 30.0)
		_fight.pointed = -1
		await physics_frame
		await physics_frame
		t.eq(label + ": the first choice is where the ball rolls", _marked(), choice)
	var seen := []
	for swing in 8:
		_at_rest(_over(middle + across * (8.0 if swing % 2 == 0 else -8.0)))
		await _pass(0.15)
		seen.append(_marked())
	var jumps := range(1, seen.size()).filter(func(i: int) -> bool: return seen[i] != seen[i - 1]).size()
	t.eq(label + ": the mark stays on its tube while the ball swings", jumps, 0)
	# Rolling to and fro over the middle it never changes; from mouth to mouth it changes once for each way at most.
	var near := []
	var far := []
	for way in 6:
		near.append(await _changes(middle, across * (1.0 if way % 2 == 0 else -1.0), 6.0))
	for way in 6:
		far.append(await _changes(middle, across * (1.0 if way % 2 == 0 else -1.0), here.distance_to(there) * 0.5 - 5.0))
	t.check(label + ": nor while it rolls to and fro over the middle", near.all(func(n: int) -> bool: return n == 0), str(near))
	t.check(label + ": from mouth to mouth it changes no more than once a way", far.all(func(n: int) -> bool: return n == 0 or n == 1), str(far))
	var other: int = _fight.alternate if _marked() == _fight.lit else _fight.lit
	# 11 m before its mouth, 35 m from the other's. The mouths of two lit tubes can stand less than 40 m apart.
	_at_rest(_over(_fight.mouth(other).lerp(_fight.centre, 0.25)))
	await _pass(0.15)
	t.eq(label + ": a ball clearly at the other one moves it", _marked(), other)


# How often the mark changes, tick by tick, while the ball rolls once over the middle, `reach` to either side of it.
# -1 for a ball that never got across.
func _changes(middle: Vector3, way: Vector3, reach: float) -> int:
	_game.player.reset_to(_on_top(middle - way * reach), way * 18.0)
	await physics_frame
	await physics_frame
	var last: int = _fight.pointed
	var changes := 0
	for i in 4 * Engine.physics_ticks_per_second:
		_game.run.hp = 100000.0
		await physics_frame
		changes += int(_fight.pointed != last)
		last = _fight.pointed
		if (_game.player.shown_position() - middle).dot(way) >= reach:
			return changes
	return -1


# The tube the one mark is at.
func _marked() -> int:
	var marks: Array = _fight.targets(_warden)
	if marks.size() != 1:
		return -1
	var at: Vector3 = marks[0]["at"]
	return _fight.lit if at.distance_to(_fight.mouth(_fight.lit)) < at.distance_to(_fight.mouth(_fight.alternate)) else _fight.alternate


# Beaten, he is thrown beside the plate and stays there, on the floor that rises under him, with nobody looking at him.
func _lies(hz: int) -> void:
	Engine.physics_ticks_per_second = hz
	var body := _warden.get_node_or_null("HeroWarden") as Node3D
	if not t.check("he wears his body", body != null):
		return
	var rig = _fight.rig
	if T.plant_active("--plant-goes"):
		_warden.spec["lies_s"] = 4.5
	if T.plant_active("--plant-sinks"):
		_warden.spec["resting_place"] = Callable()
	if T.plant_active("--plant-column"):
		_warden.spec["resting_place"] = Callable()
	if T.plant_active("--plant-stuck"):
		rig.falls_s = INF
	t.check("no card is held back while he fights", rig.is_in_group(ScreenCards.FALLING) and not rig.falling())
	_at_rest(_fight.centre + Vector3(0, 2, 30))
	_warden.open_guard(3.0)
	await _pass(0.1)
	for blow in 9:
		if _warden.chunks_left() == 1:
			break
		_strike()
		await _pass(0.3)
		_warden.open_guard(3.0)
	# The ball lies just where he comes down.
	var spot: Vector3 = rig.resting_place(_box(body).get_center())
	_at_rest(_over(spot))
	await _pass(0.1)
	_lay_before.clear()
	for piece: Dictionary in _loose_scrap():
		_lay_before[_flat(piece["rest"])] = true
	_strike()
	if T.plant_active("--plant-solid"):
		_wall(body)
	var worst := 0.0
	var before: Vector3 = _game.player.body().linear_velocity
	for i in roundi(1.2 * hz):
		await _pass(1.0 / hz)
		var now: Vector3 = _game.player.body().linear_velocity
		worst = maxf(worst, ((now - before) * Vector3(1, 0, 1)).length())
		before = now
		if i == roundi(0.1 * hz):
			t.check("from the last blow on the cards wait", rig.falling())
	t.check("he came down where the ball lies", _box(body).grow(1.0).has_point(_game.player.shown_position()))
	t.check("and gave it no push", worst < 1.0, "%.2f m/s in one tick" % worst)
	for at_s: float in [1.2, 5.0, LIES_WATCHED_S]:
		if at_s > 1.2:
			await _pass(at_s - (1.2 if at_s == 5.0 else 5.0))
		else:
			# Asked while it lies: the ball rolls on by itself, and once he is beaten it draws scrap in from 18 m.
			_scattered()
		if not t.check("%.1f s after the last blow he still lies there" % at_s, is_instance_valid(body) and body.is_visible_in_tree()):
			return
		if at_s >= 4.0:
			t.check("and four seconds after it they may come", not rig.falling())
		var box := _box(body)
		var middle := box.get_center()
		var floor_y := maxf(_game.ctx.terrain.height(middle.x, middle.z), rig.surface)
		var off: Vector3 = (middle - _fight.centre) * Vector3(1, 0, 1)
		t.check("%.1f s: on the floor, neither over it nor sunk in it" % at_s, absf(box.position.y - floor_y) < 1.2,
			"%.2f m over it, %.1f m high" % [box.position.y - floor_y, box.size.y])
		t.check("%.1f s: beside the plate" % at_s, off.length() > 16.0 and off.length() < 25.0, "%.1f m from its middle" % off.length())
	_clear_of_huts(_box(body))
	await _ways_out(body)


func _clear_of_huts(box: AABB) -> void:
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_sinkhole.json"))
	var huts: Array = map["home_rows"].filter(func(row: Dictionary) -> bool: return row.has("post")).map(func(row: Dictionary) -> Vector2: return Vector2(row["post"]["at"][0], row["post"]["at"][1]))
	if T.plant_active("--plant-in-hut"):
		huts.append(Vector2(box.get_center().x + 5.0, box.get_center().z))
	var flat := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
	var near: float = huts.map(func(at: Vector2) -> float: return at.distance_to(at.clamp(flat.position, flat.end))).min()
	t.check("he lies clear of every hut", near > HUT_M, "%.1f m from the nearest of %d" % [near, huts.size()])


# How far to both sides of the line it was thrown along his scrap lies. What build.gd draws after the ball ends 8 m from it.
func _scattered() -> void:
	var line: Array = _game.build.warden_line()
	var way: Vector3 = ((line[1] - line[0]) * Vector3(1, 0, 1)).normalized()
	var off := []
	for piece: Dictionary in _loose_scrap():
		if _lay_before.has(_flat(piece["rest"])):
			continue
		var from: Vector3 = (piece["rest"] - line[0]) * Vector3(1, 0, 1)
		var along := clampf(from.dot(way), 0.0, line[0].distance_to(line[1]))
		if from.length() < 40.0 and from.distance_to(way * along) < 12.0:
			off.append(from.distance_to(way * along))
	off.sort()
	@warning_ignore("integer_division")
	var middle: float = off[off.size() / 2] if not off.is_empty() else 0.0
	t.check("his scrap lies scattered, and all of it where it flies after the ball", off.size() > 40 and middle > 1.8 and off.back() <= 8.0,
		"%d pieces, half of them more than %.1f m off, the farthest %.1f m" % [off.size(), middle, off.back() if not off.is_empty() else 0.0])


func _loose_scrap() -> Array[Dictionary]:
	return _game.build.scrap.loose()


static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


# A fight begun anew holds nothing back either, however far the last fall had come.
func _anew() -> void:
	var rig = _fight.rig
	_fight.lose(0)
	await _pass(0.6)
	t.check("with the last blow his cage is gone", not _fight.cage.visible)
	_fight.lose(4)
	await _pass(0.1)
	t.check("a fight begun anew has it again", _fight.cage.is_visible_in_tree() and _fight.cage.scale == Vector3.ONE)
	rig.drain(0)
	t.check("a fall begins with the last piece", rig.falling())
	rig.drain(4)
	t.check("a fight begun anew holds no card back", not rig.falling())


# From his middle the ball rolls out on every side, also between him and the wall of the bowl.
func _ways_out(body: Node3D) -> void:
	var middle := _box(body).get_center()
	var slowest := 0.0
	for k in 8:
		var out := Vector3.BACK.rotated(Vector3.UP, TAU * k / 8.0)
		var from := Vector3(middle.x, maxf(_game.ctx.terrain.height(middle.x, middle.z), _fight.rig.surface) + 1.3, middle.z)
		_game.player.reset_to(from, out * 10.0)
		var took := 0.0
		while took < 3.0 and _box(body).grow(1.0).has_point(_game.player.shown_position()):
			await _pass(0.05)
			took += 0.05
		slowest = maxf(slowest, took)
	t.check("the ball gets out from him on every side within three seconds", slowest < 3.0, "%.2f s" % slowest)


# The planted fault: a wreck that is solid.
func _wall(body: Node3D) -> void:
	var solid := AnimatableBody3D.new()
	solid.sync_to_physics = false
	solid.collision_layer = 1
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = 5.0
	solid.add_child(shape)
	body.add_child(solid)


func _box(body: Node3D) -> AABB:
	var out := AABB(body.global_position, Vector3.ZERO)
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if part.is_visible_in_tree():
			out = out.merge(part.global_transform * part.get_aabb())
	return out


func _lid() -> void:
	_fight.rig.drain(1)
	var plates: Array = _fight.rig.deck.find_children("KnockPlate", "MeshInstance3D", true, false).filter(func(plate: MeshInstance3D) -> bool:
		return plate.is_visible_in_tree())
	t.eq("one plate lies in the floor", plates.size(), 1)
	t.check("nothing on it stands up like a ramp", (plates[0].global_transform * plates[0].get_aabb()).size.y < 1.0)


func _strike() -> void:
	_warden.fleet.combat.strike(_warden, "ram", 60.0)


# The same on whatever is solid there: the rock bank of a tube can reach under the start.
func _on_top(at: Vector3) -> Vector3:
	var low := _over(at)
	var ray := PhysicsRayQueryParameters3D.create(low + Vector3.UP * 6.0, low + Vector3.DOWN * 3.0)
	ray.exclude = [_game.player.body().get_rid()]
	var hit: Dictionary = _game.get_world_3d().direct_space_state.intersect_ray(ray)
	return low if hit.is_empty() else Vector3(low.x, maxf(low.y, hit["position"].y + 1.3), low.z)


func _over(at: Vector3) -> Vector3:
	return _game.ctx.terrain.drop_point(at.x, at.z, 1.3)


func _at_rest(at: Vector3) -> void:
	_game.player.reset_to(at, Vector3.ZERO)


func _pass(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		_game.run.hp = 100000.0
		await physics_frame
