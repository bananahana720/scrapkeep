extends "res://tests/machine_on_ball_test.gd"
# smoke: solo fixed-fps=60 timeout=300s

# A rolling ball that only grazes a machine turns by what the machine's side makes of its way, and pays no more than that.
# Rubbing along the side costs nothing: a machine has no friction, the ground and the walls keep theirs.
# - Each machine stands still. The ball passes it three times, a little deeper each time.
# - The speed that is left is what the ball had along the machine's side at least, less SPARE.
# - The spin stays that of a rolling ball. A straight ram that ends a machine takes nothing from the ball.
# A straight ram on a machine that lives sends the ball back along the ground by the share in BACK, and never up.
# Seen red by hand: LEAN_COSTS 0 in contact.gd (the lobber throws the ball back too hard).
# PLANT --plant-friction -> [90 Hz, a ball grazes a chaser: it pays for the turn alone]: the machine has friction 1
# PLANT --plant-centre -> [90 Hz, a ball grazes a lobber: it pays for the turn alone]: it pushes from its centre, not its face

const Warden := preload("res://src/combat/warden.gd")

const GRAZE_MPS := 29.0
const DEEP_M := [0.04, 0.12, 0.3]
const SPARE := 0.03
const ALL := ["chaser", "plated_brute", "lobber", "ballast_heavy", "mag_trapper", "warden mind", "warden swarm"]
# The Wardens who come down to the ground, and how high their middle stands there.
const WARDENS := {
	"warden mind": {"family": "mind", "stage": 6, "mounting": "spires", "stands": 3.0},
	"warden swarm": {"family": "swarm", "stage": 4, "mounting": "sinkhole", "stands": 1.6},
}
const APART_M := 14.0
const WAIT_TICKS := 60
# The share of its speed that a ball has the other way after a straight ram, at least and at most: a low heavy
# machine is tipped by it, a tall one throws it back. It rolls on past a light one (roll_on_test).
const BACK := {"lobber": [0.17, 0.28], "ballast_heavy": [0.5, 0.66]}
const UP_MPS := 2.0
const SPIN_SLACK := 1.35


func _suite() -> String:
	return "graze_test"


func _all() -> void:
	_game.player.struck.connect(func(enemy: Node3D, kind: String, _force: float):
		if kind == "ram":
			_struck[enemy.get_instance_id()] = int(_struck.get(enemy.get_instance_id(), 0)) + 1)
	if "--plant-centre" in OS.get_cmdline_user_args():
		var touched: Signal = _game.player.body().enemy_touched
		for link in touched.get_connections():
			touched.disconnect(link.callable)
		touched.connect(func(enemy: Node3D, _normal: Vector3): _game.player.touch_body(enemy))
	# A ball that grows by its kills would become heavier than the ballast machine, and would knock a plate off instead of
	# ending the machine under it.
	_game.combat.heft_override = 1.0
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		for kind: String in ALL:
			await _passes(kind, hz)
		for kind: String in ALL:
			if not WARDENS.has(kind):
				await _killed(kind, hz)
		for kind: String in BACK:
			await _lives(kind, hz)


# A straight ram that ends a machine leaves the ball its way, with its plates still on too.
func _killed(kind: String, hz: int) -> void:
	for speed: float in [14.0, 26.0]:
		var spot := _spot("open")
		# The ball goes back first, or the next machine is set down on it.
		_game.player.reset_to(spot)
		var enemy := _place(kind, spot)
		enemy.set_physics_process(false)
		enemy.hp = 5.0
		_stand(enemy, spot.x, spot.z + 9.0)
		for i in 2:
			await physics_frame
		_game.player.reset_to(spot, Vector3(0.0, 0.0, speed))
		var least := INF
		var ended := false
		for i in hz:
			await physics_frame
			least = minf(least, _game.player.state.velocity.z)
			if not is_instance_valid(enemy) or enemy.is_dead():
				ended = true
				if _game.player.ball_position().z > spot.z + 11.0:
					break
		_t.check("%d Hz, a ram at %.0f m/s that ends a %s: the ball goes on" % [hz, speed, kind], ended and least >= speed * 0.95,
			"%s, %.1f m/s ahead at least" % ["ended" if ended else "not ended", least])


# A straight ram that a machine lives through.
func _lives(kind: String, hz: int) -> void:
	for speed: float in [14.0, 26.0, 34.0]:
		var spot := _spot("open")
		# The ball goes back first, or the next machine is set down on it.
		_game.player.reset_to(spot)
		var enemy := _place(kind, spot)
		enemy.set_physics_process(false)
		enemy.max_hp = 100000.0
		enemy.hp = enemy.max_hp
		_stand(enemy, spot.x, spot.z + 9.0)
		for i in 2:
			await physics_frame
		_game.player.reset_to(spot, Vector3(0.0, 0.0, speed))
		var met := -1
		for i in hz:
			await physics_frame
			if met < 0 and enemy.hp < enemy.max_hp:
				met = i
			if met >= 0 and i >= met + 3:
				break
		var left: Vector3 = _game.player.state.velocity
		_t.check("%d Hz, a ram at %.0f m/s that a %s lives through: the ball comes back by its share" % [hz, speed, kind],
			met >= 0 and -left.z >= speed * BACK[kind][0] and -left.z <= speed * BACK[kind][1] and left.y < UP_MPS,
			"%s, %.1f m/s back, %.1f up" % ["met" if met >= 0 else "not met", -left.z, left.y])


func _clear_away() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()


func _reaches(enemy: Node3D, at: Vector3) -> bool:
	var sphere := SphereShape3D.new()
	sphere.radius = Tuning.RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.collision_mask = enemy.collision_layer
	query.transform.origin = at
	return root.world_3d.direct_space_state.intersect_shape(query, 16).any(func(hit: Dictionary) -> bool: return hit.collider == enemy)


func _passes(kind: String, hz: int) -> void:
	var worst := INF
	var worst_of := ""
	var touched := 0
	var fastest_spin := 0.0
	for deep: float in DEEP_M:
		var out := await _pass(kind, deep, hz)
		touched += int(out.touched)
		fastest_spin = maxf(fastest_spin, out.spin)
		var spare: float = out.left - out.along
		if out.touched and spare < worst:
			worst = spare
			worst_of = "%.2f m deep: %.0f %% left, %.0f %% ran along its side" % [deep, out.left * 100.0, out.along * 100.0]
	var label := "%d Hz, a ball grazes a %s: " % [hz, kind]
	_t.check(label + "it touches", touched >= 2, "%d of %d" % [touched, DEEP_M.size()])
	_t.check(label + "it pays for the turn alone", worst >= -SPARE, worst_of)
	_t.check(label + "it spins as it rolls", fastest_spin <= GRAZE_MPS / Tuning.RADIUS * SPIN_SLACK, "%.0f rad/s" % fastest_spin)


# One ball past one standing machine, `deep` metres into its side.
func _pass(kind: String, deep: float, hz: int) -> Dictionary:
	var spot := _spot("open")
	var enemy := _warden(kind) if WARDENS.has(kind) else _place(kind, spot)
	# It holds its pose: the test measures one side, not a leg that swings in.
	for part: Node in [enemy] + enemy.find_children("*", "", true, false):
		part.set_physics_process(false)
		part.set_process(false)
	if "--plant-friction" in OS.get_cmdline_user_args():
		PhysicsServer3D.body_set_param(enemy.get_rid(), PhysicsServer3D.BODY_PARAM_FRICTION, 1.0)
	var z := spot.z + APART_M
	var wide := await _side_of(enemy, spot, z)
	_stand(enemy, spot.x + wide - deep, z)
	_game.player.reset_to(spot, Vector3(0.0, 0.0, GRAZE_MPS))
	_struck.clear()
	var before := GRAZE_MPS
	var out := {"touched": false, "left": 1.0, "along": 1.0, "spin": 0.0}
	for i in hz:
		var v: Vector3 = _game.player.state.velocity.slide(Vector3.UP)
		if not out.touched:
			before = v.length()
		await physics_frame
		if _game.player.touches(enemy):
			out.touched = true
			# A ball that glances from one part to the next pays for each turn.
			out.along *= sqrt(1.0 - pow(_side_driven(enemy, v), 2.0))
		if out.touched:
			out.spin = maxf(out.spin, _game.player.body().angular_velocity.length())
		if _game.player.ball_position().z > z + 4.0:
			break
	out.left = _game.player.state.velocity.slide(Vector3.UP).length() / before
	print("GRAZE %d %s deep=%.2f wide=%.2f touched=%s left=%.2f along=%.2f spin=%.0f" % [hz, kind, deep, wide, out.touched, out.left, out.along, out.spin])
	return out


# How far to the side of the ball's way this machine may stand and still be touched.
func _side_of(enemy: Node3D, spot: Vector3, z: float) -> float:
	_stand(enemy, spot.x, z)
	# A Warden's parts turn solid some ticks after it is set up, later on a busy machine.
	for i in WAIT_TICKS:
		await physics_frame
		var wide := 0.0 if i == 0 else _widest(enemy, spot, z)
		if wide > 0.0:
			return wide
	return 0.0


func _widest(enemy: Node3D, spot: Vector3, z: float) -> float:
	var wide := 14.0
	while wide > 0.0:
		for along in range(-16, 17):
			var at := Vector3(spot.x - wide, 0.0, z + along * 0.25)
			at.y = _game.ctx.terrain.height(at.x, at.z) + Tuning.RADIUS
			if _reaches(enemy, at):
				return wide
		wide -= 0.02
	return 0.0


func _warden(kind: String) -> Node3D:
	_clear_away()
	var row: Dictionary = WARDENS[kind]
	var warden = Warden.new()
	_game.ctx.root.add_child(warden)
	var spec: Dictionary = _game.ctx.spawner.fleet.dress("warden", {"family": row.family, "stage": row.stage, "plating": 90.0, "hp": 100000.0,
		"reach": 0.5})
	spec.merge({"harpoon_anchor": true, "family": row.family, "mounting": row.mounting, "variant": "", "park_landmark": true,
		"anchor": [0.0, 200.0, 0.0]}, true)
	spec.erase("fleet")
	warden.setup(_game.player, _game.ctx.terrain, _game.ctx.root, Callable(_game.flow, "in_play"), 1.0, spec)
	_game.player.body().remove_collision_exception_with(warden)
	warden.set_meta("stands", row.stands)
	return warden


func _stand(enemy: Node3D, x: float, z: float) -> void:
	var up: float = enemy.get_meta("stands") if enemy.has_meta("stands") else enemy.half_height + 0.02
	enemy.global_position = Vector3(x, _game.ctx.terrain.height(x, z) + up, z)
	enemy.rotation.y = 0.0
	enemy.force_update_transform()


# The share of this velocity that goes into the side of the machine, by the face the solver met. Under a sloping leg the
# ground pushes back, and the ball turns level with it.
func _side_driven(enemy: Node3D, v: Vector3) -> float:
	var body_state := PhysicsServer3D.body_get_direct_state(_game.player.body().get_rid())
	var share := 0.0
	for i in body_state.get_contact_count():
		if body_state.get_contact_collider_object(i) == enemy:
			share = maxf(share, -v.normalized().dot(body_state.get_contact_local_normal(i).slide(Vector3.UP).normalized()))
	return share
