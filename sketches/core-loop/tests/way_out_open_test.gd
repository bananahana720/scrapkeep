# smoke: solo timeout=1500s fixed-fps=60
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const STAGES := [1, 2, 3, 5]
const RATES := [60, 90, 120]
const WANTED := ["wall", "corner", "post", "drop"]
const PER_KIND := 3
const WATCH_S := 7.0
const LOOK_M := 6.0
const BEARINGS := 24
const APART_M := 14.0
const FALLEN_M := 12.0
const PACK := ["chaser", "chaser", "chaser", "ramp_flipper", "plated_brute"]
const LIFE := 1.0e6
const TURNED := PI / 3.0

var _t := T.new("way_out_open_test")
var _game
var _source := Intent.Scripted.new()
var _hits: Array = []
var _now := 0.0
var _trail: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _arg(key: String, fallback: String) -> String:
	for word in OS.get_cmdline_user_args():
		if word.begins_with(key + "="):
			return word.get_slice("=", 1)
	return fallback


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.events.player_hit.connect(func(amount: float, source: String) -> void:
		if amount > 0.0:
			var near := []
			for enemy in get_nodes_in_group("enemy"):
				var tele = enemy.telegraph() if enemy.has_method("telegraph") else null
				if tele != null and tele.contains(_game.player.ball_position()):
					var d: Dictionary = tele.descriptor()
					near.append("%s %s %s" % [enemy.kind, enemy.get("landed_attack"), [d.form, d.get("dir"), d.get("half_width"), d.get("length"), d.centre.snappedf(0.1), d.get("r_out"), d.get("aerial")]])
			_hits.append({"t": _now, "source": source, "trail": _trail.slice(-9), "near": near}))
	var stages: Array = Array(_arg("--stages", "").split(",", false)).map(func(s: String) -> int: return int(s))
	var rates: Array = Array(_arg("--rates", "").split(",", false)).map(func(s: String) -> int: return int(s))
	for stage: int in (STAGES if stages.is_empty() else stages):
		Engine.physics_ticks_per_second = 90
		_game.ctx.calm = true
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
		for i in 4:
			await physics_frame
		_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
		_game.world.process_mode = Node.PROCESS_MODE_DISABLED
		_game.presentation.process_mode = Node.PROCESS_MODE_DISABLED
		_game.hud.process_mode = Node.PROCESS_MODE_DISABLED
		var places := _places(stage)
		print("stage %d: %d places %s" % [stage, places.size(), places.map(func(p: Dictionary) -> String: return "%s %s" % [p.kind, p.at.snappedf(0.1)])])
		for hz: int in (RATES if rates.is_empty() else rates):
			Engine.physics_ticks_per_second = hz
			Engine.max_physics_steps_per_frame = 8
			var total := {"strikes": 0, "hits": 0, "cases": 0, "turns": 0}
			var only := _arg("--only", "")
			for place: Dictionary in places:
				if only != "" and int(only) != places.find(place):
					continue
				for speed: float in [0.0, 5.0, 13.0]:
					for pack: Array in [["chaser"], PACK]:
						await _case(stage, place, speed, pack, hz, total)
			print("TOTAL stage %d %d Hz %s" % [stage, hz, total])
			_t.eq("stage %d, %d Hz: whoever follows the arrow is never hit" % [stage, hz], total.hits, 0)
			_t.check("stage %d, %d Hz: they keep striking" % [stage, hz], total.strikes > total.cases, str(total))
	_game.free()
	quit(_t.verdict())


func _space() -> PhysicsDirectSpaceState3D:
	return _game.player.get_world_3d().direct_space_state


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return _space().intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, [_game.player.active_body().get_rid()]))


# The floor at x, z, INF where none is near `y`.
func _floor(x: float, z: float, y: float, up := 1.2, down := 1.2) -> float:
	var hit := _ray(Vector3(x, y + up, z), Vector3(x, y - down, z))
	return INF if hit.is_empty() or hit.normal.y < 0.8 else float(hit.position.y)


func _places(stage: int) -> Array:
	var land = _game.ctx.terrain
	var start: Vector3 = land.spawn_point(stage)
	var spots := []
	for x in range(-240, 241, 4):
		for z in range(-240, 241, 4):
			spots.append(Vector2(start.x + x, start.z + z))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11 + stage
	for i in range(spots.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var held: Vector2 = spots[i]
		spots[i] = spots[j]
		spots[j] = held
	var left := {}
	for kind: String in WANTED:
		left[kind] = PER_KIND
	var out := []
	for spot: Vector2 in spots:
		if left.values().all(func(n: int) -> bool: return n == 0):
			break
		if out.any(func(p: Dictionary) -> bool: return Vector2(p.at.x, p.at.z).distance_to(spot) < APART_M):
			continue
		var seen := _look(spot, land)
		if seen.is_empty() or left[seen.kind] == 0:
			continue
		left[seen.kind] -= 1
		out.append(seen)
	return out


func _look(spot: Vector2, land) -> Dictionary:
	var y := _floor(spot.x, spot.y, land.height(spot.x, spot.y), 1.5, 1.5)
	if y == INF:
		return {}
	var at := Vector3(spot.x, y, spot.y)
	var ball := PhysicsShapeQueryParameters3D.new()
	ball.shape = SphereShape3D.new()
	ball.shape.radius = Tuning.RADIUS * 0.95
	ball.transform.origin = at + Vector3.UP * (Tuning.RADIUS + 0.1)
	ball.collision_mask = 1
	ball.exclude = [_game.player.active_body().get_rid()]
	if not _space().intersect_shape(ball, 1).is_empty() or not _ray(at + Vector3.UP * 1.5, at + Vector3.UP * 8.0).is_empty():
		return {}
	var shut := []
	var falls := 0
	var free := []
	for i in BEARINGS:
		var way := Vector3.BACK.rotated(Vector3.UP, TAU * i / BEARINGS)
		var hit := _ray(at + Vector3.UP * 0.9, at + Vector3.UP * 0.9 + way * LOOK_M)
		if not hit.is_empty():
			if hit.normal.y < 0.5:
				shut.append(way)
			continue
		var low := y
		var fell := false
		for m in range(1, int(LOOK_M) + 1):
			var under := _floor(at.x + way.x * m, at.z + way.z * m, low)
			if under == INF:
				fell = _ray(at + way * m + Vector3.UP * 0.9, at + way * m + Vector3.DOWN * 3.0).is_empty()
				break
			low = under
			if m == int(LOOK_M):
				free.append(way)
		falls += int(fell)
	if free.size() < 4:
		return {}
	var kind := ""
	if falls >= 5:
		kind = "drop"
	elif shut.size() >= 11:
		kind = "corner"
	elif shut.size() >= 5:
		kind = "wall"
	elif shut.size() in [1, 2, 3] and falls == 0:
		kind = "post"
	if kind == "":
		return {}
	var middle: Vector3 = free[free.size() / 2]
	var sum := Vector3.ZERO
	for way: Vector3 in free:
		sum += way
	return {"kind": kind, "at": at, "open": sum.normalized() if sum.length() > 0.5 else middle, "free": free}


func _case(stage: int, place: Dictionary, speed: float, kinds: Array, hz: int, total: Dictionary) -> void:
	_game.ctx.calm = true
	_source.hold = {}
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await physics_frame
	AttackBudget.reset_tree(self)
	_game.run.set_max_hp(LIFE)
	var start: Vector3 = place.at + Vector3.UP * (Tuning.RADIUS + 0.05)
	# Along the obstacle: across the open side.
	var along: Vector3 = place.open.cross(Vector3.UP).normalized()
	for i in int((1.1 if speed == 0.0 else 0.1) * hz):
		_game.player.reset_to(start)
		await physics_frame
	for i in kinds.size():
		var way: Vector3 = place.free[(place.free.size() / 2 + i * 5) % place.free.size()]
		var spot: Vector3 = place.at + way * 5.5
		var y := _floor(spot.x, spot.z, place.at.y, 3.0, 3.0)
		_game.combat.spawn_enemy(kinds[i], Vector3(spot.x, (place.at.y if y == INF else y) + 1.6, spot.z), "", Vector3.INF, 1.0e4)
	_game.player.reset_to(start, along * speed)
	_game.ctx.calm = false
	_hits.clear()
	_trail.clear()
	_now = 0.0
	var marks := {}
	var last := Vector3.ZERO
	var strikes := 0
	for tick in int(WATCH_S * hz):
		# Once it has gone over the edge it is somewhere else.
		if _game.player.ball_position().y < start.y - FALLEN_M:
			break
		_game.run.hp = _game.run.max_hp
		var escape: Dictionary = _game.combat.near_miss.escape()
		var way: Vector3 = escape.get("dir", Vector3.ZERO)
		var basis: Basis = _game.player.drive_basis
		if way == Vector3.ZERO:
			_source.hold.erase("move")
		else:
			var right := Vector3(basis.x.x, 0.0, basis.x.z).normalized()
			var on := Vector3(-basis.z.x, 0.0, -basis.z.z).normalized()
			_source.hold["move"] = Vector2(way.dot(right), way.dot(on))
			if last != Vector3.ZERO and last.angle_to(way) > TURNED:
				total.turns += 1
		last = way
		if tick % int(hz / 10) == 0:
			var ball: Vector3 = _game.player.ball_position()
			var hit := {} if way == Vector3.ZERO else _ray(ball, ball + way * 8.0)
			_trail.append("%.1f at %s v %.1f way %s wall %s" % [_now, ball.snappedf(0.1), _game.player.planar_velocity().length(), way.snappedf(0.01), "-" if hit.is_empty() else "%.1f" % ball.distance_to(hit.position)])
		for enemy in get_nodes_in_group("enemy"):
			var tele = enemy.telegraph() if enemy.has_method("telegraph") else null
			var id: int = enemy.get_instance_id()
			if tele != null and marks.get(id) != tele:
				strikes += 1
			marks[id] = tele
		var was: float = _game.player.state.velocity.length()
		await physics_frame
		var speeds: float = _game.player.state.velocity.length()
		if speeds - was > 5.0 and OS.get_cmdline_user_args().has("--jumps"):
			print("JUMP s%d %s v%d x%d t=%.2f %.1f -> %.1f at %s: %s" % [stage, place.kind, int(speed), kinds.size(), _now, was, speeds, _game.player.ball_position().snappedf(0.1), get_nodes_in_group("enemy").filter(func(e: Node) -> bool: return e is Node3D and e.global_position.distance_to(_game.player.ball_position()) < 5.0).map(func(e: Node) -> String: return "%s %s %.1fm" % [e.kind, e.state_name() if e.has_method("state_name") else "", e.global_position.distance_to(_game.player.ball_position())])])
		_now += 1.0 / hz
	total.strikes += strikes
	total.hits += _hits.size()
	total.cases += 1
	for hit: Dictionary in _hits:
		print("HIT s%d %dHz %s %s v%d x%d by %s t=%.2f %s\n    %s" % [stage, hz, place.kind, place.at.snappedf(0.1), int(speed), kinds.size(), hit.source, hit.t, hit.near, "\n    ".join(PackedStringArray(hit.trail))])
