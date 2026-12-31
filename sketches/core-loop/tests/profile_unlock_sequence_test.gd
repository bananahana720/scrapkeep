extends SceneTree
# guards: src/boss/boss.gd _step_furnace
# guards: src/ui/screens.gd _on_flow_changed
# guards: src/combat/boss_posture.gd judge

const Secrets := preload("res://src/core/secrets.gd")
const Game := preload("res://src/game.gd")
const Util := preload("res://tools/alpha_gate/probe_util.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const Profile := preload("res://src/core/profile.gd")
const Progress := preload("res://src/core/progress.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Achievements := preload("res://src/core/achievements.gd")
const Intent := preload("res://src/movement/intent.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const T := preload("res://tests/support/t.gd")

# Play each unlock from an empty save. Check the class cards, their hotkeys and
# the profile read back from disk after every change.

# Run-ups onto a room's face: degrees off straight, then metres out.
const RUN_UPS := [Vector2(0, 18), Vector2(15, 18), Vector2(-15, 18), Vector2(-45, 22), Vector2(45, 22),
	Vector2(30, 18), Vector2(-30, 18), Vector2(0, 8)]
const RUN_UP_LEVEL_M := 2.0
const SABLE := "pylon_engineer"
const RIVET := "runner_gunner"
const KEST := "demolitions_caster"
const TARN := "tarn"
const TALLY := "tally"
const CANNON := "remembered_cannon"
const PATCH := "line_splicer"
# A step: its label, the pilot ids it newly opens, and the full selectable set after it.
const SEQUENCE := [
	["rivet_rescue", [RIVET], [SABLE, RIVET]],
	["brindle_routed", [TARN], [SABLE, RIVET, TARN]],
	["leaf_one_returned", [], [SABLE, RIVET, TARN]],
	["dig_rescue", [KEST], [SABLE, RIVET, KEST, TARN]],
	["leaf_two_returned", [], [SABLE, RIVET, KEST, TARN]],
	["mind_quieted", [CANNON], [SABLE, RIVET, KEST, TARN, CANNON]],
	["leaf_three_returned", [TALLY], [SABLE, RIVET, KEST, TARN, TALLY, CANNON]],
	["patch_spliced", [PATCH], [SABLE, RIVET, KEST, TARN, TALLY, CANNON, PATCH]],
]
const PILOT_ROWS_IN_ORDER := ["rivet_rescued", "brindle_routed", "dig_rescued", "mind_quieted", "ledger_balanced", "patch_spliced"]

var _t := T.new("profile_unlock_sequence_test")
var _game
var _earned: Array = []
var _returned := 0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await _frames(5)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.events.achievement_earned.connect(func(id: String): _earned.append(id))
	var profile = _game.ctx.profile
	_t.check("S0 profile under a fresh storage_dir", profile.path.begins_with(_game.storage_dir + "/"), profile.path)
	_t.eq("S0 the profile starts with no pilots", _profile_pilots(profile), [])
	_t.eq("S0 the profile starts with no achievements", Achievements.ids().filter(func(id): return profile.earned(id)), [])
	_game.flow.open_class_select()
	_t.eq("S0 Sable alone is selectable", _selectable(), [SABLE])
	if not await _gate("S0", [SABLE]):
		_finish()
		return
	for step in SEQUENCE:
		if step[0] == "patch_spliced":
			await _wire_rooms()
		else:
			await _emit(step[0])
		var label := "S %s" % step[0]
		_t.eq("%s selectable set" % label, _selectable(), step[2])
		_t.eq("%s profile pilots" % label, _profile_pilots(profile), _rewarded(step[2]))
		_check_disk(label, step[2])
		if not await _gate(label, step[1]):
			break
		if _t.failures > 0:
			break
	_achievements()
	_finish()


func _finish() -> void:
	_game.queue_free()
	quit(_t.verdict())


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


# The game's own order for each step, through the bus (and a scrap station for a leaf hand-in).
func _emit(step: String) -> void:
	var events = _game.events
	match step:
		"rivet_rescue":
			events.world_entered.emit(1)
			events.rescue_completed.emit("rivet")
		"brindle_routed":
			events.world_entered.emit(1)
			events.enemy_killed.emit("brindle", Vector3.ZERO, 0)
			events.boss_defeated.emit()
		"dig_rescue":
			events.world_entered.emit(2)
			events.rescue_completed.emit("dig")
		"mind_quieted":
			events.world_entered.emit(3)
			events.boss_defeated.emit()
		"leaf_one_returned", "leaf_two_returned", "leaf_three_returned":
			if step == "leaf_two_returned":
				# The Waking falls in the Dig and finds leaf two before the bay.
				events.world_entered.emit(2)
				events.boss_defeated.emit()
			_game.screen_key(KEY_1)
			_game.flow.take_start_pick(0)
			_game.flow.enter_stage(1, Vector3.ZERO, false)
			await _frames(10)
			_game.run.cogs = 100000
			Util.ram_hook(_game, Util.hang_rack(_game).hooks[0])
			_t.eq("S %s the rack takes one leaf" % step, _game.progress.leaves_returned(), _returned + 1)
			_returned = _game.progress.leaves_returned()
			await _back_to_select(step)


func _wire_rooms() -> void:
	_game.screen_key(KEY_1)
	_game.flow.take_start_pick(0)
	_game.bot_driven = false
	var rogues := ["rogue_crane", "rogue_skip", "rogue_tender"]
	var run_seed: int = _game.run.run_seed
	for stage in range(1, 7):
		var world: int = _game.ctx.stages.world_of(stage)
		var wire := "patch.wire.w%d" % world
		var map_id: String = _game.ctx.stages.of(stage).map
		var checked := {}
		for seed_n in 64:
			var spot := PilotStory.patch_spot(wire, seed_n, map_id)
			if spot.is_empty() or checked.has(spot.site):
				continue
			checked[spot.site] = true
			# Every seed is a run of its own: it does not know where a rogue fell in the one before.
			_game.run.run_seed = seed_n
			_game.run.extra.erase(PilotStory.PATCH_BEATEN)
			await _breach_wire(stage, world, wire, spot, rogues[world - 1])
			if checked.size() == 2:
				break
		_t.eq("Both locations in " + map_id, checked.size(), 2)
	_game.run.run_seed = run_seed
	_game.bot_driven = true
	await _back_to_select("Patch")


func _breach_wire(stage: int, world: int, wire: String, spot: Dictionary, rogue: String) -> void:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	await _frames(6)
	var wall := Vector2(spot.at[0], spot.at[1])
	var spawn: Vector3 = _game.ctx.terrain.spawn_point(stage)
	var heading: Vector3 = _game.ctx.terrain.entry_heading(stage)
	var entry := Vector2(spawn.x, spawn.z)
	var ahead: Vector2 = entry + Vector2(heading.x, heading.z) * _game.ctx.tuning.f("cruise") * 3.0
	_t.check("Keep the opening roll clear of " + spot.site,
		wall.distance_to(Geometry2D.get_closest_point_to_segment(wall, entry, ahead)) > Secrets.RADIO_HEAR_M)
	var here: Vector3 = _game.player.shown_position()
	var hidden: bool = not _game.codex.known(wire)
	if hidden:
		_t.check("The room needs its clue", not _game.world.activities.sites.any(func(s): return s.row_id == wire))
		_game.player.reset_to(Vector3(wall.x, _game.ctx.terrain.height(wall.x, wall.y) + 1.03, wall.y))
	for repeat in 2:
		_game.events.enemy_killed.emit(rogue, _game.player.shown_position(), 0)
	await _frames(3)
	if hidden:
		_t.check("No wall rises under the ball", not _game.world.activities.sites.any(func(s): return s.row_id == wire))
		_game.player.reset_to(here)
		await _frames(3)
	var rooms: Array = _game.world.activities.sites.filter(func(s): return s.row_id == wire)
	if not _t.eq("The rogue reveals one room in world %d" % world, rooms.size(), 1):
		return
	var room = rooms.front()
	var tell := room.wall.get_node_or_null("FindTell") as AudioStreamPlayer3D
	_t.check("Follow the aerial and its local transmission", room.get_node_or_null("FindAerial") != null and tell != null
		and tell.stream == SfxBank.loop_stream("find_patch") and tell.playing)
	var front: Vector3 = room.global_basis.z
	var expected := Vector2(spot.face[0], spot.face[1]).normalized()
	_t.check("Ram the face named by the clue", Vector2(front.x, front.z).dot(expected) > 0.999
		and Vector2(room.pedestal.x, room.pedestal.z).distance_to(wall) < 4.0)
	await _ram(room, front)
	_t.check("Ram the wall and find " + wire, room.done and _game.codex.known(wire))
	await _frames(2)
	_t.check("The transmission ends on discovery", not is_instance_valid(tell) or not tell.playing)
	_t.eq("Only distinct rooms count", int(_game.progress.count_of("patch_spliced")), world)
	_t.eq("Patch needs all three wires", _game.ctx.profile.has_pilot(PATCH), world == 3)


# The clue names a face. The ground before it may be a short ledge or have rock to one side, so the run-up is
# any level line onto that face, straight first, as a player finds one.
func _ram(room, front: Vector3) -> void:
	var floor_y: float = _game.ctx.terrain.height(room.global_position.x, room.global_position.z)
	for run_up: Vector2 in RUN_UPS:
		var back := front.rotated(Vector3.UP, deg_to_rad(run_up.x))
		var at: Vector3 = room.global_position + back * run_up.y
		at.y = _game.ctx.terrain.height(at.x, at.z)
		if absf(at.y - floor_y) > RUN_UP_LEVEL_M:
			continue
		_game.player.reset_to(at + Vector3.UP * 1.03, -back * 26.0)
		for tick in ceili(1.0 * Engine.physics_ticks_per_second):
			await physics_frame
			if room.done:
				return


func _selectable() -> Array:
	var out: Array = []
	for def in _game.flow.classes:
		if _game.pilot_unlocked(def):
			out.append(def.id)
	return out


func _profile_pilots(profile) -> Array:
	var out: Array = []
	for def in ClassDef.all():
		if profile.has_pilot(def.id):
			out.append(def.id)
	return out


# The pilots the profile holds after a step: every selectable non-starter.
func _rewarded(selectable: Array) -> Array:
	var out: Array = []
	for def in ClassDef.all():
		if selectable.has(def.id) and not def.starter:
			out.append(def.id)
	return out


func _check_disk(label: String, want: Array) -> void:
	_t.check("%s profile.json on disk" % label, FileAccess.file_exists(_game.ctx.profile.path), _game.ctx.profile.path)
	var reloaded := Profile.new(_game.ctx.profile.path)
	_t.check("%s reload succeeds" % label, reloaded.load_profile(), reloaded.last_error)
	var opened: Array = []
	for def in ClassDef.all():
		if def.starter or reloaded.has_pilot(def.id):
			opened.append(def.id)
	_t.eq("%s reloaded selectable set" % label, opened, want)
	_t.eq("%s reloaded pilots match" % label, _profile_pilots(reloaded), _profile_pilots(_game.ctx.profile))


# Every locked card refuses its key and its click; each pilot in fresh starts from its key
# and from its card, or has no card at all while its body is not ready. Returns false when the screen never settles.
func _gate(label: String, fresh: Array) -> bool:
	var flow = _game.flow
	if not await _settle_select(label):
		return false
	var cards: Array = _game.screens.class_cards()
	_t.eq("%s one card per pilot with a body" % label, cards.map(func(c): return c.def), flow.roster())
	for i in flow.roster().size():
		var def = flow.roster()[i]
		if _game.pilot_choosable(def):
			continue
		_game.screen_key(KEY_1 + i)
		_t.check("%s locked %s key starts nothing" % [label, def.id], flow.state_name() == "class_select" and not flow.in_play(), flow.state_name())
		_click(cards[i])
		_t.check("%s locked %s click starts nothing" % [label, def.id], flow.state_name() == "class_select" and not flow.in_play(), flow.state_name())
	for id in fresh:
		var i := _index(id)
		if i < 0:
			_t.check("%s %s is freed and has no card" % [label, id], _game.pilot_unlocked(ClassDef.by_id(id)) and not cards.any(func(c): return c.def.id == id))
			continue
		for how in ["key", "click"]:
			if how == "key":
				_game.screen_key(KEY_1 + i)
			else:
				_click(_game.screens.class_cards()[i])
			_t.check("%s %s %s starts" % [label, id, how], flow.in_play() and _game.run.class_def.id == id, flow.state_name())
			if not await _back_to_select(label):
				return false
	return true


func _index(id: String) -> int:
	return _game.flow.roster().find_custom(func(def): return def.id == id)


func _settle_select(label: String) -> bool:
	for i in 120:
		await physics_frame
		var cards: Array = _game.screens.class_cards()
		if i >= 20 and _game.flow.state_name() == "class_select" and not cards.is_empty() and cards.all(func(c): return not c.disabled):
			return true
	_t.check("%s class select settles" % label, false, _game.flow.state_name())
	return false


func _back_to_select(label: String) -> bool:
	await _frames(20)
	_game.run.damage(99999.0, "test")
	for i in 120:
		await physics_frame
		if _game.flow.state_name() == "dead":
			_game.screen_key(KEY_C)
			return await _settle_select(label)
	_t.check("%s run ends after damage" % label, false, _game.flow.state_name())
	return false


func _achievements() -> void:
	var profile = _game.ctx.profile
	var pilot_rows: Array = Achievements.ids().filter(func(id): return Achievements.reward_of(id).has("pilot"))
	pilot_rows.sort()
	var want: Array = PILOT_ROWS_IN_ORDER.duplicate()
	want.sort()
	_t.eq("A every pilot-reward row is in the sequence", pilot_rows, want)
	for id in PILOT_ROWS_IN_ORDER:
		_t.check("A %s earned" % id, profile.earned(id), id)
		_t.eq("A %s announced once" % id, _earned.count(id), 1)
	_t.eq("A pilot rows announced in game order", _earned.filter(func(id): return PILOT_ROWS_IN_ORDER.has(id)), PILOT_ROWS_IN_ORDER)
	var reloaded := Profile.new(profile.path)
	reloaded.load_profile()
	_t.check("A pilot rows earned on disk", PILOT_ROWS_IN_ORDER.all(func(id): return reloaded.earned(id)), str(PILOT_ROWS_IN_ORDER))
	_t.eq("A three leaves returned", _game.progress.leaves_returned(), Progress.LEDGER_WORLDS)


func _click(control: Control) -> void:
	var at := control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		ev.position = at
		ev.global_position = at
		root.push_input(ev, true)
