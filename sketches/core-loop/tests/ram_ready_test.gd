extends "res://tests/thunder_test.gd"
# slow: the sign at 60, 90 and 120 Hz, then on every kind of machine

const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const RamReady := preload("res://src/presentation/ram_ready.gd")

# The guns open a machine and the ball finishes it (src/presentation/ram_ready.gd):
#   a  a shot that leaves less than one ram at cruising speed takes looses the lid once, with its sound and a pulse
#   b  the ball's own hits, a machine that one ram wrecks at full health, and the switch off never do
#   c  the ram that wrecks an opened machine kicks harder than one that wrecks the same machine unopened
#   d  the lid shuts when the machine is mended and when the next park begins, and it takes no health
#   g  its colours are neither danger nor goal
#   h  the plate hangs on the metal of every kind
#   i  the shape of the metal is worked out before the fight
#   k  it promises only what a ram then does, also through armour and plates, and its smoke thins out
#   e  a shot ticks on the pad, but never over the feel of a ram (j: nor does the sign)

const FULL := 400.0

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "untyped_declaration")


func _init() -> void:
	t = T.new("ram_ready_test")


func _cases() -> void:
	var ready = _game.presentation.ram_ready
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var ram := await _one_ram()
		var low := ram * 0.5
		var enemy := await _hurt("turret", ram * 1.5)
		t.check("a %d: above one ram it stays shut" % hz, not RamReady.ready_for_ram(enemy))
		_audio.cue_log.clear()
		await _strike_to(enemy, "turret", low)
		t.check("a %d: below one ram it opens" % hz, RamReady.ready_for_ram(enemy) and enemy.has_node("LooseLid"))
		t.near("d %d: and that costs it nothing" % hz, enemy.hp, low, 0.01)
		t.eq("a %d: it is felt once" % hz, _times(_moved(), "ram_ready"), 1)
		await _strike_to(enemy, "turret", low * 0.5)
		t.eq("a %d: a second shot opens nothing more" % hz, _times(_moved(), "ram_ready"), 0)
		enemy.hp = FULL
		await _quiet(0.1)
		t.check("d %d: mended, it shuts" % hz, not RamReady.ready_for_ram(enemy) and not enemy.has_node("LooseLid"))
		enemy.queue_free()
		var rammed := await _hurt("ram", low)
		t.check("b %d: the ball's own hit opens nothing" % hz, not RamReady.ready_for_ram(rammed))
		rammed.queue_free()
		var light := await _hurt("turret", low, ram * 0.9)
		t.check("b %d: nor a machine one ram wrecks anyway" % hz, not RamReady.ready_for_ram(light))
		light.queue_free()
		Thunder.on = false
		var off := await _hurt("turret", low)
		t.check("b %d: nor with the switch off" % hz, not RamReady.ready_for_ram(off))
		off.queue_free()
		Thunder.on = true
		var plain := await _wreck_kick("ram", low)
		var opened := await _wreck_kick("turret", low)
		t.check("c %d: the ram after a gun's opening kicks harder" % hz, opened > plain * 1.2 and plain > 0.0, "%.3f %.3f" % [plain, opened])
		var left := await _hurt("turret", low)
		_game.events.stage_entered.emit(1, false)
		t.check("d %d: the next park shuts them all" % hz, not RamReady.ready_for_ram(left))
		left.queue_free()
	await _keeps_its_word()
	await _looks()
	await _shots()
	t.check("a it was opened often enough to judge", ready.opened >= 6, "%d" % ready.opened)


# k: whatever armour or plate a machine wears, a machine that shows the sign is wrecked by a ram at cruising speed, and
# one that shows none at the same health is not. Its smoke then thins out instead of vanishing.
func _keeps_its_word() -> void:
	var cruise: float = _game.player.tuning.tier_cruise()
	var shown := 0
	for kind: String in ["drill_crew", "plated_brute", "chaser"]:
		for bare: bool in [false, true]:
			for left: float in [14.0, 22.0, 30.0]:
				await _quiet(0.1)
				var enemy: Node3D = _game.ctx.spawner.spawn_enemy(kind, _game.player.ball_position() + FAR * 3.0 + Vector3.UP * 12.0)
				enemy.process_mode = Node.PROCESS_MODE_DISABLED
				enemy.max_hp = FULL
				enemy.hp = FULL
				if bare and enemy.get("plates") != null:
					enemy.plates = 0
				await _strike_to(enemy, "turret", left)
				var says := RamReady.ready_for_ram(enemy)
				shown += int(says)
				_game.ctx.spawner.strike(enemy, "ram", cruise)
				var gone: bool = not is_instance_valid(enemy) or enemy.is_dead()
				t.eq("k %s, %s, %d left: the sign says what the ram does" % [kind, "bare" if bare else "plated", roundi(left)], says, gone)
				if is_instance_valid(enemy):
					enemy.queue_free()
	t.check("k it was shown often enough to judge", shown >= 6, "%d" % shown)
	var ready: Node = _game.presentation.ram_ready
	for by: String in ["ram", "mended"]:
		await _quiet(1.8)
		var enemy := await _hurt("turret", 6.0)
		await _quiet(0.2)
		if by == "ram":
			_game.ctx.spawner.strike(enemy, "ram", cruise)
		else:
			enemy.hp = FULL
		await physics_frame
		await physics_frame
		await process_frame
		var left_over := ready.get_children().filter(func(one: Node) -> bool: return one is CPUParticles3D and not one.is_queued_for_deletion())
		t.eq("k %s: the smoke outlives the sign" % by, left_over.size(), 1)
		t.check("k %s: and makes no new puffs, but moves" % by, left_over.all(func(one: CPUParticles3D) -> bool: return not one.emitting and one.is_processing_internal()))
		await _quiet(1.8)
		t.eq("k %s: then it is gone" % by, ready.find_children("*", "CPUParticles3D", false, false).size(), 0)
		if is_instance_valid(enemy):
			enemy.queue_free()


# f: the plate and the smoke fit the machine, whatever scale its body has, and only the nearest machines burn.
func _looks() -> void:
	var low := await _one_ram() * 0.5
	var open := []
	for i in RamReady.BURNING + 2:
		open.append(await _hurt("turret", low))
	var enemy: Node3D = open[0]
	var lid := enemy.get_node("LooseLid") as Node3D
	var smoke := lid.get_node("Smoke") as CPUParticles3D
	t.near("f the plate has the size of the machine", lid.global_basis.get_scale().x, float(enemy.get("radius")) * RamReady.DRAWN, 0.02)
	t.near("f the smoke is measured in metres", smoke.global_basis.get_scale().x, 1.0, 0.02)
	t.check("f and its puffs keep the size they are given", (smoke.mesh.surface_get_material(0) as BaseMaterial3D).billboard_keep_scale)
	await _quiet(0.1)
	t.eq("f only the nearest burn", open.filter(func(one): return one.get_node("LooseLid/Smoke").emitting).size(), RamReady.BURNING)
	for one in open:
		one.queue_free()
	await _quiet(0.1)
	_colours()
	await _hangs()


# g: red is danger and amber is the goal, so neither the plate nor the flame may have them.
func _colours() -> void:
	for tone: Color in [RamReady.FACE, RamReady.TEAR, RamReady.FLAME]:
		t.check("g %s is neither the red of danger nor the amber of the goal" % tone.to_html(false), tone.s < 0.7, "%.2f" % tone.s)


# h: on every kind the plate hangs on metal that is drawn, and stays there when that part moves.
func _hangs() -> void:
	for kind in ["lobber", "hooker"]:
		var holder := BakeWarm.spawn_view(load("res://src/combat/%s.gd" % kind), _game, _game.player, null)
		BakeWarm.death_warm(holder)
		var enemy: Node3D = _game.ctx.spawner.spawn_enemy(kind, _game.player.ball_position() + FAR * 3.0 + Vector3.UP * 12.0)
		var bare := RamReady.metal_views(enemy).filter(func(row): return not row[0].mesh.has_meta(RamReady.SHAPE))
		t.check("i %s: its shape is known before the fight" % kind, not RamReady.metal_views(enemy).is_empty() and bare.is_empty(), str(bare))
		holder.queue_free()
		enemy.queue_free()
		await physics_frame
	for kind in ["chaser", "lobber", "hooker", "mag_trapper", "plated_brute", "netcaster", "gyro_jammer", "swatter", "winch_drone"]:
		var enemy: Node3D = _game.ctx.spawner.spawn_enemy(kind, _game.player.ball_position() + FAR * 3.0 + Vector3.UP * 12.0)
		await _quiet(0.1)
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
		_game.presentation.ram_ready.open(enemy)
		await physics_frame
		await physics_frame
		var arm: Node3D = enemy.get_node("LooseLid").get_child(0)
		var found := RamReady.metal_of(enemy)
		t.check("h %s: there is metal to hang on" % kind, not found.is_empty() and arm.visible)
		if not found.is_empty():
			var part: Node3D = found["part"]
			var spot: Vector3 = found["spot"]
			t.near("h %s: the plate hangs on it" % kind, arm.global_position.distance_to(part.global_transform * spot), 0.0, 0.02)
			t.check("h %s: within its own body" % kind, absf(arm.global_position.y - enemy.global_position.y) <= float(enemy.get("radius")) * 1.4)
			part.position.y += 0.5
			await physics_frame
			await physics_frame
			t.near("h %s: and moves with it" % kind, arm.global_position.distance_to(part.global_transform * spot), 0.0, 0.02)
		enemy.queue_free()
		await physics_frame


func _shots() -> void:
	await _quiet(1.0)
	var from: Vector3 = _game.player.shown_position()
	_game.ctx.events.shot_fired.emit("arc_gun", from, from + FAR)
	t.check("e a shot ticks", _juice.rumble_log.any(func(row): return row[0] == "shot_fired" and row[4]), "%s" % [_juice.rumble_log])
	t.check("e lightly", _strength(_moved(), "shot_fired") < 0.1)
	await _quiet(1.0)
	_juice.rumble("ram")
	_game.ctx.events.shot_fired.emit("arc_gun", from, from + FAR)
	t.eq("e never over a ram", _juice.rumbling(), "ram")
	await _quiet(1.0)
	var alone := _machine(FULL, 0)
	var beside := _machine(FULL, 0)
	await _quiet(1.0)
	_game.presentation.ram_ready.open(alone)
	t.eq("j the sign is felt by itself", _juice.rumbling(), "ram_ready")
	await _quiet(1.0)
	_juice.rumble("ram")
	_game.presentation.ram_ready.open(beside)
	t.eq("j the sign never cuts off a ram", _juice.rumbling(), "ram")
	await _quiet(1.0)
	_juice.rumble("ram", 0.6)
	_juice.rumble("heat_redline")
	t.eq("j a danger is felt over a light ram", _juice.rumbling(), "heat_redline")
	await _quiet(1.0)
	_juice.rumble("heat_redline")
	_juice.rumble("ram_ready")
	await _quiet(0.3)
	t.eq("j the sign leaves the burning fuse its rumble", _juice.rumbling(), "heat_redline")
	_juice.rumble("ram")
	t.eq("j a ram is still felt over it", _juice.rumbling(), "ram")
	alone.queue_free()
	beside.queue_free()


# What one ram at cruising speed takes from a machine at rest.
func _one_ram() -> float:
	var enemy := _machine(FULL, 0)
	await _quiet(0.1)
	var ram := float(_game.ctx.spawner.resolve(enemy, "ram", _game.player.tuning.tier_cruise())["dealt"])
	enemy.queue_free()
	return ram


func _hurt(kind: String, left: float, full := FULL) -> Node3D:
	await _quiet()
	var enemy := _machine(full, 0)
	enemy.max_hp = full
	await _strike_to(enemy, kind, left)
	return enemy


# One hit of this kind, and the health it leaves.
func _strike_to(enemy: Node3D, kind: String, left: float) -> void:
	await _quiet(0.3)
	_game.ctx.spawner.strike(enemy, kind, 1.0)
	enemy.hp = left
	await physics_frame
	await physics_frame
	await process_frame


func _wreck_kick(by: String, left: float) -> float:
	var enemy := await _hurt(by, left)
	await _quiet(1.2)
	_juice.thump_kick = 0.0
	_game.ctx.spawner.strike(enemy, "ram", 60.0)
	await process_frame
	await process_frame
	t.check("the ram wrecks it", not is_instance_valid(enemy) or enemy.is_dead())
	return _juice.thump_kick
