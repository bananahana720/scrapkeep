extends SceneTree

# A machine held in the air (hung_machine.gd): on the magnet of a rake and on the roof of the pig launcher, with no game.
# (a) with the ball near, the trolley waits over the middle and the machine swings across the road, alike at 60, 90 and 120 Hz;
# (b) killed where it hangs: the scrap follows it down, once;
# (c) a ball hanging on its line tears it off after a while, no sooner, and the scrap follows;
# (h) a ball that reels itself in does not tear it off, and killed so, it throws the ball on along its way; a shot throws nobody;
# (d) a ball that only passes: it drops alone, behind the ball, and the magnet has a load again;
# (e) killed on the launcher, it takes the launcher along, and pigs run ahead of the ball; passed by, it leaves it standing;
# (i) hung low on a trolley it slides into the ball's way, alike at 60, 90 and 120 Hz, no farther than its row lets it;
# (g) on a cable it sways over the way and ends as the others do;
# (j) passed while a whole pack is on the ball, it stays at its work, alike at 60, 90 and 120 Hz, and comes when there is room
#     and the ball is still about; hurt or hooked by the ball, it comes at once;
# (f) a real enemy stays where it is held, neither walking nor falling, and falls once let go.

const Rake := preload("res://src/world/canal_rake.gd")
const PigRun := preload("res://src/world/pig_run.gd")
const HungLine := preload("res://src/world/hung_line.gd")
const HungMachine := preload("res://src/world/hung_machine.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const Context := preload("res://src/core/context.gd")
const Combat := preload("res://src/combat/combat.gd")
const AugmentKit := preload("res://src/movement/augment_kit.gd")
const Chaser := preload("res://src/combat/chaser.gd")

const RAKE := {"id": "rake", "at": [0, 0], "yaw_deg": 0, "span": 50, "rise": 19, "travel": 14, "period_s": 7.5, "scrap": 10, "crew": "crew",
	"hangs": {"kind": "chaser", "up_m": 9}}
const PIGS := {"id": "pigs", "muzzle": [8, 0], "period_s": 30.0, "crew": "crew", "run": [[8, 0, 2], [0, 20, 9], [0, 300, 9]], "rack": [5, 80], "rack_yaw_deg": 0,
	"perch": {"kind": "chaser", "up_m": 2}}

const LINE := {"id": "line", "at": [0, 0], "yaw_deg": 0, "span": 44, "kind": "chaser", "up_m": 9, "beat": 0.0}

var t := preload("res://tests/support/t.gd").new("hung_machine_test")
var facts := []
var told := []
var passed := []


class FakeGround:
	func height(_x: float, _z: float) -> float:
		return 0.0

	func material_at(_point: Vector3) -> Dictionary:
		return {"material": "rock"}


class FakeEvents:
	signal world_fact(kind: String, at: Vector3)
	signal hung_machine_ended(holder_id: String, how: String, at: Vector3)
	signal hung_machine_passed(holder_id: String)


class FakeState:
	var grounded := true
	var velocity := Vector3.ZERO


class FakeKit:
	var hooked := false
	var anchor_body
	var smash_left := 0.0


class FakePlayer:
	var at := Vector3(0, 1, -120)
	var state := FakeState.new()
	var kit := FakeKit.new()
	var shoved := []

	func ball_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return Vector3(state.velocity.x, 0.0, state.velocity.z)

	func shove(push: Vector3) -> void:
		shoved.append(push)


class FakeBody extends Node3D:
	signal died(at: Vector3, scrap: int)
	var held := false
	var thrown := 0
	var hp := 60.0
	var max_hp := 60.0

	func hang(point: Vector3, _lean: Basis, _delta: float) -> void:
		held = true
		position = point

	func unhang(_velocity: Vector3) -> void:
		held = false
		thrown += 1


class FakeSpawner:
	var root: Node
	var made := []

	func spawn_enemy(_kind: String, at: Vector3) -> Node3D:
		var body := FakeBody.new()
		root.add_child(body)
		body.position = at
		made.append(body)
		return body


class FakeWorld:
	var busy := 0

	func attackers() -> int:
		return busy


class FakeRoot:
	var world := FakeWorld.new()


class FakeCtx:
	var root := FakeRoot.new()
	var terrain := FakeGround.new()
	var events := FakeEvents.new()
	var player := FakePlayer.new()
	var spawner := FakeSpawner.new()
	var destructibles
	var build = null


func _initialize() -> void:
	await process_frame
	_names()
	_waits()
	_killed()
	_torn()
	_smashed()
	_passed()
	_crowded()
	_launcher()
	_line()
	_slides()
	await _real()
	quit(t.verdict())


# A stand-in with a field the game has not got would let every other check here pass on a machine that never comes.
func _names() -> void:
	var real := Context.new().get_property_list().map(func(p: Dictionary) -> String: return p["name"])
	for p: Dictionary in FakeCtx.new().get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			t.check("the game's own context has a %s" % p["name"], p["name"] in real)
	var spawner := Combat.new()
	t.check("the game's spawner makes one", spawner.has_method("spawn_enemy"))
	spawner.free()


func _stand(script: Script, row: Dictionary) -> Array:
	facts.clear()
	told.clear()
	passed.clear()
	var ctx := FakeCtx.new()
	ctx.spawner.root = root
	ctx.events.world_fact.connect(func(kind: String, _at: Vector3) -> void: facts.append(kind))
	ctx.events.hung_machine_ended.connect(func(holder: String, how: String, _at: Vector3) -> void: told.append([holder, how]))
	ctx.events.hung_machine_passed.connect(func(holder: String) -> void: passed.append(holder))
	var pieces := Destructibles.new()
	root.add_child(pieces)
	pieces.build([], {"no_visuals": true, "cruise": 14.0})
	ctx.destructibles = pieces
	var node: Node3D = script.new()
	root.add_child(node)
	node.setup(ctx, row, true)
	# The world builds the crews' bodies after these machines.
	pieces.add_piece({"id": "crew", "tier": 3, "at": Vector3(8, 2.5, -5), "size": Vector3(5, 5, 7), "hp": 60.0})
	return [node, ctx, pieces]


func _go(made: Array, seconds: float, hz := Engine.physics_ticks_per_second) -> void:
	for i in roundi(seconds * hz):
		made[1].player.at += made[1].player.state.velocity / hz
		made[2].advance_clock(1.0 / hz)
		made[0]._physics_process(1.0 / hz)
		made[0]._process(1.0 / hz)


func _drop(made: Array) -> void:
	for body in made[1].spawner.made:
		if is_instance_valid(body):
			body.free()
	made[0].free()
	made[2].free()


func _waits() -> void:
	var ends := []
	for hz: int in [60, 90, 120]:
		var made := _stand(Rake, RAKE)
		_go(made, 6.0, hz)
		var crossings := 0
		var widest := 0.0
		var last: float = made[0].machine_point().x
		for i in 4 * hz:
			_go(made, 1.0 / hz, hz)
			var x: float = made[0].machine_point().x
			crossings += 1 if signf(x) != signf(last) else 0
			widest = maxf(widest, absf(x))
			last = x
		t.check("(a) %d Hz: it crosses the middle twice in the four seconds of a run-up, and stays over the road" % hz,
			crossings >= 2 and widest > 3.0 and widest < 5.0, "%d times, %.1f m" % [crossings, widest])
		ends.append(made[0].machine_point())
		_drop(made)
	t.check("(a) in the same place at every rate", ends[0].distance_to(ends[1]) < 0.4 and ends[2].distance_to(ends[1]) < 0.4, str(ends))
	var far := _stand(Rake, RAKE)
	far[1].player.at = Vector3(0, 1, -900)
	_go(far, 1.0)
	t.eq("(a) nobody hangs there with the ball far off", far[1].spawner.made.size(), 0)
	_drop(far)


func _killed() -> void:
	var made := _stand(Rake, RAKE)
	_go(made, 1.0)
	var body: FakeBody = made[1].spawner.made[0]
	t.check("(b) it hangs 9 m up", body.held and absf(body.position.y - 9.0) < 1.2, str(body.position))
	body.died.emit(body.position, 5)
	_go(made, 3.0)
	t.eq("(b) the scrap follows it down, once", facts, ["rake_let_go", "rake_load_landed"])
	_go(made, Rake.REFILL_S)
	t.eq("(b) and the magnet goes on with its loads", made[0].phase, Rake.CARRYING)
	t.eq("(b) no second machine", made[1].spawner.made.size(), 1)
	t.eq("(b) told to everybody, once", told, [["rake", "killed"]])
	_drop(made)


func _torn() -> void:
	var made := _stand(Rake, RAKE)
	_go(made, 1.0)
	var body: FakeBody = made[1].spawner.made[0]
	made[1].player.kit.hooked = true
	made[1].player.kit.anchor_body = body
	_go(made, HungMachine.BEAR_S * 0.8)
	t.check("(c) it bears the ball for a while", body.held)
	_go(made, HungMachine.BEAR_S * 0.4)
	t.check("(c) and tears off", not body.held and body.thrown == 1 and told == [["rake", "torn"]], str(told))
	_go(made, 3.0)
	t.eq("(c) the scrap follows", facts, ["rake_let_go", "rake_load_landed"])
	_drop(made)


func _smashed() -> void:
	var made := _stand(Rake, RAKE)
	_go(made, 1.0)
	var player: FakePlayer = made[1].player
	var body: FakeBody = made[1].spawner.made[0]
	player.kit.hooked = true
	player.kit.anchor_body = body
	player.kit.smash_left = 1.0
	_go(made, HungMachine.BEAR_S * 2.0)
	t.check("(h) it holds while the ball reels itself in", body.held, str(told))
	player.state.velocity = Vector3(6, 22, 8)
	body.died.emit(body.position, 5)
	t.check("(h) the ball flies on the way it was going, not up", player.shoved.size() == 1 and player.shoved[0].is_equal_approx(Vector3(0.6, 0, 0.8) * HungMachine.THROW_MPS), str(player.shoved))
	_drop(made)
	made = _stand(Rake, RAKE)
	_go(made, 1.0)
	made[1].player.state.velocity = Vector3(0, 0, 20)
	made[1].spawner.made[0].died.emit(Vector3.UP * 9.0, 5)
	t.eq("(h) a shot throws nobody", made[1].player.shoved, [])
	_drop(made)
	var real := AugmentKit.new()
	t.check("(h) the game's own kit counts a smash the same way", "smash_left" in real and "hooked" in real and "anchor_body" in real)


func _passed() -> void:
	var made := _stand(Rake, RAKE)
	made[1].player.state.velocity = Vector3(0, 0, 24)
	_go(made, 5.0)
	var body: FakeBody = made[1].spawner.made[0]
	t.check("(d) it still hangs as the ball goes under", body.held, "ball at %.0f" % made[1].player.at.z)
	_go(made, 1.2)
	t.check("(d) and drops behind it", not body.held and made[1].player.at.z > body.position.z + 10.0, "ball at %.0f" % made[1].player.at.z)
	t.check("(d) alone: the magnet has a load", facts.is_empty() and made[2].state_of(made[0].load_id()) == "intact", str(facts))
	_drop(made)


func _crowded() -> void:
	for hz: int in [60, 90, 120]:
		var made := _behind(hz)
		var body: FakeBody = made[1].spawner.made[0]
		t.check("(j) %d Hz: with six on the ball it stays at its work" % hz, body.held and told.is_empty() and passed == ["rake"], "ball at %.0f" % made[1].player.at.z)
		made[1].root.world.busy = 5
		_go(made, 1.0 / hz, hz)
		t.check("(j) %d Hz: with room it comes" % hz, not body.held and told == [["rake", "let_go"]], str(told))
		_drop(made)
	var far := _behind(90)
	far[1].player.at = Vector3(0, 1, HungMachine.JOIN_M + 5.0)
	far[1].root.world.busy = 0
	_go(far, 1.0)
	t.check("(j) with the ball gone it does not come down to stand about", far[1].spawner.made[0].held)
	far[1].player.at = Vector3(0, 1, HungMachine.JOIN_M - 5.0)
	_go(far, 0.1)
	t.check("(j) and comes when the ball is back near", not far[1].spawner.made[0].held)
	_drop(far)
	var hurt := _behind(90)
	hurt[1].spawner.made[0].hp -= 1.0
	_go(hurt, 0.1)
	t.check("(j) hurt, it comes though there is no room", not hurt[1].spawner.made[0].held)
	_drop(hurt)
	var caught := _behind(90)
	caught[1].player.kit.hooked = true
	caught[1].player.kit.anchor_body = caught[1].spawner.made[0]
	_go(caught, 0.1)
	t.check("(j) hooked, it bears the ball", caught[1].spawner.made[0].held)
	caught[1].player.kit.hooked = false
	_go(caught, 0.1)
	t.check("(j) and comes though there is no room", not caught[1].spawner.made[0].held)
	_drop(caught)


# A rake with six on the ball, and the ball gone under it.
func _behind(hz: int) -> Array:
	var made := _stand(Rake, RAKE)
	made[1].root.world.busy = 6
	made[1].player.state.velocity = Vector3(0, 0, 24)
	_go(made, 6.5, hz)
	made[1].player.state.velocity = Vector3.ZERO
	return made


func _launcher() -> void:
	var made := _stand(PigRun, PIGS)
	made[1].player.at = Vector3(0, 1, -40)
	made[1].player.state.velocity = Vector3(0, 0, 20)
	_go(made, 1.0)
	var body: FakeBody = made[1].spawner.made[0]
	t.check("(e) it stands on the launcher's roof", body.held and absf(body.position.y - 7.0) < 0.1, str(body.position))
	body.died.emit(body.position, 5)
	t.eq("(e) killed, it takes the launcher along", made[2].state_of("crew"), "shattered")
	_go(made, 1.0)
	var out: Array = made[0].rolling()
	t.check("(e) and pigs run ahead of the ball", out.size() == PigRun.BURST_PIGS and out.all(func(p): return p.at.z > made[1].player.at.z + 5.0),
		"%s, ball %.0f" % [out.map(func(p): return roundi(p.at.z)), made[1].player.at.z])
	_drop(made)
	made = _stand(PigRun, PIGS)
	made[1].player.at = Vector3(0, 1, -40)
	made[1].player.state.velocity = Vector3(0, 0, 20)
	_go(made, 4.0)
	t.check("(e) passed by, it jumps down and leaves the launcher standing", not made[1].spawner.made[0].held and made[2].state_of("crew") == "intact" \
			and told == [["pigs", "let_go"]], str(told))
	_drop(made)


func _line() -> void:
	var made := _stand(HungLine, LINE)
	var widest := 0.0
	for i in 40:
		_go(made, 0.1)
		widest = maxf(widest, absf(made[0].machine_point().x))
	var body: FakeBody = made[1].spawner.made[0]
	t.check("(g) it hangs 9 m up and sways", body.held and absf(body.position.y - 9.0) < 0.6 and widest > 1.5 and widest < 2.5, "%s, %.1f m" % [body.position, widest])
	made[1].player.state.velocity = Vector3(0, 0, 30)
	_go(made, 5.0)
	t.check("(g) and drops behind a ball that passed", not body.held and told == [["line", "let_go"]], str(told))
	_drop(made)


func _slides() -> void:
	var low := LINE.merged({"up_m": 1.9, "slides": 12}, true)
	for hz: int in [60, 90, 120]:
		for x: float in [-7.0, 0.0, 9.0]:
			var made := _stand(HungLine, low)
			made[1].player.at = Vector3(x + 3.0, 1, -120)
			made[1].player.state.velocity = Vector3(-0.75, 0, 30)
			while made[1].player.at.z < -0.4:
				_go(made, 1.0 / hz, hz)
			var gap: Vector3 = made[0].machine_point() - made[1].player.at
			t.check("(i) %d Hz, the ball at %+.0f m: it meets it" % [hz, x], absf(gap.x) < 1.5 and absf(gap.y) < 1.2, str(gap))
			_drop(made)
	var wide := _stand(HungLine, low)
	wide[1].player.at = Vector3(30, 1, -120)
	wide[1].player.state.velocity = Vector3(0, 0, 30)
	_go(wide, 3.9)
	t.check("(i) a ball outside its reach stays free of it", wide[0].machine_point().x < 12.0 + HungLine.LOW_SWAY_M + 0.1, str(wide[0].machine_point()))
	_drop(wide)


func _real() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	world.add_child(floor_body)
	var ball := FakePlayer.new()
	ball.at = Vector3(0, 1, -12)
	var body = Chaser.new()
	world.add_child(body)
	body.setup(ball, FakeGround.new(), world, func() -> bool: return true, 1.0)
	var at := Vector3(0, 9, 0)
	for i in 45:
		body.hang(at, Basis.IDENTITY, 1.0 / Engine.physics_ticks_per_second)
		await physics_frame
	t.check("(f) it stays where it is held", body.global_position.distance_to(at) < 0.01 and body.hangs and not body.is_telegraphing(), str(body.global_position))
	body.unhang(Vector3.ZERO)
	for i in 120:
		await physics_frame
	t.check("(f) and falls once let go", not body.hangs and body.global_position.y < 3.0, str(body.global_position))
	world.free()
