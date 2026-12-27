extends SceneTree

const BossPosture := preload("res://src/combat/boss_posture.gd")
const BuildRead := preload("res://src/ui/build_read.gd")
const Foley := preload("res://src/presentation/foley_audio.gd")
const Bank := preload("res://src/presentation/sfx_bank.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Game := preload("res://src/game.gd")
const Gear := preload("res://src/core/field_tools.gd")
const Rows := preload("res://src/presentation/rows.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("field_tool_actions_test")
var _hits := []
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	game.ctx.calm = true
	game.player.source = _source
	game.flow.launch_from_title(ClassDef.by_id("pylon_engineer"))
	for tick in 6:
		await physics_frame
	await _relay(game)
	await _bellows(game)
	await _reel(game)
	var read := BuildRead.new()
	root.add_child(read)
	read.refresh(game.run)
	for id in Gear.ROWS:
		var row: Dictionary = Gear.ROWS[id]
		_t.check("I can look up the fitted move for " + id, "\n".join(read.lines).contains(row.action))
		var phases := ["find", "fit", "active"]
		if id == Gear.RELAY:
			phases.append("armed")
		for phase in phases:
			var cue := Rows.sound("field_tool", {"tool": id, "phase": phase})
			_t.eq("equipment and action pick one physical sound", cue, "field_%s_%s" % [id, phase])
			var stream := Foley.stream(cue)
			_t.check("The tool has its own sound for " + cue, stream != null and stream.get_length() > 0.2 and not stream.stereo)
	_t.eq("no extra chime without a tool", Rows.sound("field_tool"), "")
	_t.eq("a reel has no arming knock", Rows.sound("field_tool", {"tool": Gear.REEL, "phase": "armed"}), "")
	_t.eq("unknown equipment cannot select sounds", Rows.sound("field_tool", {"tool": "other", "phase": "fit"}), "")
	for id in ["field_sign", "field_withdraw"]:
		_t.check("Filing the orders has a sound", Bank.plays_own(id) and Bank.samples(id).size() > 16000)
	read.free()
	game.flow.new_run()
	await physics_frame
	_t.eq("A fresh shift starts with no loaned effects", Gear.active(game.run), [])
	game.free()
	await process_frame
	quit(_t.verdict())


func _relay(game) -> void:
	var base: Vector3 = game.player.shown_position() + Vector3.FORWARD * 12.0
	var pack := []
	for i in 5:
		var at := base + Vector3.RIGHT * (i - 2) * 3.0
		var foe = game.combat.spawn_enemy("chaser", at)
		foe.max_hp = 1000.0
		foe.hp = 1000.0
		foe.set_physics_process(false)
		pack.append(foe)
	game.events.enemy_struck.connect(func(enemy, kind, _force):
		if kind == "arc":
			_hits.append(enemy.get_instance_id()))
	for i in 3:
		await physics_frame
	game.events.enemy_struck.emit(pack[0], "ram", 30.0)
	game.events.enemy_struck.emit(pack[1], "ram", 30.0)
	await physics_frame
	_t.eq("A plain ram has no relay", _hits.size(), 0)
	Gear.fit(game.run, Gear.RELAY)
	var hp_before: float = pack[0].hp
	game.combat.strike(pack[0], "ram", 30.0, "", "disc_punt")
	_t.check("A punted disc hurts the machine without arming the relay",
		pack[0].hp < hp_before and game.build.field_rig.relay_armed_left() == 0.0)
	game.combat.strike(pack[0], "ram", 30.0)
	game.combat.strike(pack[0], "ram", 30.0)
	game.combat.strike(pack[1], "ram", 30.0, "", "disc_punt")
	_t.check("A remote splash cannot spend the first ram", game.build.field_rig.relay_armed_left() > 0.0)
	await physics_frame
	_t.eq("Repeated contact on one hull cannot close a circuit", _hits.size(), 0)
	var hp: float = pack[2].hp
	var velocity: Vector3 = game.player.state.velocity
	game.combat.strike(pack[1], "ram", 30.0, "", "special")
	_t.eq("The relay leaves the ball alone", game.player.state.velocity, velocity)
	for tick in 2:
		await physics_frame
	_t.eq("The second hull sends exactly three arcs through the pack", _hits.size(), 3)
	_t.check("Arcs damage a third machine", pack[2].hp < hp)
	for i in 40:
		game.events.enemy_struck.emit(pack[i % pack.size()], "ram", 30.0)
	await physics_frame
	_t.eq("A crowd produces one bounded burst", _hits.size(), 3)
	_clocks(game, pack)
	await _partners(game, pack)
	_guard_pressure()
	for foe in pack:
		foe.queue_free()
	await physics_frame


func _partners(game, pack: Array) -> void:
	var rig = game.build.field_rig
	var a = pack[0]
	var b = pack[1]
	b.global_position = a.global_position + Vector3.RIGHT * 18.0
	for pair in [[a, b], [b, a]]:
		rig.reset()
		_hits.clear()
		for body in pair:
			game.events.enemy_struck.emit(body, "ram", 30.0)
		rig.discharge()
		var partners := _hits.has(a.get_instance_id()) and _hits.has(b.get_instance_id())
		_t.check("Both rammed hulls conduct beyond ordinary chain reach", partners and _hits.size() <= 3, str(_hits))

	rig.reset()
	_hits.clear()
	var cancel := func(_enemy, kind, _force):
		if kind == "arc":
			rig.reset()
	game.events.enemy_struck.connect(cancel)
	rig.ram(a)
	rig.ram(b)
	rig.discharge()
	game.events.enemy_struck.disconnect(cancel)
	_t.eq("A reset during the first strike stops the remaining arcs", _hits.size(), 1)

	# The horde can reuse a single body between two rams.
	var world = game.ctx.root
	var crowded: bool = world.get_meta("horde_active", false)
	var at: Vector3 = a.global_position + Vector3.BACK * 55.0
	var foe = game.combat.spawn_enemy("lobber", at)
	for return_to_pair in [true, false]:
		rig.reset()
		_hits.clear()
		var hull: int = foe.get_instance_id()
		rig.ram(foe)
		world.set_meta("horde_active", true)
		foe.take_damage(foe.hp + 1.0)
		world.set_meta("horde_active", crowded)
		await process_frame
		await physics_frame
		foe = game.combat.spawn_enemy("lobber", at)
		foe.max_hp = 100.0
		foe.hp = foe.max_hp
		foe.set_physics_process(false)
		_t.eq("The pool reissued the same body", foe.get_instance_id(), hull)
		rig.ram(foe if return_to_pair else a)
		rig.discharge()
		if return_to_pair:
			_t.eq("A fresh machine closes the pair and gets one hit", _hits.count(hull), 1)
		else:
			_t.check("A replacement out of range inherits no strike", _hits.has(a.get_instance_id()) and not _hits.has(hull))
	foe.queue_free()
	rig.reset()


func _guard_pressure() -> void:
	var guard := BossPosture.new({"curve": 2.0})
	var hit := {"kind": "arc", "punch": 24.0, "plating": 105.0, "heft": 1.0, "frame": 5}
	var plain: float = guard.judge(hit).gain
	hit.circuit = true
	hit.punch = 0.0
	_t.eq("An unpowered arc adds no guard pressure", guard.judge(hit).gain, 0.0)
	hit.punch = 24.0
	var charged: float = guard.judge(hit).gain
	_t.check("Closing a circuit loads a guard more than a stray arc", charged > plain and charged < guard.base.ram)
	for plating in [80.0, 105.0, 160.0, 320.0]:
		hit.plating = plating
		var last := 0.0
		for heft in [1.0, 1.5, 2.2, 4.0, 14.0]:
			hit.heft = heft
			var charge := guard.judge(hit)
			_t.check("Carried mass raises pressure up to one ram", charge.gain >= last and charge.gain <= guard.base.ram)
			last = charge.gain
	guard.posture = 98.0
	guard.apply(guard.judge(hit), 5)
	_t.check("A circuit cannot open the core", guard.posture > 98.0 and guard.posture < guard.FULL and not guard.staggered)
	guard.staggered = true
	guard.stagger_frame = 4
	var open := guard.judge(hit)
	_t.check("An open core still needs a finishing blow", not open.crack and not open.shatter and open.dealt == 0.0)
	guard.staggered = false
	guard.posture = 0.0
	guard.shatter_frame = 5
	_t.eq("A circuit cannot pay again as a core breaks", guard.judge(hit).gain, 0.0)


func _clocks(game, pack: Array) -> void:
	var rig = game.build.field_rig
	var run = game.run
	var equipped := Gear.active(run)
	var pulses := []
	var log_pulse := func(id: String, phase: String, _at: Vector3): pulses.append([id, phase])
	game.events.field_tool.connect(log_pulse)
	var at: Vector3 = game.player.shown_position()
	Gear.fit(run, Gear.BELLOWS)
	for hz in [60, 90, 120]:
		var step := 1.0 / float(hz)
		var label := " at %d Hz" % hz
		rig.reset()
		pulses.clear()
		rig.ram(pack[0])
		_t.check("The rail shows the two-second window" + label, game.hud.buff_rows().any(func(row): return row.id == Gear.RELAY and is_equal_approx(row.left_s, 2.0)))
		for tick in 2 * hz:
			run.advance(step)
		rig.ram(pack[1])
		rig.discharge()
		_t.check("The window closes on discharge" + label, not game.hud.buff_rows().any(func(row): return row.id == Gear.RELAY))
		_t.eq("Closed at the two-second boundary" + label, pulses, [[Gear.RELAY, "armed"], [Gear.RELAY, "active"]])
		for tick in int(1.5 * hz) - 1:
			run.advance(step)
		rig.ram(pack[2])
		_t.eq("Relay still cooling" + label, pulses.size(), 2)
		run.advance(step)
		rig.ram(pack[2])
		_t.eq("Relay resets on time" + label, pulses.size(), 3)
		for tick in 2 * hz + 1:
			run.advance(step)
		rig.ram(pack[3])
		rig.discharge()
		_t.eq("A late second hit starts a new pair" + label, pulses.back(), [Gear.RELAY, "armed"])
		rig.ram(pack[4])
		rig.reset()
		rig.discharge()
		_t.eq("A stage reset cancels a queued burst" + label, pulses.size(), 4)
		pulses.clear()
		rig.slam(at)
		for tick in 4 * hz - 1:
			run.advance(step)
		rig.slam(at)
		_t.eq("One vent per cooldown" + label, pulses, [[Gear.BELLOWS, "active"]])
		run.advance(step)
		rig.slam(at)
		_t.eq("Bellows refill on time" + label, pulses.size(), 2)
	game.events.field_tool.disconnect(log_pulse)
	rig.reset()
	Gear.restore(run, equipped)


func _bellows(game) -> void:
	var field = game.build.field
	field.clear()
	var at: Vector3 = game.player.shown_position()
	game.events.slammed.emit(at, 1.0, 1.0)
	await physics_frame
	_t.eq("An ordinary slam leaves no steam on dry ground", field.steam_cloud_count(), 0)
	Gear.fit(game.run, Gear.BELLOWS)
	game.events.slammed.emit(at, 1.0, 1.0)
	game.events.slammed.emit(at, 1.0, 1.0)
	for tick in 3:
		await physics_frame
	_t.eq("A slam on dry ground makes one working lift", field.steam_cloud_count(), 1)
	if field.steam_cloud_count() == 1:
		_t.check("The cloud reaches the player", int(field.steam_clouds()[0].lifts) > 0)
		var cloud: Dictionary = field.steam_clouds()[0]
		var pack: Array = range(30).map(func(i: int): return game.combat.spawn_enemy("chaser", at + Vector3(150.0 + 4.0 * i, 5.0, 0.0)))
		await physics_frame
		await physics_frame
		var before := int(cloud.lifts)
		for tick in 6:
			await physics_frame
		_t.check("The pack counts as a crowd", bool(game.get_meta("horde_active", false)) or bool(root.get_meta("horde_active", false)))
		_t.eq("In a crowd the cloud lifts on every tick", int(cloud.lifts) - before, 6)
		for enemy in pack:
			enemy.queue_free()
		await physics_frame
		var reaction: Dictionary = game.build.apply_element("arc", at, "test")
		_t.eq("Lightning spends the lift on a storm pulse", reaction.get("behaviour"), "storm_pulse")
		_t.eq("The spent cloud is gone", field.steam_cloud_count(), 0)
		game.events.slammed.emit(at, 1.0, 1.0)
		await physics_frame
		_t.eq("Consuming the cloud does not reset the bellows", field.steam_cloud_count(), 0)
	field.clear()


func _reel(game) -> void:
	var p = game.player
	var start: Vector3 = p.shown_position() + Vector3.UP * 40.0
	Gear.fit(game.run, Gear.REEL)
	p.reset_to(start, Vector3.ZERO)
	p.state.air_actions = 0
	p.grapple_to(start + 16.0 * Vector3.UP, Vector3.DOWN)
	_source.press = {"harpoon_released": true}
	for tick in 2:
		await physics_frame
	_t.eq("A dead drop cannot mint a jump", p.state.air_actions, 0)
	for pass_index in 2:
		p.set_velocity_now(Vector3.RIGHT * 20.0)
		p.grapple_to(p.shown_position() + 16.0 * Vector3.UP, Vector3.DOWN)
		_source.press = {"harpoon_released": true}
		for tick in 2:
			await physics_frame
		_t.check("A taut launch keeps the slingshot", p.state.velocity.x > 20.0)
		_t.eq("One spare jump per flight", p.state.air_actions, 1 if pass_index == 0 else 0)
		if pass_index == 0:
			_source.press = {"jump_pressed": true}
			for tick in 2:
				await physics_frame
			_t.check("The banked jump is playable", p.state.velocity.y > 2.0 and p.state.air_actions == 0)
