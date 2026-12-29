extends SceneTree

const Combat := preload("res://src/combat/combat.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Augments := preload("res://src/movement/augments.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Intent := preload("res://src/movement/intent.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const T := preload("res://tests/support/t.gd")
const START := Vector3(0, 20, 0)


class Post extends CharacterBody3D:
	var weight := 5.0
	var radius := 1.0
	var tick := -1
	var normal := Vector3.ZERO
	var strike := ""
	var approach := 0.0
	var rebounded := false

	func _init(at: Vector3, post_weight := 5.0) -> void:
		position = at
		weight = post_weight
		collision_layer = 4
		collision_mask = 0
		add_to_group("enemy")
		var shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = radius
		shape.shape = sphere
		add_child(shape)

	func knock(_direction: Vector3, _force: float) -> void:
		pass

	func flash() -> void:
		pass


var t := T.new("contact_approach_test")
var world: Node3D
var player


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await process_frame
		await physics_frame
		await _pair(hz)
		await _turn_on_contact(hz)
		await _held_haul(hz)
		await _shoulder_stomp(hz)
		await _crush_kick(hz)
		await _launch_stomp(hz, "surge", false)
		for move in ["none", "surge", "boost", "sprint", "jump", "aim_side"]:
			await _launch_stomp(hz, move, true)
		await _launch_stomp(hz, "sprint", true, 32.0)
		for pilot in ["runner_gunner", "pylon_engineer", "tally", "tarn"]:
			await _gear_bowl(hz, pilot)
		for spec in [
			["runner_gunner", "none", ""],
			["runner_gunner", "jump", ""],
			["runner_gunner", "sprint", ""],
			["pylon_engineer", "boost", ""],
			["tally", "surge", ""],
			["tarn", "claw", ""],
		]:
			await _direct_contact(hz, spec[0], spec[1], spec[2])
		await _direct_contact(hz, "runner_gunner", "jump", "", 1.0)
		await _direct_contact(hz, "pylon_engineer", "grapple", "", 1.0)
		for spec in [
			["runner_gunner", "none", 1, Vector3.RIGHT],
			["runner_gunner", "none", -1, Vector3.RIGHT],
			["tally", "surge", 1, Vector3.RIGHT],
			["tarn", "aim_away", 1, Vector3.LEFT],
			["runner_gunner", "none", 0, Vector3.RIGHT],
			["tally", "surge", 0, Vector3.RIGHT],
			["pylon_engineer", "boost", 0, Vector3.RIGHT],
			["tarn", "aim_away", 0, Vector3.LEFT],
		]:
			await _heavy_contact(hz, spec[0], spec[1], spec[2], spec[3])
		for spec in [
			["tally", "surge", false],
			["pylon_engineer", "boost", false],
			["runner_gunner", "none", true],
		]:
			await _wall_contact(hz, spec[0], spec[1], spec[2])
		await _live_push(hz)
		await _instant_push(hz, false)
		await _instant_push(hz, true)
		for move in ["rebound", "stomp", "air_jump", "direct_reversal", "tarn", "remembered_cannon", "pylon_engineer", "haul"]:
			await _crossing(move, hz)
	Engine.physics_ticks_per_second = original
	quit(t.verdict())


func _start(velocity: Vector3, pilot := "runner_gunner", tree_node := "", aim_dir := Vector3.ZERO) -> void:
	world = Node3D.new()
	root.add_child(world)
	var events := GameEvents.new()
	world.add_child(events)
	player = PlayerBall.new()
	world.add_child(player)
	player.setup(Tuning.new(), events, START)
	player.source = Intent.Scripted.new()
	player.fit_class(ClassDef.by_id(pilot))
	if aim_dir != Vector3.ZERO:
		player.drive_basis = Basis.looking_at(aim_dir, Vector3.UP)
	if tree_node != "":
		player.tree.allowed = UpgradeTree.DEPTHS
		for id in UpgradeTree.path_to(pilot, tree_node):
			player.tree.pick(id)
	player.reset_to(START, velocity)
	player.struck.connect(func(post, kind, _force):
		post.strike = kind
		post.approach = player.contact_speed_for(post, kind))
	player.body().enemy_touched.connect(func(post, normal):
		post.tick = Engine.get_physics_frames()
		post.normal = normal)
	events.enemy_rebounded.connect(func(post, _speed): post.rebounded = true)


# Two simultaneous bodies share the real incoming roll even after the first rebounds.
func _pair(hz: int) -> void:
	_start(Vector3(15, 1.8, 0))
	var a := Post.new(START + Vector3(4, 0, 1.05))
	var b := Post.new(START + Vector3(4, 0, -1.05))
	world.add_child(a)
	world.add_child(b)
	var entering := Vector3.ZERO
	for i in hz:
		entering = player.state.velocity
		await physics_frame
		if a.tick >= 0 or b.tick >= 0:
			break
	t.near("physics step at %d Hz" % hz, player.get_physics_process_delta_time(), 1.0 / hz, 0.00001)
	t.check("both posts met in one step at %d Hz" % hz, a.tick >= 0 and a.tick == b.tick, str(a.tick, " / ", b.tick))
	t.check("both bodies rebounded at %d Hz" % hz, a.rebounded and b.rebounded)
	for post in [a, b]:
		t.near("paired ram keeps the incoming roll at %d Hz" % hz, post.approach, -entering.dot(post.normal), 0.001)
	world.free()


# The input and the collision report arrive together. The solver has already
# spent the previous step rolling into the post, so that hit still counts.
func _turn_on_contact(hz: int) -> void:
	_start(Vector3.BACK * 15.0, "tarn")
	for i in 7:
		await physics_frame
	var post := Post.new(player.ball_position() + Vector3.BACK * (2.0 + 3.0 / hz))
	world.add_child(post)
	await physics_frame
	var entering: Vector3 = player.state.velocity
	var dashes := []
	player.events.dashed.connect(func(_dir): dashes.append(Engine.get_physics_frames()))
	player.source.press = {"movement_pressed": true}
	await physics_frame
	t.check("turn and contact share a tick at %d Hz" % hz, post.tick >= 0 and dashes == [post.tick], str(post.tick, " / ", dashes))
	t.near("the incoming roll paid for this contact at %d Hz" % hz, post.approach, -entering.dot(post.normal), 0.001)
	var launched: Vector3 = player.body().linear_velocity
	t.check("the claw keeps its exit speed at %d Hz" % hz, launched.z < -entering.z
		and player.state.velocity.is_equal_approx(launched), str(player.state.velocity, " vs ", launched))
	world.free()


# An impulse can put the ball into a body before the next integration callback.
func _instant_push(hz: int, reel: bool) -> void:
	var label := "%s at %d Hz" % ["reel" if reel else "two pushes", hz]
	_start(Vector3.RIGHT * 4.0, "tally" if reel else "runner_gunner")
	for i in 4:
		await physics_frame
	var post := Post.new(player.ball_position() + Vector3.RIGHT * 2.001)
	world.add_child(post)
	var approach: Vector3 = player.body().linear_velocity
	if reel:
		var combat := Combat.new()
		combat.ctx = {"player": player}
		combat.reel_burst(player.ball_position() + Vector3.RIGHT * 14.0, 1.0, 1.0)
		approach.x += Combat.REEL_BURST
		# It never joined a world, so nobody else frees what it would have taken there.
		combat.patch.free()
		combat.sable.free()
		combat.free()
	else:
		for push in [12.0, 10.0]:
			player.add_velocity(Vector3.RIGHT * push)
			approach.x += push
	var frame := Engine.get_physics_frames()
	await physics_frame
	t.eq(label + " meets the adjacent enemy on the first step", post.tick, frame + 1)
	t.check(label + " earns the ram", post.rebounded and post.strike == "ram")
	t.near(label + " counts the full approach speed", post.approach, -approach.dot(post.normal), 0.001)
	world.free()


# A slight rise into the next gravity step leaves the bodies touching. A haul
# reverses that motion before impact and earns the normal stomp bounce.
func _held_haul(hz: int) -> void:
	_start(Vector3.ZERO, "demolitions_caster")
	var post := Post.new(START + Vector3.DOWN * 2.0)
	world.add_child(post)
	for i in 6:
		await physics_frame
	player.set_velocity_now(Vector3.UP * 0.12)
	await physics_frame
	t.check("still touching before the haul at %d Hz" % hz, player.body().get_colliding_bodies().has(post) and player.body().linear_velocity.y > 0.0)
	var smashes := []
	player.events.harpoon_smashed.connect(func(body, _at, speed):
		if body == post:
			smashes.append(speed))
	player.grapple_to(post.global_position, Vector3.UP, post)
	player.source.hold = {"harpoon_held": true, "winch_held": true}
	await physics_frame
	player.source.hold = {}
	t.check("held haul lands once at %d Hz" % hz, smashes.size() == 1 and post.tick == Engine.get_physics_frames(), str(smashes))
	t.near("haul reports the bounce on contact at %d Hz" % hz, player.state.velocity.y, player.tuning.f("jump_speed") * 0.95, 0.001)
	await physics_frame
	t.near("held stomp keeps its bounce at %d Hz" % hz, player.body().linear_velocity.y, player.tuning.f("jump_speed") * 0.95, 0.001)
	world.free()


func _wire_launch(move: String) -> Array:
	var launches := []
	if move == "jump":
		player.events.jumped.connect(func(_air): launches.append(Engine.get_physics_frames()))
	elif move == "boost":
		player.events.boosted.connect(func(_dir): launches.append(Engine.get_physics_frames()))
	elif move != "none":
		player.events.dashed.connect(func(_dir): launches.append(Engine.get_physics_frames()))
	return launches


func _press_move(move: String) -> void:
	if move == "jump":
		player.source.press = {"jump_pressed": true}
	elif move == "boost":
		player.source.press = {"shift_pressed": true}
		player.source.hold = {"move": Vector2(0.0, 1.0)}
	elif move != "none":
		player.source.press = {"shift_pressed": true}
		player.source.hold = {"shift_held": true}


# Travel-following launches accelerate along incoming roll; plain sprint and jump keep it; aimed moves keep their sign.
func _launch_stomp(hz: int, move: String, shoulder: bool, across := 0.0) -> void:
	var pilots := {"surge": "tally", "boost": "pylon_engineer", "aim_side": "tarn"}
	_start(Vector3(12, -8, across) if shoulder else Vector3(10, -10, 0),
		String(pilots.get(move, "runner_gunner")), "",
		Vector3.FORWARD if move == "aim_side" else Vector3.RIGHT)
	var label := "%s on %s stomp at %d Hz" % [move, "shoulder" if shoulder else "top", hz]
	if across > 0.0:
		label += " with sideways speed"
	var launches := _wire_launch(move)
	await physics_frame
	var dt := 1.0 / hz
	var v: Vector3 = player.state.velocity
	var travel: Vector3 = v * (2.0 * dt) + Vector3.DOWN * 2.0 * player.tuning.f("gravity") * dt * dt
	var offset := Vector3(1.8, -0.78, 0.5 * v.z * dt) if shoulder else Vector3(2.0 * v.x * dt, -2.0 - 0.5 * v.y * dt, 0)
	var post := Post.new(player.shown_position() + travel + offset)
	world.add_child(post)
	await physics_frame
	await physics_frame
	var incoming: Vector3 = player.state.velocity
	_press_move(move)
	await physics_frame
	var hit_ok: bool = post.tick >= 0 and post.strike == "stomp" \
		and (move == "none" or launches == [post.tick]) \
		and (not shoulder or across > 0.0 or (post.normal.y > 0.3 and post.normal.y <= Tuning.MAX_SLOPE_DOT))
	t.check(label + " coincides with contact", hit_ok, str(launches, " ", post.tick, " ", post.strike, " ", post.normal))
	t.near(label + " scores the incoming fall", post.approach, -incoming.y, 0.001)
	var lift: float = player.tuning.f("jump_speed") * (1.0 if move == "jump" else 0.95)
	t.near(label + " keeps the lift", player.state.velocity.y, lift, 0.001)
	var roll := incoming.x
	if move == "aim_side":
		t.check(label + " keeps aimed -Z exit", player.state.velocity.z < -20.0 and absf(player.state.velocity.x) < 0.05, str(player.state.velocity))
	else:
		if move == "surge":
			roll = player.body().linear_velocity.x
			t.check(label + " accelerates along the incoming roll", roll > incoming.x + 6.0, str(roll))
			t.near(label + " keeps the roll", player.state.velocity.x, roll, 0.001)
		elif move in ["boost", "sprint"]:
			roll = player.state.velocity.x
			var least := incoming.x + (6.0 if move == "boost" else 0.95 * Augments.SPRINT_PUSH * incoming.x / Vector2(incoming.x, incoming.z).length())
			t.check(label + " accelerates along the incoming roll",
				roll > least and player.body().linear_velocity.x > least,
				"state=%s body=%s" % [str(player.state.velocity), str(player.body().linear_velocity)])
			t.near(label + " keeps the roll", player.state.velocity.x, player.body().linear_velocity.x, 0.05)
		else:
			t.near(label + " keeps the roll", player.state.velocity.x, roll, 0.001)
		if across > 0.0:
			if move == "sprint":
				t.near(label + " keeps the heading", player.state.velocity.z / player.state.velocity.x, incoming.z / incoming.x, 0.01)
			else:
				t.near(label + " keeps the tangent", player.state.velocity.z, incoming.z, 0.001)
	player.source.press = {}
	player.source.hold = {}
	await physics_frame
	var exit: Vector3 = player.body().linear_velocity
	if move == "aim_side":
		t.check(label + " carries aimed -Z through the next step", exit.z < -20.0 and absf(exit.x) < 0.05 and exit.y > lift * 0.9, str(exit))
	else:
		t.check(label + " carries both through the next step", exit.x > roll * 0.99 and exit.y > absf(v.y), str(exit))
	world.free()


# Direct non-bow contact with a light body keeps incoming roll, jump, or signed launch.
func _direct_contact(hz: int, pilot: String, move: String, tree_node := "", weight := 0.4) -> void:
	_start(Vector3(12.0, 0.0, 0.0), pilot, tree_node, Vector3.RIGHT)
	var label := "weight %.1f (%s %s) at %d Hz" % [weight, pilot, move, hz]
	var launches := _wire_launch(move)
	await physics_frame
	await physics_frame
	var dt := 1.0 / float(hz)
	var at: Vector3 = player.ball_position()
	var incoming: Vector3 = player.state.velocity
	var post := Post.new(at + Vector3(1.97, incoming.y * dt, 0.0), weight)
	world.add_child(post)
	if move == "grapple":
		player.grapple_to(at + Vector3.LEFT * 10.0)
		player.source.hold = {"harpoon_held": true}
	else:
		_press_move(move)
	await physics_frame
	var hit_ok: bool = post.tick >= 0 and post.strike == "ram" and not post.rebounded \
		and (move in ["none", "grapple"] or launches == [post.tick])
	t.check(label + " contacts on tick", hit_ok,
		"launches=%s tick=%d strike=%s rebounded=%s" % [str(launches), post.tick, post.strike, str(post.rebounded)])
	var after: Vector3 = player.state.velocity
	if weight == 1.0:
		var held: bool = player.grapple_rig_state().hooked if move == "grapple" else after.y >= 12.9
		t.check(label + " keeps the solid deflection and the chosen action",
			held and after.x < 0.0 and after.x > -incoming.x, str(after))
		world.free()
		return
	player.source.press = {}
	player.source.hold = {}
	await physics_frame
	var exit: Vector3 = player.body().linear_velocity
	var gain := {"claw": 10.0, "boost": 8.0, "surge": 6.0, "sprint": 0.95 * Augments.SPRINT_PUSH}
	if move == "none":
		t.check(label + " bowls through at incoming +X", after.x >= incoming.x - 0.05 and exit.x >= incoming.x - 0.05,
			"incoming.x=%.3f after=%s exit=%s" % [incoming.x, str(after), str(exit)])
	elif move == "jump":
		t.check(label + " keeps jump +Y and forward +X",
			after.x >= incoming.x - 0.05 and after.y >= 12.9 and exit.x >= incoming.x - 0.1 and exit.y > 11.5,
			"after=%s exit=%s" % [str(after), str(exit)])
	else:
		var floor_x: float = incoming.x + float(gain[move])
		t.check(label + " keeps forward launch", after.x > floor_x and exit.x > floor_x,
			"incoming.x=%.3f after=%s exit=%s" % [incoming.x, str(after), str(exit)])
	world.free()


# Heavy contact rebounds cleanly alone or alongside a light body in either order, while aimed escape clears.
func _heavy_contact(hz: int, pilot: String, move: String, light_order := 0, aim_dir := Vector3.RIGHT) -> void:
	_start(Vector3(15.0, 0.0, 0.0), pilot, "", aim_dir)
	var kind := "heavy" if light_order == 0 else ("heavy-first+light" if light_order > 0 else "light-first+heavy")
	var label := "%s (%s %s) at %d Hz" % [kind, pilot, move, hz]
	var launches := _wire_launch(move)
	await physics_frame
	await physics_frame
	var dt := 1.0 / float(hz)
	var at: Vector3 = player.ball_position()
	var incoming: Vector3 = player.state.velocity
	var heavy: Post
	var light: Post = null
	if light_order == 0:
		heavy = Post.new(at + Vector3(2.0 - 0.03, incoming.y * dt, 0.0), 5.0)
	else:
		var heavy_x := (1.97 if light_order > 0 else 1.98) - 0.03
		var light_x := (1.98 if light_order > 0 else 1.97) - 0.03
		heavy = Post.new(at + Vector3(heavy_x, incoming.y * dt, -0.35), 5.0)
		light = Post.new(at + Vector3(light_x, incoming.y * dt, 0.35), 0.4)
	world.add_child(heavy)
	if light != null:
		world.add_child(light)
	_press_move(move)
	await physics_frame
	var hit_ok: bool = heavy.tick >= 0 and heavy.rebounded and (move == "none" or launches == [heavy.tick]) \
		and (light == null or (light.tick == heavy.tick and light.strike == "ram"))
	t.check(label + " contacts on tick", hit_ok,
		"heavy=%d light=%d rebounded=%s launches=%s" % [heavy.tick, light.tick if light != null else -1, str(heavy.rebounded), str(launches)])
	var after: Vector3 = player.state.velocity
	player.source.press = {}
	player.source.hold = {}
	await physics_frame
	var exit: Vector3 = player.body().linear_velocity
	var min_back := -5.0 if light == null else -3.0
	if move == "aim_away":
		t.check(label + " preserves aimed -X escape", after.x < -20.0 and exit.x < -20.0,
			"after=%s exit=%s" % [str(after), str(exit)])
	elif move == "none":
		t.check(label + " preserves heavy rebound", after.x < min_back and exit.x < min_back,
			"after=%s exit=%s" % [str(after), str(exit)])
	else:
		t.check(label + " rebounds without reverse launch",
			after.x < min_back and after.x > -15.0 and exit.x < min_back and exit.x > -15.0 and (light != null or absf(after.y) < 3.0),
			"after=%s exit=%s" % [str(after), str(exit)])
	world.free()


# World wall bounces keep their outward sign for travel launches and against a simultaneous light body.
func _wall_contact(hz: int, pilot: String, move: String, with_light: bool) -> void:
	_start(Vector3(15.0, 0.0, 0.0), pilot, "", Vector3.RIGHT)
	var label := "wall%s (%s %s) at %d Hz" % ["+light" if with_light else "", pilot, move, hz]
	var launches := _wire_launch(move)
	var bumps := []
	player.events.bumped.connect(func(_at, _n, _speed): bumps.append(Engine.get_physics_frames()))
	await physics_frame
	await physics_frame
	var dt := 1.0 / float(hz)
	var at: Vector3 = player.ball_position()
	var incoming: Vector3 = player.state.velocity
	_wall(at + Vector3(1.5 - 0.03, 0.0, 0.0))
	var light: Post = null
	if with_light:
		light = Post.new(at + Vector3(1.969 - 0.03, incoming.y * dt, 0.35), 0.4)
		world.add_child(light)
	_press_move(move)
	await physics_frame
	var after: Vector3 = player.state.velocity
	if with_light:
		t.check(label + " contacts wall and light on one tick",
			bumps.size() == 1 and light.tick == bumps[0] and light.strike == "ram",
			"bumps=%s light_tick=%d strike=%s" % [str(bumps), light.tick, light.strike])
	else:
		t.check(label + " coincides with wall bump", bumps.size() == 1 and launches == bumps,
			"bumps=%s launches=%s" % [str(bumps), str(launches)])
	player.source.press = {}
	player.source.hold = {}
	await physics_frame
	var exit: Vector3 = player.body().linear_velocity
	var cap := -1.0 if with_light else (-18.0 if move == "surge" else -8.0)
	t.check(label + " keeps outward -X exit", after.x < cap and exit.x < cap,
		"after=%s exit=%s" % [str(after), str(exit)])
	world.free()


# At 8 m/s Tread Plating still shows WALK, but the light pass-through is already earned.
func _gear_bowl(hz: int, pilot: String) -> void:
	_start(Vector3.RIGHT * 8.0, pilot)
	player.tuning.set_mod("cruise", 1.08)
	player.drive_basis = Basis.looking_at(Vector3.FORWARD, Vector3.UP)
	await physics_frame
	var post := Post.new(player.shown_position() + Vector3.RIGHT * (2.0 + 12.0 / hz))
	post.weight = 0.4
	world.add_child(post)
	await physics_frame
	await physics_frame
	var label := "%s through a drone at %d Hz" % [pilot, hz]
	t.check(label + " brushes it aside before impact", post.strike == "ram" and post.tick < 0)
	if pilot == "runner_gunner":
		player.source.press = {"jump_pressed": true}
	else:
		player.source.press = {"shift_pressed": true}
		player.source.hold = {"shift_held": true}
	await physics_frame
	await physics_frame
	var v: Vector3 = player.body().linear_velocity
	match pilot:
		"runner_gunner":
			t.check(label + " jumps without reversing", v.x >= 7.99 and v.y > 12.0, str(v))
		"tarn":
			t.check(label + " turns toward aim", v.z < -20.0 and absf(v.x) < 0.01, str(v))
		_:
			t.check(label + " accelerates along the roll", v.x > 16.0 and absf(v.z) < 0.01, str(v))
	world.free()


# Nitro: each light machine a sprint goes through kicks it on, up to a top speed, and never takes speed away.
func _crush_kick(hz: int) -> void:
	for spec in [["", 14.0, 0.0], ["r_nitro", 14.0, 3.0], ["r_nitro", 23.0, 1.0], ["r_nitro", 40.0, 0.0]]:
		var from: float = spec[1]
		_start(Vector3.RIGHT * from, "runner_gunner", spec[0], Vector3.RIGHT)
		player.source.press = {"shift_pressed": true}
		player.source.hold = {"shift_held": true}
		await physics_frame
		await physics_frame
		player.source.press = {}
		var pushed: float = player.planar_velocity().length()
		var label := "%s from %.0f m/s at %d Hz" % ["Nitro" if spec[0] != "" else "no Nitro", from, hz]
		t.near(label + ": the sprint starts with a push", pushed, from + Augments.SPRINT_PUSH, 0.6)
		var post := Post.new(player.shown_position() + Vector3.RIGHT * (2.0 + 2.0 * pushed / hz))
		post.weight = 0.4
		world.add_child(post)
		var most := pushed
		var least := pushed
		for i in int(0.2 * hz):
			await physics_frame
			most = maxf(most, player.planar_velocity().length())
			least = minf(least, player.planar_velocity().length())
		t.check(label + ": the machine is brushed aside", post.strike == "ram", post.strike)
		t.near(label + ": the crush adds its kick", most - pushed, spec[2], 0.5)
		t.check(label + ": nothing brakes it", least >= pushed - 2.0, "%.2f of %.2f" % [least, pushed])
		world.free()


# Skyline softens gravity throughout a sprint, even on a glancing stomp.
func _shoulder_stomp(hz: int) -> void:
	_start(Vector3(12, -8, 0))
	player.tree.allowed = UpgradeTree.DEPTHS
	for id in UpgradeTree.path_to("runner_gunner", "r_skyline"):
		player.tree.pick(id)
	player.source.press = {"movement_pressed": true}
	player.source.hold = {"movement_held": true}
	await physics_frame
	player.source.press = {}
	var time := 0.15
	var g: float = player.tuning.f("gravity") * (1.0 - player.kit.knob("sprint_float"))
	var impact: Vector3 = player.shown_position() + player.state.velocity * time + Vector3.DOWN * (0.5 * g * time * time)
	var post := Post.new(impact + Vector3(1.85, -0.76, 0))
	world.add_child(post)
	for i in hz:
		await physics_frame
		if post.tick >= 0:
			break
	t.check("airborne shoulder stomp at %d Hz" % hz, post.strike == "stomp" and not player.state.grounded
		and post.normal.y > 0.3 and post.normal.y <= Tuning.MAX_SLOPE_DOT, str(post.strike, " ", post.normal))
	t.near("sprint float keeps the stomp bounce at %d Hz" % hz, player.state.velocity.y, player.tuning.f("jump_speed") * 0.95, 0.001)
	world.free()


func _live_push(hz: int) -> void:
	_start(Vector3.ZERO)
	await physics_frame
	player.set_velocity_now(Vector3.LEFT * 20.0)
	player.body().set_live_velocity(Vector3.RIGHT * 24.0)
	t.check("a live launch updates the player at %d Hz" % hz, player.state.velocity == Vector3.RIGHT * 24.0)
	await physics_frame
	t.check("the last launch wins at %d Hz" % hz, player.body().linear_velocity.x > 20.0, str(player.body().linear_velocity))
	var before: Vector3 = player.state.velocity
	player.add_velocity(Vector3.INF)
	player.body().add_velocity(Vector3(NAN, 0, 0))
	t.check("invalid impulses leave the roll intact at %d Hz" % hz, player.state.velocity == before
		and player.body().linear_velocity.is_finite() and player.body().angular_velocity.is_finite())
	world.free()


func _wall(at := Vector3.INF) -> void:
	var face := StaticBody3D.new()
	face.position = at if at.is_finite() else player.ball_position() + Vector3.RIGHT * 2.3
	face.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 20, 20)
	shape.shape = box
	face.add_child(shape)
	world.add_child(face)


# A second enemy moves across the exit path. Only the enemy is closing.
func _crossing(move: String, hz: int) -> void:
	var label := "%s at %d Hz" % [move, hz]
	var fall := move in ["stomp", "air_jump"]
	var pilot := move if move in ["tarn", "remembered_cannon", "pylon_engineer"] else "runner_gunner"
	var old := Vector3.DOWN if fall else Vector3.RIGHT
	if move in ["tarn", "remembered_cannon", "haul"]:
		old = Vector3.BACK
	if move == "haul":
		pilot = "pylon_engineer"
	_start(Vector3(15, 1.8, 0) if move == "rebound" else old * 15.0, pilot)
	if move in ["rebound", "stomp"]:
		var first := Post.new(START + old * 4.0)
		world.add_child(first)
		for i in hz:
			await physics_frame
			if first.tick >= 0:
				break
		t.check(label + " scores on the first post", first.tick >= 0 and first.approach > 10.0 and (first.strike == "stomp" if fall else first.rebounded))
	else:
		for i in 7:
			await physics_frame
		if move == "haul":
			var anchor := Post.new(player.ball_position() + Vector3.FORWARD * 16.0)
			world.add_child(anchor)
			player.grapple_to(anchor.global_position, Vector3.BACK, anchor)
			player.source.hold = {"harpoon_held": true, "winch_held": true}
		elif move == "direct_reversal":
			player.set_velocity_now(player.state.velocity.bounce(old), "direct_reversal")
		else:
			if move == "pylon_engineer":
				_wall()
			player.source.press = {"jump_pressed": true} if move in ["air_jump", "pylon_engineer"] else {"movement_pressed": true}
		await physics_frame
	var launched: Vector3 = player.state.velocity
	var step := Engine.get_physics_frames()
	t.check(label + " reverses", launched.dot(old) < -5.0, str(launched))
	# Start just outside the two radii, on the side of the new path.
	var side := old.cross(launched).normalized()
	if side == Vector3.ZERO:
		side = Vector3.BACK if old == Vector3.RIGHT else Vector3.RIGHT
	var next := Post.new(player.ball_position() + old * 0.78 + side * 1.89)
	world.add_child(next)
	for i in 8:
		# Slower than a machine that would throw the ball, which lets it pass.
		next.move_and_collide((-old * 9.0 - side * 10.0) / hz)
		await physics_frame
		if next.tick >= 0:
			break
	t.check(label + " meets a later post while moving away", next.tick > step and launched.dot(next.normal) > 0.0 and (not fall or next.normal.y > 0.3),
		str(launched, " along normal ", next.normal, " after ", next.tick - step, " steps"))
	t.check(label + " cannot spend the first approach again", not next.rebounded and next.strike != "stomp" and next.approach == 0.0,
		str(next.strike, " at ", next.approach, " m/s"))
	if move == "haul":
		t.check(label + " keeps its line on the intended target", player.line_stands())
	world.free()
