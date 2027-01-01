extends SceneTree

# The second lunch (second_lunch.gd): once a run, a held key fills health and nothing else.
#
#   --plant-lunch-twice    the run forgets the tin was eaten
#   --plant-lunch-brakes   eating slows the ball
#   --plant-lunch-waits    the item waits for the release with no tin to eat
#   --plant-lunch-unspent  a press that used the item can still eat
#   --plant-lunch-clock    the item gives up by its own press time, not by what was eaten
#   --plant-lunch-deaf     a press while the sign is up does not eat
#   --plant-lunch-both     the press that ate also uses the item

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Redline := preload("res://src/combat/redline.gd")
const SecondLunch := preload("res://src/core/second_lunch.gd")
const RunFacts := preload("res://src/core/run_facts.gd")
const RunState := preload("res://src/core/run_state.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Context := preload("res://src/core/context.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Bindings := preload("res://src/core/bindings.gd")
const Consumables := preload("res://src/build/consumables.gd")
const Runtime := preload("res://src/combat/consumables_runtime.gd")
const LunchTin := preload("res://src/presentation/lunch_tin.gd")
const T := preload("res://tests/support/t.gd")

# The tin stands this deep in the tray's own floor.
const TRAY_M := 0.03

var _t := T.new("second_lunch_test")
var _game
var _source := Intent.Scripted.new()


class AlwaysReady extends SecondLunch:
	func lunch_ready() -> bool:
		return true


class Deaf extends SecondLunch:
	func asks() -> bool:
		return false


class Unspent extends SecondLunch:
	func reset() -> void:
		pass


class OwnClock extends Runtime:
	func _item_tapped(delta: float, down: bool, edge: bool, ready: bool) -> bool:
		var late := not down and _item_press_s >= SecondLunch.HOLD_S
		return super(delta, down, edge, ready) and not late


class Both extends Runtime:
	func _item_tapped(delta: float, down: bool, edge: bool, ready: bool) -> bool:
		if not down:
			_item_ate = false
		return super(delta, down, edge, ready)


func _initialize() -> void:
	_check_rules()
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _fresh(pilot := "pylon_engineer") -> Dictionary:
	var ctx := Context.new()
	ctx.events = GameEvents.new()
	ctx.run = RunState.new(ctx.events)
	ctx.run.begin(ClassDef.by_id(pilot))
	var lunch := SecondLunch.new()
	lunch.setup(ctx)
	var heard := {"eaten": 0}
	ctx.events.lunch_eaten.connect(func(): heard.eaten += 1)
	return {"ctx": ctx, "run": ctx.run, "lunch": lunch, "heard": heard}


# Holds for `seconds` at `hz`, then lets go.
func _hold(lunch, seconds: float) -> void:
	var hz := Engine.physics_ticks_per_second
	for _i in roundi(seconds * hz):
		lunch.step(1.0 / hz, true)
	lunch.step(1.0 / hz, false)


func _check_rules() -> void:
	for pilot in ClassDef.all():
		var p := _fresh(pilot.id)
		p.run.hp = p.run.max_hp * 0.4
		var mass: float = p.run.mass
		_hold(p.lunch, 0.7)
		_t.check("%s: eating fills health, not armour" % pilot.id,
			p.run.hp == p.run.max_hp and p.run.mass == mass and SecondLunch.eaten(p.run) and not p.run.shielded())
		p.ctx.events.free()

	for hz in [60, 90, 120]:
		var c := _fresh()
		c.run.hp = 1.0
		var ticks := 0
		while not SecondLunch.eaten(c.run) and ticks < hz:
			c.lunch.step(1.0 / hz, true)
			ticks += 1
		_t.eq("eaten after 0.6 s at %d Hz" % hz, ticks, roundi(0.6 * hz))
		c.ctx.events.free()

	var tick := 1.0 / Engine.physics_ticks_per_second
	var a := _fresh()
	_hold(a.lunch, 1.0)
	_t.check("at full health the tin stays", not SecondLunch.eaten(a.run) and not a.lunch.lunch_ready())
	a.run.hp = a.run.max_hp * 0.5
	_t.check("hurt, it can be eaten", a.lunch.lunch_ready())
	_hold(a.lunch, 0.5)
	_t.check("let go early: nothing happens", a.run.hp == a.run.max_hp * 0.5 and not SecondLunch.eaten(a.run))
	_hold(a.lunch, 0.5)
	_t.check("and the next hold starts over", not SecondLunch.eaten(a.run))
	_t.check("half health asks for nothing", not a.lunch.asks())
	a.run.hp = a.run.max_hp * 0.3
	a.lunch.step(0.01, false)
	_t.check("below a third, it asks", a.lunch.asks())
	a.lunch.step(SecondLunch.ASKS_S * 0.9, false)
	a.lunch.step(SecondLunch.ASKS_S * 2.0, false, false)
	_t.check("with no signs drawn it does not ask", not a.lunch.asks())
	a.lunch.step(0.01, false)
	_t.check("and that time is not lost", a.lunch.asks())
	_t.check("and still does after 9 s", a.lunch.asks())
	a.lunch.step(SecondLunch.ASKS_S * 0.2, false)
	_t.check("but not for ever, and the tin stays", not a.lunch.asks() and a.lunch.lunch_ready())
	a.run.hp = a.run.max_hp * 0.8
	a.lunch.step(0.01, false)
	a.run.hp = a.run.max_hp * 0.2
	a.lunch.step(0.01, false)
	_t.check("low again, it does not ask twice", not a.lunch.asks())

	var wanted_doc: Dictionary = JSON.parse_string(JSON.stringify(a.run.to_entrance_doc()))
	var b := _fresh()
	_t.check("a save after the hint loads", b.run.from_entrance_doc(wanted_doc))
	b.lunch.step(0.01, false)
	_t.check("and does not send it again, the tin still there", not b.lunch.asks() and b.lunch.lunch_ready())

	_hold(a.lunch, 0.3)
	for _i in 30:
		a.lunch.step(tick, true)
	a.run.damage(5.0, "test")
	for _i in 30:
		a.lunch.step(tick, true)
	_t.check("a hit while holding does not interrupt", SecondLunch.eaten(a.run) and a.run.hp == a.run.max_hp)
	_t.check("eaten, it asks no more", not a.lunch.asks())
	_t.eq("one eaten signal", a.heard.eaten, 1)
	a.run.damage(5.0, "test")
	_t.check("no shield begins", a.run.hp < a.run.max_hp and not a.run.shielded())
	if T.plant_active("--plant-lunch-twice"):
		a.run.extra.erase(SecondLunch.KEY)
	var before: float = a.run.hp
	_hold(a.lunch, 1.0)
	_t.check("once a run", a.run.hp == before and a.heard.eaten == 1 and not a.lunch.lunch_ready())
	a.ctx.events.run_ended.emit(false)
	_t.check("the fact: eaten", RunFacts.happened(a.run, "lunch_eaten=true"))

	var eaten_doc: Dictionary = JSON.parse_string(JSON.stringify(a.run.to_entrance_doc()))
	b.run.from_entrance_doc(eaten_doc)
	b.run.hp = 1.0
	_hold(b.lunch, 1.0)
	_t.check("saved after eating, the tin is gone", b.run.hp == 1.0 and b.lunch.tin() == SecondLunch.Tin.GONE)

	var old := wanted_doc.duplicate(true)
	old.erase(SecondLunch.KEY)
	old.erase(RunFacts.KEY)
	b.run.from_entrance_doc(old)
	_t.check("an old save has a tin", b.lunch.tin() == SecondLunch.Tin.CLOSED and not SecondLunch.eaten(b.run))
	b.ctx.events.run_ended.emit(true)
	_t.check("the run ends uneaten: the fact says no", RunFacts.happened(b.run, "lunch_eaten=false"))
	a.run.begin(ClassDef.by_id("pylon_engineer"))
	_t.check("a new run has a new tin", not SecondLunch.eaten(a.run) and RunFacts.of(a.run).is_empty())

	var same := _fresh()
	same.run.hp = same.run.max_hp * 0.1
	for _i in roundi(SecondLunch.HOLD_S / tick) - 1:
		same.lunch.step(tick, true)
	same.run.damage(same.run.max_hp, "test")
	same.lunch.step(tick, true)
	_t.check("dead in the tick it would be eaten stays dead", same.run.hp == 0.0 and not SecondLunch.eaten(same.run))

	var held := _fresh()
	held.run.hp = 1.0
	held.lunch.reset()
	_hold(held.lunch, 1.0)
	_t.check("a key held from before the attempt does not count", not SecondLunch.eaten(held.run))
	_hold(held.lunch, 0.7)
	_t.check("pressed again, it does", SecondLunch.eaten(held.run))
	for d in [a, b, same, held]:
		d.ctx.events.free()


func _sim(ticks: int) -> void:
	for _i in ticks:
		await physics_frame


func _key(seconds: float) -> void:
	Input.action_press(Bindings.CONSUMABLE_ACTION)
	await _sim(roundi(seconds * Engine.physics_ticks_per_second))
	Input.action_release(Bindings.CONSUMABLE_ACTION)
	await _sim(3)


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	var player = _game.player
	player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(1)
	await _sim(20)
	var ctx = _game.ctx
	var run = ctx.run
	var combat = ctx.spawner
	var tin: LunchTin = player.pod_mount().get_node("LunchTin")
	await process_frame
	_t.check("the run starts with a closed tin in the ball", tin.tin_showing() and not tin.lid_open() and not tin.ring_showing())
	# The hand-built ball has a tray for it on its seat, and draws nothing of the old pod.
	var seat := tin.get_parent().find_child("CraftBall", true, false).find_child("Seat", true, false) as MeshInstance3D
	_check_brace(tin, seat, TRAY_M)
	var seen := tin.find_children("*", "MeshInstance3D", true, false).filter(func(view: MeshInstance3D) -> bool: return view.is_visible_in_tree() and view.layers != 0)
	var _drawn := _t.check("the tin itself is drawn", not seen.is_empty(), "%d parts" % seen.size())
	var eaten := [0]
	ctx.events.lunch_eaten.connect(func():
		eaten[0] += 1
		if T.plant_active("--plant-lunch-brakes"):
			player.set_velocity_now(player.state.velocity * 0.5, "test"))

	if T.plant_active("--plant-lunch-waits"):
		var waits := AlwaysReady.new()
		waits.setup(ctx)
		combat.consumables.lunch = waits
		ctx.lunch = waits
	run.add_consumable(Consumables.CAP_CHARGE)
	Input.action_press(Bindings.CONSUMABLE_ACTION)
	await _sim(5)
	_t.check("full health: the item is used on the press", not run.has_consumable())
	await _sim(Engine.physics_ticks_per_second)
	Input.action_release(Bindings.CONSUMABLE_ACTION)
	await _sim(3)
	_t.check("full health: a hold keeps the tin", ctx.lunch.tin() != SecondLunch.Tin.GONE and eaten[0] == 0)
	run.add_consumable(Consumables.CAP_CHARGE)

	run.hp = run.max_hp * 0.5
	run.since_damage = 0.0
	Input.action_press(Bindings.CONSUMABLE_ACTION)
	await _sim(5)
	_t.check("tin ready: nothing is used on the press", run.has_consumable())
	Input.action_release(Bindings.CONSUMABLE_ACTION)
	await _sim(3)
	_t.check("a tap uses the item on letting go", not run.has_consumable() and eaten[0] == 0,
		"held %s, eaten %d, last %s" % [run.consumables, eaten[0], combat.consumables.last_consumable])

	Input.action_press(Bindings.CONSUMABLE_ACTION)
	await _sim(36)
	await process_frame
	await process_frame
	_t.check("holding: the lid opens and the ring closes on the tin", tin.ring_showing() and tin.lid_open())
	Input.action_release(Bindings.CONSUMABLE_ACTION)
	await _sim(3)
	await process_frame
	await process_frame
	_t.check("let go early: closed again", not tin.ring_showing() and tin.tin_showing() and not tin.lid_open() and eaten[0] == 0)

	run.add_consumable(Consumables.CAP_CHARGE)
	player.reset_to(player.shown_position() + Vector3.UP * 30.0, Vector3(14.0, 0.0, 0.0))
	await _sim(10)
	run.hp = run.max_hp * 0.5
	run.since_damage = 0.0
	await _key(1.0)
	_t.check("in the air, a hold eats it", eaten[0] == 1 and run.hp == run.max_hp and not player.state.grounded)
	_t.check("and the item stays", run.has_consumable())
	await process_frame
	_t.check("the tin is gone from the ball", not tin.tin_showing())
	run.hp = run.max_hp * 0.5
	Input.action_press(Bindings.CONSUMABLE_ACTION)
	await _sim(5)
	_t.check("tin gone: the item is used on the press", not run.has_consumable())
	Input.action_release(Bindings.CONSUMABLE_ACTION)
	await _sim(3)

	# The same tick before and after: eat on a fresh run state and compare the ball.
	run.extra.erase(SecondLunch.KEY)
	run.hp = 1.0
	player.reset_to(player.shown_position(), Vector3(14.0, 3.0, -5.0))
	await _sim(5)
	ctx.lunch.step(0.0, false)
	var velocity: Vector3 = player.state.velocity
	var yaw: float = ctx.camera.global_rotation.y
	ctx.lunch.step(SecondLunch.HOLD_S, true)
	_t.check("eating leaves speed and camera exactly as they were",
		eaten[0] == 2 and player.state.velocity == velocity and ctx.camera.global_rotation.y == yaw and velocity.length() > 5.0,
		"%s -> %s" % [velocity, player.state.velocity])

	await _one_press(ctx, combat)
	await _sign_up(ctx, combat)

	_game.free()
	quit(_t.verdict())


# One box round the tin shut and open, against the pod's own triangles. Only long ones count: they
# are the brace, and the pod's small parts may brush the box.
func _check_brace(tin: LunchTin, pod: MeshInstance3D, tray: float) -> void:
	var into := pod.global_transform.affine_inverse()
	var box := AABB()
	for view: MeshInstance3D in tin.find_children("*", "MeshInstance3D", true, false):
		# The ring is drawn in code; the tin's two models are not.
		if view.mesh is ArrayMesh:
			var one := into * view.global_transform * view.get_aabb()
			box = box.merge(one) if box.has_volume() else one
	box = AABB(box.position + Vector3.UP * tray, box.size - Vector3.UP * tray)
	var faces := pod.mesh.get_faces()
	var through := 0
	for i in range(0, faces.size(), 3):
		var cut := faces.slice(i, i + 3)
		if maxf(cut[0].distance_to(cut[1]), maxf(cut[1].distance_to(cut[2]), cut[2].distance_to(cut[0]))) < 0.4:
			continue
		for k in 3:
			cut[k] -= box.get_center()
		for side in Geometry3D.build_box_planes(box.size * 0.5):
			cut = Geometry3D.clip_polygon(cut, side)
		through += int(not cut.is_empty())
	var _ok := _t.check("the tin, open and shut, is clear of the pod's brace", box.has_volume() and through == 0,
		"%d triangles in %s" % [through, box])


func _key_down(pad: bool, down: bool) -> void:
	if pad:
		var event := InputEventJoypadButton.new()
		event.device = 0
		event.button_index = Bindings.CONSUMABLE_PAD
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	elif down:
		Input.action_press(Bindings.CONSUMABLE_ACTION)
	else:
		Input.action_release(Bindings.CONSUMABLE_ACTION)


# Steps the pocket key on its own clock, one step a frame so a press is seen once.
func _tick(pocket, hz: int, seconds: float) -> void:
	for _i in roundi(seconds * hz):
		pocket.step(1.0 / hz, [])
		await physics_frame


# One press does one thing, whatever health does while the key is down.
func _one_press(ctx, combat) -> void:
	var run = ctx.run
	combat.process_mode = Node.PROCESS_MODE_DISABLED
	var pocket = Runtime.new()
	if T.plant_active("--plant-lunch-clock"):
		pocket = OwnClock.new()
	elif T.plant_active("--plant-lunch-both"):
		pocket = Both.new()
	if T.plant_active("--plant-lunch-unspent"):
		pocket.lunch = Unspent.new()
	pocket.setup(ctx, combat)
	# [name, health at the press, health 0.3 s in, held after that]
	var rows := [
		["hit while held", 1.0, 0.5, 1.0],
		["hit, let go before the lunch", 1.0, 0.5, 0.5],
		["health fills while held", 0.5, 1.0, 0.5],
	]
	for hz in [60, 90, 120]:
		for pad in [false, true]:
			for row in rows:
				_key_down(pad, false)
				await _tick(pocket, hz, 0.1)
				run.extra.erase(SecondLunch.KEY)
				run.clear_consumables()
				run.add_consumable(Consumables.CAP_CHARGE)
				run.hp = run.max_hp * float(row[1])
				run.since_damage = 0.0
				_key_down(pad, true)
				await _tick(pocket, hz, 0.3)
				run.hp = run.max_hp * float(row[2])
				run.since_damage = 0.0
				await _tick(pocket, hz, row[3])
				_key_down(pad, false)
				await _tick(pocket, hz, 0.1)
				var used: bool = not run.has_consumable()
				var ate := SecondLunch.eaten(run)
				# The keys use the item on a press at full health. Anything still waiting
				# eats if the hold got there, and otherwise uses the item on letting go.
				var eats: bool = row[0] == "hit while held" and pad
				_t.check("%s, %s, %d Hz: the press does one thing" % [row[0], "pad" if pad else "keys", hz],
					used == (not eats) and ate == eats, "used %s, ate %s" % [used, ate])
	combat.process_mode = Node.PROCESS_MODE_INHERIT


# While the sign is up a short press eats the lunch and keeps the item. The next press uses it.
func _sign_up(ctx, combat) -> void:
	var run = ctx.run
	combat.process_mode = Node.PROCESS_MODE_DISABLED
	var pocket = Runtime.new()
	if T.plant_active("--plant-lunch-deaf"):
		pocket.lunch = Deaf.new()
	pocket.setup(ctx, combat)
	for hz in [60, 90, 120]:
		for pad in [false, true]:
			var who := "%s, %d Hz" % ["pad" if pad else "keys", hz]
			await _tick(pocket, hz, 0.1)
			run.extra.erase(SecondLunch.KEY)
			run.clear_consumables()
			run.add_consumable(Consumables.CAP_CHARGE)
			run.hp = run.max_hp * 0.28
			run.since_damage = 0.0
			await _tick(pocket, hz, 0.1)
			_key_down(pad, true)
			await _tick(pocket, hz, 0.1)
			_key_down(pad, false)
			await _tick(pocket, hz, 0.1)
			_t.check("sign up, %s: a short press eats the lunch and keeps the item" % who,
				SecondLunch.eaten(run) and run.hp == run.max_hp and run.has_consumable(), "hp %s, item %s" % [run.hp, run.has_consumable()])
			_key_down(pad, true)
			await _tick(pocket, hz, 0.1)
			_key_down(pad, false)
			await _tick(pocket, hz, 0.1)
			_t.check("sign gone, %s: the next press uses the item" % who, not run.has_consumable())
			run.extra.erase(SecondLunch.KEY)
			run.add_consumable(Consumables.CAP_CHARGE)
			run.hp = run.max_hp * 0.28
			run.since_damage = 0.0
			await _tick(pocket, hz, 0.1)
			_key_down(pad, true)
			await _tick(pocket, hz, 0.1)
			run.hp = run.max_hp
			await _tick(pocket, hz, 0.1)
			_key_down(pad, false)
			await _tick(pocket, hz, 0.1)
			_t.check("sign up, %s: health fills during the press, both stay" % who, run.has_consumable() and not SecondLunch.eaten(run))
			run.hp = run.max_hp * 0.28
			@warning_ignore("unsafe_method_access")
			run.extra.erase(SecondLunch.KEY)
			run.since_damage = 0.0
			@warning_ignore("unsafe_method_access")
			ctx.player.reset_to(ctx.player.shown_position() + Vector3.UP * 20.0, Vector3.FORWARD * 33.0)
			@warning_ignore("unsafe_method_access")
			ctx.player.redline.set_mode(Redline.ON)
			@warning_ignore("unsafe_method_access")
			ctx.player.redline.add_heat(Redline.MAX)
			await _tick(pocket, hz, 0.1)
			@warning_ignore("unsafe_method_access")
			var hot: bool = ctx.player.wants_vent() and not pocket.lunch.asks()
			_key_down(pad, true)
			await _tick(pocket, hz, 0.1)
			_key_down(pad, false)
			await _tick(pocket, hz, 0.1)
			@warning_ignore("return_value_discarded")
			_t.check("too hot, %s: the lunch neither asks nor is eaten by a short press" % who, hot and not SecondLunch.eaten(run))
			@warning_ignore("unsafe_method_access")
			ctx.player.redline.clear()
			await _tick(pocket, hz, 0.1)
			@warning_ignore("return_value_discarded", "unsafe_method_access")
			_t.check("cooled, %s: it asks again" % who, pocket.lunch.asks())
	pocket.clear()
	combat.process_mode = Node.PROCESS_MODE_INHERIT
