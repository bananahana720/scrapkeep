# smoke: fixed-fps=60 timeout=400s (twelve wire rooms, each opened by the ball)
# slow: the last wire room is opened in all six parks, at both of its places
# guards: src/world/find_kit.gd wake
# guards: src/world/activities.gd _wake_sleeper
# guards: src/core/pilot_story.gd patch_sleeps_in
extends SceneTree
@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "unsafe_cast")

# The last of the three wire rooms frees a pilot, and the player sees it: the ball breaks the wall, and whoever lay
# behind it comes out to the ball, as from a cage. The ball keeps rolling and the player keeps the controls. It is so
# whichever room comes last and wherever it stands. Nobody lies in two rooms, and nobody lies there once they are free.

const Game := preload("res://src/game.gd")
const Profile := preload("res://src/core/profile.gd")
const FindKit := preload("res://src/world/find_kit.gd")
const FreedRun := preload("res://src/presentation/freed_run.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Intent := preload("res://src/movement/intent.gd")
const Surface := preload("res://src/presentation/character_surface.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const T := preload("res://tests/support/t.gd")

const PATCH := "line_splicer"
const WIRES := ["patch.wire.w1", "patch.wire.w2", "patch.wire.w3"]
const ROGUES := ["rogue_crane", "rogue_skip", "rogue_tender"]
const RUN_UPS := [Vector2(0, 18), Vector2(15, 18), Vector2(-15, 18), Vector2(-45, 22), Vector2(45, 22),
	Vector2(30, 18), Vector2(-30, 18), Vector2(0, 8)]
const RUN_UP_LEVEL_M := 2.0
const RUN_UP_MPS := 26.0
const HASTE_MPS := 60.0
const SHOWN_S := 3.5
const LINE_S := 6.0
# The body and the five pictures it wears are read one in a tick.
const READ_TICKS := 12
const ARRIVED_S := 12.0
const QUIET_S := 3.0
const GREETED_S := 30.0
# They stand on the ball's own level, not down a hole beside the room.
const LEVEL_M := 6.0

var _t := T.new("wire_room_sleeper_test")
var _game: Node
var _picked: Array[String] = []
var _saves := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rule()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.lines.director.picked.connect(func(id: String, moment: String) -> void:
		if moment == "cage_thanks":
			_picked.append(id))
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.bot_driven = false
	_game.ctx.calm = true
	# First, while nobody has read these files yet.
	await _still_loading()
	_behind_the_cover()
	await _not_the_last()
	# They say their line once in a run, so the room where it is heard comes first.
	await _last_room(4, _spots(4)[0], true)
	for stage in range(1, 7):
		for spot: Dictionary in _spots(stage):
			if stage != 4 or spot.site != _spots(4)[0].site:
				await _last_room(stage, spot)
	_game.free()
	quit(_t.verdict())


func _save(settled: Array, free := false) -> Profile:
	var save := Profile.new("user://sleeper_rule.json")
	for id: String in settled:
		save.settle(id)
	if free:
		save.unlock_pilot(PATCH)
	return save


func _rule() -> void:
	var who := func(save: Profile) -> Array: return WIRES.filter(func(id: String) -> bool: return PilotStory.patch_sleeps_in(id, save))
	_t.eq("at first somebody lies in the first world's room", who.call(_save([])), [WIRES[0]])
	_t.eq("found once, they are gone", who.call(_save([WIRES[0]])), [])
	_t.eq("until one room is left", who.call(_save([WIRES[0], WIRES[1]])), [WIRES[2]])
	_t.eq("whichever that is", who.call(_save([WIRES[1], WIRES[2]])), [WIRES[0]])
	_t.eq("a free pilot lies nowhere", who.call(_save([WIRES[0], WIRES[1]], true)), [])
	_t.check("a rogue machine is no room", not PilotStory.patch_sleeps_in("patch.rogue.w1", _save([])))


func _spots(stage: int) -> Array:
	var wire: String = WIRES[_game.ctx.stages.world_of(stage) - 1]
	var out: Array = []
	for seed_n in 64:
		var spot := PilotStory.patch_spot(wire, seed_n, _game.ctx.stages.of(stage).map)
		if not spot.is_empty() and not out.any(func(had: Dictionary) -> bool: return had.site == spot.site):
			spot["seed"] = seed_n
			out.append(spot)
	return out


# A new save in which all rooms but these are found.
func _only_left(left: Array) -> void:
	var profile: Profile = _game.ctx.profile
	_saves += 1
	profile.path = "user://sleeper_%d.json" % _saves
	profile.load_profile()
	for wire: String in WIRES:
		_game.ctx.run.settled.erase(wire)
		if wire not in left:
			profile.settle(wire)
	profile.save()


func _open(stage: int, spot: Dictionary) -> Node3D:
	var world: int = _game.ctx.stages.world_of(stage)
	var wire: String = WIRES[world - 1]
	_game.run.run_seed = spot["seed"]
	_game.run.extra.erase(PilotStory.PATCH_BEATEN)
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	await _frames(6)
	_game.world.ride = null
	_game.events.enemy_killed.emit(ROGUES[world - 1], _game.player.shown_position(), 0)
	await _frames(READ_TICKS)
	var rooms: Array = _game.world.activities.sites.filter(func(s: Node) -> bool: return s.row_id == wire)
	return rooms.front() if rooms.size() == 1 else null


func _sleepers(room: Node3D) -> Array:
	return room.find_children("*", "Node3D", true, false).filter(func(node: Node) -> bool: return node.has_meta(FindKit.SLEEPER))


func _last_room(stage: int, spot: Dictionary, speaks := false) -> void:
	var wire: String = WIRES[_game.ctx.stages.world_of(stage) - 1]
	var at := "%s, %s" % [_game.ctx.stages.of(stage).map, spot.site]
	_only_left([wire])
	var room := await _open(stage, spot)
	if not _t.check("%s: the room stands" % at, room != null):
		return
	_t.eq("%s: one lies in it" % at, _sleepers(room).size(), 1)
	# Nobody says a word in the first seconds of a park.
	if speaks:
		await _quiet()
	_picked.clear()
	var hit := await _ram(room)
	_t.check("%s: the ball opens it" % at, room.done)
	_t.check("%s: the pilot can be chosen" % at, _game.ctx.profile.has_pilot(PATCH) and _game.pilot_unlocked(ClassDef.by_id(PATCH)))
	_t.eq("%s: nobody lies there any more" % at, _sleepers(room).size(), 0)
	var out: Node3D = _game.presentation.neighbours.freed()
	if not _t.check("%s: they are out with the ball" % at, out != null and out.who == "patch"):
		return
	_t.check("%s: it is their own body" % at, out.find_child("AnimationPlayer", true, false) != null)
	_t.check("%s: the ball rolls on" % at, hit > 4.0 and Engine.time_scale == 1.0 and not paused, "%.1f m/s" % hit)
	var seen := 0
	var acted := false
	var off := 0.0
	for i in roundi(SHOWN_S * Engine.physics_ticks_per_second):
		await physics_frame
		if not is_instance_valid(out):
			break
		if out.run.state == FreedRun.RUN:
			off = maxf(off, absf(out.global_position.y - _game.player.ball_position().y))
			if out.seen_by(root.get_camera_3d()):
				seen += 1
				acted = acted or out.run.act > 0.4
	_t.check("%s: seen for a second or more, and for what they do" % at, seen >= 60 and acted, "%d frames, %s" % [seen, acted])
	_t.check("%s: on the ground the ball is on" % at, off < LEVEL_M, "%.1f m" % off)
	if speaks:
		# Their stamp has the screen first, and the line comes after it.
		for i in roundi(LINE_S * Engine.physics_ticks_per_second):
			if not _picked.is_empty():
				break
			await physics_frame
		_t.eq("%s: they say their line, once" % at, _picked, ["patch.freed.any"] as Array[String])


func _quiet() -> void:
	var still := 0
	for i in roundi(GREETED_S * Engine.physics_ticks_per_second):
		still = 0 if _game.ctx.lines.speaking() else still + 1
		if i > ARRIVED_S * Engine.physics_ticks_per_second and still > QUIET_S * Engine.physics_ticks_per_second:
			return
		await physics_frame


# A room with others still to find frees nobody, and whoever lies in the first one sleeps on.
func _not_the_last() -> void:
	_only_left([WIRES[0], WIRES[1]])
	var room := await _open(1, _spots(1)[0])
	_t.eq("first room: one lies in it", _sleepers(room).size(), 1)
	await _ram(room)
	_t.check("first room: found, and nobody is free", room.done and not _game.ctx.profile.has_pilot(PATCH))
	_t.check("first room: they sleep on", _sleepers(room).size() == 1 and _game.presentation.neighbours.freed() == null)


# The ball is faster than the disk: it breaks the wall while the body is still being read. They get up once it is there,
# and everything it wears is there with it, so that no frame waits for the disk.
func _still_loading() -> void:
	var spot: Dictionary = _spots(4)[0]
	_only_left([WIRES[1]])
	_game.run.run_seed = spot["seed"]
	_game.run.extra.erase(PilotStory.PATCH_BEATEN)
	_game.flow.enter_stage(4, Vector3.ZERO, false)
	await _frames(6)
	_game.world.ride = null
	_game.events.enemy_killed.emit(ROGUES[1], _game.player.shown_position(), 0)
	var rooms: Array = []
	while rooms.is_empty():
		await physics_frame
		rooms = _game.world.activities.sites.filter(func(s: Node) -> bool: return s.row_id == WIRES[1])
	var room: Node3D = rooms.front()
	_t.eq("still loading: the room stands and the body is not there yet", _sleepers(room).size(), 0)
	_game.player.reset_to(room.global_position + room.global_basis.z * 3.0 + Vector3.UP, -room.global_basis.z * HASTE_MPS)
	while not room.done:
		await physics_frame
	var early: bool = _game.presentation.neighbours.freed() == null
	_t.check("still loading: the wall breaks before they are there", early)
	var read_before := false
	for i in Engine.physics_ticks_per_second:
		if _game.presentation.neighbours.freed() != null:
			break
		read_before = CraftBall.art_paths(PATCH).all(ResourceLoader.has_cached)
		await physics_frame
	_t.check("still loading: then they come out all the same", _game.presentation.neighbours.freed() != null and _game.ctx.profile.has_pilot(PATCH))
	_t.check("still loading: what they wear was read before they came", read_before)


# A run starts behind a cover, and what takes long about the figure is done there. This is asked of a game that has never
# seated anybody like it.
func _behind_the_cover() -> void:
	Surface.reset_for_tests()
	_only_left([WIRES[1]])
	var hero: Node = _game.presentation.hero_assets
	var figure := (load(hero.pilot_model(PATCH)) as PackedScene).instantiate() as Node3D
	_t.check("behind the cover: nothing is grown before", not Surface.is_grown(figure))
	_game.first_park_drawn()
	_t.check("behind the cover: their fur is grown before the ball rolls", Surface.is_grown(figure) and hero.has_pilot_scene(PATCH))
	figure.free()


# Onto the face of the room along any level line, straight first. Returns how fast the ball is just after.
func _ram(room: Node3D) -> float:
	var front: Vector3 = room.global_basis.z
	var terrain: RefCounted = _game.ctx.terrain
	var floor_y: float = terrain.height(room.global_position.x, room.global_position.z)
	for run_up: Vector2 in RUN_UPS:
		var back := front.rotated(Vector3.UP, deg_to_rad(run_up.x))
		var at: Vector3 = room.global_position + back * run_up.y
		at.y = terrain.height(at.x, at.z)
		if absf(at.y - floor_y) > RUN_UP_LEVEL_M:
			continue
		_game.player.reset_to(at + Vector3.UP * 1.03, -back * RUN_UP_MPS)
		_game.camera.snap(-back)
		for tick in Engine.physics_ticks_per_second:
			await physics_frame
			if room.done:
				await physics_frame
				return _game.player.state.velocity.length()
	return 0.0


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
