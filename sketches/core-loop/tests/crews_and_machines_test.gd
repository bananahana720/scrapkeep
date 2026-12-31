extends SceneTree

# slow: the whole game and a park built in it, then eighteen meetings with the cart played out in full
# PLANT --plant-ghost-cart -> [a machine that flies at it from the side is never inside the cart]
# PLANT --plant-soft-stone -> [the great ball breaks a light machine in its way]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const CrewDefs := preload("res://src/world/crew_defs.gd")
const CartBody := preload("res://src/world/cart_body.gd")
const Flow := preload("res://src/core/flow.gd")
const RunState := preload("res://src/core/run_state.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Combat := preload("res://src/combat/combat.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Crews := preload("res://src/world/crews.gd")
const Stokers := preload("res://src/world/stokers.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const GreatCrossing := preload("res://src/world/great_crossing.gd")

# In the real game: machines and the crews at work (world/crews.gd). The cart is solid for a machine, whether the machine runs
# into it or it into the machine, and goes on. The ball, its line and the lens never meet that body.

const TIMES := 6

var _t := T.new("crews_and_machines_test")
var _game: Game


func _initialize() -> void:
	seed(1)
	StageLocks.active = false
	ParkDefs.reset(ParkDefs.PARKS, true)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	var flow: Flow = _game.flow
	flow.press_start()
	flow.choose_class(0)
	var map: String = CrewDefs.PLACES.values()[0].map
	flow.enter_stage(ParkDefs.ALL.filter(func(row: Dictionary) -> bool: return row.map == map)[0].stage, Vector3.ZERO, false)
	for i in 30:
		await physics_frame
	_game.world.director.paused = true
	var run: RunState = _game.run
	run.set_max_hp(100000.0)
	await _check_cart()
	await _check_great_ball()
	quit(_t.verdict())


func _clear() -> void:
	for machine in get_nodes_in_group("enemy"):
		machine.queue_free()


func _place(kind: String, at: Vector3) -> Node3D:
	var spawner: Combat = _game.ctx.spawner
	return spawner.spawn_enemy(kind, Vector3(at.x, _height(at.x, at.z) + 2.0, at.z))


func _height(x: float, z: float) -> float:
	var terrain: Terrain = _game.ctx.terrain
	return terrain.height(x, z)


func _crews() -> Crews:
	return _game.world.crews


# How far a machine is from the cart's box, its own width taken off, below nought inside it.
func _gap(cart: CartBody, size: Array, machine: Enemy) -> float:
	var here := cart.to_local(machine.global_position)
	# A machine is round below: over the top edge it is less wide.
	var above := maxf(0.0, here.y - machine.half_height + machine.radius - size[1])
	return Vector3(maxf(0.0, absf(here.x) - size[0] * 0.5), above, maxf(0.0, absf(here.z) - size[2] * 0.5)).length() - machine.radius


# It starts at `start` and is driven at the cart's middle `hard`, or stands there until the cart is on it. A crew begins somewhere
# else every time, up the slope or down it: the worst of TIMES counts.
func _meet(who: String, start: Callable, hard: float) -> void:
	var farthest := -INF
	var deepest := INF
	var least := INF
	for i in TIMES:
		var met: Dictionary = await _meet_once(start, hard)
		farthest = maxf(farthest, met.nearest)
		deepest = minf(deepest, met.nearest)
		least = minf(least, met.gone)
	var _r1 := _t.check("%s meets the cart" % who, farthest < 0.7, "%.2f m" % farthest)
	var _r2 := _t.check("%s is never inside the cart" % who, deepest > -0.25, "%.2f m" % deepest)
	var _r3 := _t.check("%s does not stop it" % who, least > 4.0, "%.1f m" % least)


func _meet_once(start: Callable, hard: float) -> Dictionary:
	var crew: Stokers = _crews().crews[0]
	var cart: CartBody = _crews().carts[0]
	crew.reset()
	var machine: Enemy = _place("chaser", start.call())
	var player: PlayerBall = _game.player
	var stands := machine.global_position
	var waits := hard <= 0.0
	var nearest := INF
	var gone := 0.0
	var last: Vector3 = crew.cart_at
	var frames := int(1.6 * Engine.physics_ticks_per_second)
	for i in frames:
		var beyond: Vector3 = crew.cart_at - crew.cart_way.cross(Vector3.UP) * 24.0
		player.reset_to(Vector3(beyond.x, _height(beyond.x, beyond.z) + 1.1, beyond.z), Vector3.ZERO)
		if i == 0:
			machine.global_position.y = _height(machine.global_position.x, machine.global_position.z) + machine.half_height + 0.05
			if hard > 0.0:
				# At where the cart will be.
				var off: Vector3 = crew.cart_at - machine.global_position
				off += crew.cart_way * crew.pace() * off.length() / hard
				machine.knock(Vector3(off.x, 0.0, off.z), hard)
		await physics_frame
		gone += crew.cart_at.distance_to(last)
		last = crew.cart_at
		if is_instance_valid(machine):
			var gap := _gap(cart, crew.row.cart.size, machine)
			nearest = minf(nearest, gap)
			waits = waits and gap > 0.35
			if waits:
				# It would walk to the ball before a slow cart is there.
				machine.global_position.x = stands.x
				machine.global_position.z = stands.z
	_clear()
	await physics_frame
	return {"nearest": nearest, "gone": gone}


func _check_cart() -> void:
	_clear()
	var host := _crews()
	var crew: Stokers = host.crews[0]
	var cart: CartBody = host.carts[0]
	var player: PlayerBall = _game.player
	var ball: PhysicsBody3D = player.body()
	var _r4 := _t.check("neither the ball nor a line nor the lens meets it", cart.collision_mask == 0 and cart.collision_layer & (ball.collision_mask | ball.collision_layer | 1 | 8 | (1 << 12)) == 0, str(cart.collision_layer))
	# The ball is at the beacon here, and a crew that minds the fight stops by itself: this is about the cart at work.
	crew.row.watch.near_m = 0.0
	if T.plant_active("--plant-ghost-cart"):
		cart.set_collision_layer_value(CartBody.LAYER, false)
	await _meet("a machine that flies at it from the side", func() -> Vector3: return crew.cart_at + crew.cart_way.cross(Vector3.UP) * 6.0, 26.0)
	await _meet("a machine in its way", func() -> Vector3: return crew.cart_at + crew.cart_way * 5.5, 0.0)
	await _meet("a machine that comes from in front", func() -> Vector3: return crew.cart_at + crew.cart_way * 9.0, 18.0)
	_clear()
	for i in 5:
		await physics_frame


# Lured into its way: the light one breaks and leaves what any machine leaves, the heavy one is hurt and flies aside, and who
# stands beside the groove feels nothing.
func _check_great_ball() -> void:
	var one: Dictionary = _crews().rounds[0]
	var stone: GreatBall = one.stone
	var road: GreatCrossing = one.roads[0]
	var spot: Vector3 = road.at
	var out := Vector3(spot.x, 0.0, spot.z).normalized()
	if T.plant_active("--plant-soft-stone"):
		one.runs_over = {"damage": 0.0, "throws": 0.0}
	stone.clock = fposmod(stone.path.wait_on_lap(road.metre, 0.0) - 0.6, stone.path.lap_s())
	var light: Enemy = _place("chaser", spot)
	var heavy: Enemy = _place("plated_brute", spot + out.cross(Vector3.UP) * 4.0)
	var beside: Enemy = _place("chaser", spot + out * 14.0)
	var paid := [0]
	var _r5 := light.died.connect(func(_at: Vector3, scrap: int) -> void: paid[0] += scrap)
	var kills: int = _game.run.kills
	var whole := [heavy.hp, beside.hp]
	var hurt: float = _game.run.hp
	var player: PlayerBall = _game.player
	var far := 0.0
	var under := INF
	for i in Engine.physics_ticks_per_second * 2:
		var at := spot + out * 34.0
		player.reset_to(Vector3(at.x, _height(at.x, at.z) + 1.1, at.z), Vector3.ZERO)
		await physics_frame
		if is_instance_valid(heavy):
			far = maxf(far, absf((heavy.global_position - spot).dot(out)))
			under = minf(under, heavy.global_position.distance_to(stone.centre()))
	var _r6 := _t.check("the great ball breaks a light machine in its way", not is_instance_valid(light) and paid[0] > 0 and _game.run.kills > kills, "%d scrap, %d kills" % [paid[0], _game.run.kills - kills])
	var lives := is_instance_valid(heavy)
	var _r7 := _t.check("a heavy one is hurt and flies aside, not under it", lives and heavy.hp < whole[0] and far > 14.0 and under > stone.RADIUS - 1.0, "hp %.0f of %.0f, %.1f m aside, nearest %.1f m to its middle" % [heavy.hp if lives else 0.0, whole[0], far, under])
	var _r8 := _t.check("who stands beside the groove is not touched", is_instance_valid(beside) and beside.hp == whole[1])
	var _r9 := _t.eq("nor the ball", _game.run.hp, hurt)
	_clear()
