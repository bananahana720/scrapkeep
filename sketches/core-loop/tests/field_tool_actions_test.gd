extends SceneTree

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
	game.events.enemy_struck.emit(pack[0], "ram", 30.0)
	game.events.enemy_struck.emit(pack[0], "ram", 30.0)
	await physics_frame
	_t.eq("Repeated contact on one hull cannot close a circuit", _hits.size(), 0)
	var hp: float = pack[2].hp
	var velocity: Vector3 = game.player.state.velocity
	game.events.enemy_struck.emit(pack[1], "ram", 30.0)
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
	for foe in pack:
		foe.queue_free()
	await physics_frame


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
		for tick in 2 * hz:
			run.advance(step)
		rig.ram(pack[1])
		rig.discharge()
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
