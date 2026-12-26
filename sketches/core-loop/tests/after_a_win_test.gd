# smoke: solo timeout=1500s fixed-fps=60
extends SceneTree

# After a win the player reads the gates in quiet, in every park: for as long as the gates stand no machine and no named
# foe starts a blow, none lands and nothing marks the ground, also after a Continue there. A blow already begun is called
# off. The player's own strike ends it, but not a ball left alone that rolls into a machine.
# A card about a knock or a kill does not come up then, neither one that waited for the end of the fight nor a new one.
# What is sold beside the gates says its price, what the purse holds and the key that buys it. Rolling through it costs
# nothing, and the key buys it. No two pieces a rack, the stall or a gate can hold read the same.
# `--hz=60` plays at one tick rate only, `--park=1` in one park.
# PLANT --plant-short-peace -> [nobody starts a blow while the gates stand]
# PLANT --plant-lasting-peace -> [a strike ends the quiet]
# PLANT --plant-begun-blow -> [a blow begun before the win is called off]
# PLANT --plant-lone-ram -> [a ball that rolls by itself keeps the quiet]
# PLANT --plant-late-card -> [the waiting card does not come up after the win]
# PLANT --plant-hit-buys -> [rolling through the stall costs nothing]
# PLANT --plant-blind-stall -> [and with no sign the key buys nothing]
# PLANT --plant-same-name -> [no two pieces read the same]
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Parts := preload("res://src/build/parts.gd")
const Relics := preload("res://src/build/relics.gd")
const RackWords := preload("res://src/ui/rack_words.gd")
const WorldPrompt := preload("res://src/ui/world_prompt.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const ContinuedRun := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")

# Longer than the eight seconds a fallen Warden gives by itself.
const QUIET_S := 14.0
const ANSWER_S := 12.0
const RING_M := 9.0
const FOES := ["chaser", "lobber", "plated_brute", "rogue_crane"]
const RATES := [60, 90, 120]
const DEED := ["Strike", "build", "Three down.", "New synergy"]
const PLACE := ["Dry Well", "world", "A place.", "Found"]

var t := T.new("after_a_win_test")
var _run: ContinuedRun
var _game
var _source := Intent.Scripted.new()
var _blows: Array[String] = []
var _hits: Array[String] = []
# Where the ball came down in this park. It is put back there twice a second, so it strikes nobody by itself.
var _spot := Vector3.ZERO


func _initialize() -> void:
	if not t.refused:
		_play.call_deferred()


func _play() -> void:
	_names()
	var usual := Engine.physics_ticks_per_second
	for hz: int in RATES:
		if not _asked("--hz=", hz):
			continue
		Engine.physics_ticks_per_second = hz
		seed(1)
		_run = ContinuedRun.new(self, "after_a_win_%d" % hz)
		await _run.start(1)
		for stage in range(1, ParkDefs.PARKS.size() + 1):
			if not _asked("--park=", stage):
				continue
			_take_up()
			if stage > 1:
				_game.flow.enter_stage(stage, _game.ctx.terrain.entry_heading(stage) * 14.0, false)
				await _run.built()
			var label := "%d Hz, park %d" % [hz, stage]
			for i in _ticks(6.0):
				if _game.player.state.grounded:
					break
				await physics_frame
			_spot = _game.player.ball_position()
			await _begins_a_blow(label)
			await _wins(label)
			await _quiet(label)
			if stage == 1:
				await _stall(label)
				await _again(label)
			await _rolls_alone(label)
			await _strikes_first(label)
		_run.close()
	Engine.physics_ticks_per_second = usual
	quit(t.verdict())


func _asked(option: String, value: int) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(option):
			return int(arg.trim_prefix(option)) == value
	return true


func _take_up() -> void:
	_game = _run.game
	_game.ctx.calm = true
	_game.player.source = _source
	_game.run.set_max_hp(1.0e6)
	var hurt := func(_amount: float, source: String) -> void: _hits.append(source)
	if _game.events.player_hit.get_connections().all(func(row: Dictionary) -> bool: return row.callable.get_object() != self):
		_game.events.player_hit.connect(hurt)


func _banner() -> Control:
	return _game.presentation.banner


func _wins(label: String) -> void:
	var banner := _banner()
	banner.dismiss(true)
	banner.cards = true
	banner.profile = null
	# One that was never seen, for a card comes once only.
	var id := "knock %s" % label
	var deed: Array = DEED + [id]
	banner.quiet(true)
	banner.show_discovery.callv(deed)
	t.check(label + ": a card waits for the end of the fight", banner.has_queued(id))
	var marks := _marks()
	_game.flow.unseal()
	await _run.ticks(1)
	if not T.plant_active("--plant-begun-blow"):
		marks = _marks()
	t.eq(label + ": a blow begun before the win is called off", marks, 0)
	banner.quiet(false)
	if T.plant_active("--plant-late-card"):
		banner.show_discovery.callv(deed + ["synergy_discovered", null, true])
	await _run.ticks(2)
	t.check(label + ": the waiting card does not come up after the win", not banner.has_queued(id))
	banner.show_discovery.callv(deed)
	t.check(label + ": nor does a new one", not banner.has_queued(id))
	banner.show_discovery.callv(PLACE + ["place " + id])
	t.check(label + ": a place that is found still has its card", banner.has_queued("place " + id))
	banner.dismiss(true)


func _marks() -> int:
	return get_nodes_in_group("enemy").filter(func(foe: Node) -> bool: return foe.kind != "warden" and foe.telegraph() != null).size()


# A machine stands before the ball with its blow marked on the ground.
func _begins_a_blow(label: String) -> void:
	AttackBudget.end_peace()
	var foe = _game.combat.spawn_enemy("drill_crew", _game.ctx.terrain.drop_point(_spot.x + 5.0, _spot.z, 1.5))
	for i in _ticks(8.0):
		if foe.telegraph() != null:
			break
		if i % _ticks(0.25) == 0:
			_game.player.reset_to(_spot, Vector3.ZERO)
			foe.prime_attack()
		await physics_frame
	t.check(label + ": a machine has begun its blow", foe.telegraph() != null)


func _stands() -> void:
	_game.player.reset_to(_spot, Vector3.ZERO)
	await _run.ticks(3)


func _surround() -> void:
	var ball: Vector3 = _game.player.ball_position()
	for i in FOES.size():
		var at := ball + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / FOES.size()) * RING_M
		_game.combat.spawn_enemy(FOES[i], _game.ctx.terrain.drop_point(at.x, at.z, 1.5))


func _quiet(label: String) -> void:
	t.eq(label + ": the gates stand", _game.flow.state_name(), "gates")
	await _stands()
	_surround()
	_blows.clear()
	_hits.clear()
	var marks := 0
	for i in _ticks(QUIET_S):
		if T.plant_active("--plant-short-peace") and i == _ticks(2.0):
			_game.combat.strike(get_nodes_in_group("enemy").filter(func(foe: Node) -> bool: return foe.kind != "warden")[0], "ram", 1.0)
		_listen()
		if i % _ticks(0.5) == 0:
			_game.player.reset_to(_spot, Vector3.ZERO)
		await physics_frame
		marks = maxi(marks, _marks())
	t.eq(label + ": nobody starts a blow while the gates stand", _blows, [] as Array[String])
	t.eq(label + ": none lands", _hits, [] as Array[String])
	t.eq(label + ": nothing marks the ground", marks, 0)


# The same ram, with nobody at the stick for longer than a push lasts.
func _rolls_alone(label: String) -> void:
	await _stands()
	await _run.ticks(_ticks(2.2))
	var struck := await _rams(T.plant_active("--plant-lone-ram"))
	t.check(label + ": a ball that rolls by itself keeps the quiet", struck > 0 and AttackBudget.at_peace(), "%d strikes" % struck)


# Rams a machine beside the ball at 20 m/s and says how often it was struck.
func _rams(driven: bool) -> int:
	for other in get_nodes_in_group("enemy"):
		if other.kind != "warden":
			other.withdraw()
	await _stands()
	var ball := _spot
	var struck := [0]
	var count := func(_enemy: Node3D, _kind: String, _force: float) -> void: struck[0] += 1
	_game.events.enemy_struck.connect(count)
	if driven:
		_source.hold["move"] = Vector2(0.0, 1.0)
	# Something of the park may stand between the ball and the machine on one side.
	for side in 4:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * side / 4)
		var foe = _game.combat.spawn_enemy("plated_brute", _game.ctx.terrain.drop_point(ball.x + way.x * 9.0, ball.z + way.z * 9.0, 1.5))
		_game.player.reset_to(ball, way * 20.0)
		for i in _ticks(1.5):
			if struck[0] > 0 or not is_instance_valid(foe):
				break
			var to: Vector3 = (foe.global_position - _game.player.ball_position()) * Vector3(1.0, 0.0, 1.0)
			_game.player.set_velocity_now(to.normalized() * 20.0, "test")
			await physics_frame
		if struck[0] > 0:
			break
	_source.hold.erase("move")
	_game.events.enemy_struck.disconnect(count)
	await _run.ticks(2)
	return struck[0]


func _strikes_first(label: String) -> void:
	t.check(label + ": there is a quiet to end", _game.flow.state_name() == "gates" and AttackBudget.at_peace())
	var struck := await _rams(true)
	if T.plant_active("--plant-lasting-peace"):
		AttackBudget.make_peace(60.0)
	t.check(label + ": a strike ends the quiet", struck > 0 and not AttackBudget.at_peace(), "%d strikes" % struck)
	_game.player.reset_to(_spot, Vector3.ZERO)
	_surround()
	_blows.clear()
	for i in _ticks(ANSWER_S):
		_listen()
		if i % _ticks(0.5) == 0:
			_game.player.reset_to(_spot, Vector3.ZERO)
		await physics_frame
		if not _blows.is_empty():
			break
	t.check(label + ": and somebody answers", not _blows.is_empty(), str(_blows))


# The run is closed at the gates and taken up again: the quiet is there before anybody can begin.
func _again(label: String) -> void:
	_game.flow.keep_now()
	t.check(label + ": Continue at the gates", await _run.again())
	_take_up()
	await _run.ticks(2)
	t.check(label + ": the quiet is back", _game.flow.state_name() == "gates" and AttackBudget.at_peace())
	await _quiet(label + ", after Continue")


func _stall(label: String) -> void:
	for i in _ticks(6.0):
		if _game.build.gates.visible and not _run.racks("dear").is_empty():
			break
		await physics_frame
	if not t.eq(label + ": a piece hangs beside the gates", _run.racks("dear").size(), 1):
		return
	var rack = _run.racks("dear")[0]
	var hook = rack.hooks[0]
	# It swings down into place once it has hung for a second with the ball in the neighbourhood.
	var near: Vector3 = hook.at() + rack.global_basis.z * 40.0
	for i in _ticks(3.0):
		if hook.open and hook.wait <= 0.0:
			break
		_game.player.reset_to(_game.ctx.terrain.drop_point(near.x, near.z, 1.05), Vector3.ZERO)
		await physics_frame
	if not t.check(label + ": and comes down for sale", hook.open and hook.wait <= 0.0):
		return
	var price: int = rack.price(hook.row)
	_game.run.cogs = price + 60
	var way: Vector3 = -rack.global_basis.z
	await _rolls_at(hook, way)
	var says: Dictionary = _game.build.gates.beside
	t.check(label + ": its sign knows price, purse and key", says.get("price") == price and says.get("purse") == price + 60 and says.get("key") == true, str(says))
	await process_frame
	await process_frame
	var signs: Array = _game.build.gates.get_children().filter(func(node: Node) -> bool: return node is WorldPrompt)
	t.check(label + ": and reads so", signs.size() == 1 and String(signs[0].parts()["detail"]).ends_with("%d cogs, you have %d" % [price, price + 60]) and signs[0].keycap == Glyphs.of("interact"),
		str(signs.map(func(sign: WorldPrompt) -> Array: return [sign.parts(), sign.keycap])))
	var speed: float = _game.player.planar_velocity().length()
	if T.plant_active("--plant-hit-buys"):
		_game.build.racks.buy()
	await _run.ticks(_ticks(0.8))
	t.check(label + ": rolling through the stall costs nothing", _game.run.cogs == price + 60 and rack.purchases == 0 and hook.open, "%d cogs of %d" % [_game.run.cogs, price + 60])
	t.check(label + ": and never slows the ball", _game.player.planar_velocity().length() >= speed - 1.5, "%.1f m/s, then %.1f" % [speed, _game.player.planar_velocity().length()])
	_game.run.cogs = price + 60
	await _stands_past(hook, way)
	if T.plant_active("--plant-blind-stall"):
		_game.build.racks.dear_offers = Callable()
	t.check(label + ": just past it, with the back to it, it is near", _game.build.racks.in_reach())
	_source.press["mount_pressed"] = true
	await _run.ticks(3)
	t.check(label + ": and with no sign the key buys nothing", _game.run.cogs == price + 60 and rack.purchases == 0, "%d cogs of %d" % [_game.run.cogs, price + 60])
	_game.run.cogs = price - 1
	await _rolls_at(hook, way)
	t.check(label + ": with too little there is no key", _game.build.gates.beside.get("key") == false)
	_source.press["mount_pressed"] = true
	await _run.ticks(3)
	t.check(label + ": and the key buys nothing", _game.run.cogs == price - 1 and rack.purchases == 0)
	_game.run.cogs = price + 60
	await _rolls_at(hook, way)
	_source.press["mount_pressed"] = true
	await _run.ticks(3)
	t.check(label + ": the key buys it", _game.run.cogs == 60 and rack.purchases == 1 and hook.row["id"] in _game.run.parts, "%d cogs left" % _game.run.cogs)
	t.check(label + ": and the gates stay as they were", _game.flow.state_name() == "gates" and _game.build.gates.beside.is_empty())


# Three metres past the piece, and it is behind the lens.
func _stands_past(hook, way: Vector3) -> void:
	var from: Vector3 = hook.at() + way * 3.0
	from = _game.ctx.terrain.drop_point(from.x, from.z, 1.05)
	for i in _ticks(2.0):
		if i % 4 == 0:
			_game.player.reset_to(from, Vector3.ZERO)
			_game.camera.snap(way)
		await physics_frame


# Six metres before the piece, on the way to it.
func _rolls_at(hook, way: Vector3) -> void:
	var from: Vector3 = hook.at() - way * 7.0
	from = _game.ctx.terrain.drop_point(from.x, from.z, 1.05)
	# The lens has a long way to come, and the sign has to be read before the key goes with it.
	for i in _ticks(2.0):
		if i % 4 == 0:
			_game.player.reset_to(from, Vector3.ZERO)
			_game.camera.snap(way)
		await physics_frame
	_game.player.reset_to(from, way * 14.0)
	for i in 3:
		await _run.ticks(1)
		await process_frame


func _names() -> void:
	var said := {}
	var twice := []
	var ids := Parts.rows().keys() + Relics.all_ids().map(func(id: String) -> String: return Relics.part_of(id))
	for id: String in ids:
		var full := Parts.display_name(id)
		if T.plant_active("--plant-same-name") and id == Relics.part_of("spare_cell"):
			full = "Spare Cell"
		if said.has(full) and said[full] != id:
			twice.append([full, said[full], id])
		said[full] = id
	t.check("no two pieces read the same", ids.size() > 100 and twice.is_empty(), "%d pieces, twice: %s" % [ids.size(), twice])


func _listen() -> void:
	for foe in get_nodes_in_group("enemy"):
		if foe.kind != "warden" and not foe.attack_phase.is_connected(_on_phase):
			foe.attack_phase.connect(_on_phase.bind(foe.kind))


func _on_phase(facts: Dictionary, kind: String) -> void:
	if facts.phase in ["windup", "strike"]:
		_blows.append("%s of %s" % [facts.phase, kind])


func _ticks(seconds: float) -> int:
	return roundi(seconds * Engine.physics_ticks_per_second)
