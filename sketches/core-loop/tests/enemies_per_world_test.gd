extends SceneTree
# guards: src/world/director.gd _whose_turn
# guards: src/combat/pack_muster.gd cast

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const CampActs := preload("res://src/combat/camp_acts.gd")
const T := preload("res://tests/support/t.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const AlphaDefs := preload("res://src/core/alpha_defs.gd")
const Roster := preload("res://src/combat/roster.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const PartGuard := preload("res://src/world/part_guard.gd")
const Director := preload("res://src/world/director.gd")
const Cards := preload("res://src/world/director_cards.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const AmbushAltar := preload("res://src/world/ambush_altar.gd")
const Activities := preload("res://src/world/activities.gd")
const ParkMachines := preload("res://src/world/park_machines.gd")
const Dispatcher := preload("res://src/combat/dispatcher.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const CrownCrews := preload("res://src/world/crown_crews.gd")
const SmashKits := preload("res://src/world/smash_kits.gd")

# Every ordinary fight belongs to its world and is small enough to read:
# - the authored rows of all six parks name only kinds that live there, three to six of
#   them, with one leader, at a price the director can pay;
# - the director, over many seeds, arrives with nothing else;
# - every other path that can bring an enemy into a park (outposts, altars, relays, pockets,
#   yards, wards, haulers, yard locks, overtime, rising threat, waking machines) is handed
#   strangers and an oversized pack, and still sends locals, six at most, one leader.
# The seventh and eighth park borrow machines. MACHINES_FROM names the worlds theirs may come from, and their packs and held
# machines are held to it just as strictly.
# A path that spawns on its own instead of asking the muster fails here by name.
# A machine that somebody holds (a crew at its work, on a rake, a cable or a launcher's roof) is part of the place. It has to
# live there like any other, but it counts among the arrivals only once it is let go.
# PLANT --plant-stranger-lent -> [park_track spine_line holds its own]
# PLANT --plant-let-go -> [stage 1 arrivals on the ground]
# PLANT --plant-stranger-held -> [holds its own]
# PLANT --plant-second-shift -> [no Crown post is staffed by more than two]
# PLANT --plant-no-opening -> [stage 6 arrivals on the ground]

const STRANGERS := ["deflector", "splitter", "jolt_layer", "chaser", "burrower", "kite_drone", "linker", "lobber"]
const DOOR_RULES := {"pocket": "enemy_camp", "ring": "ambush_altar", "relay": "hold_the_relay",
	"outpost": "enemy_camp", "stocktake": "stocktake_yard", "hauler": "hauler_bounty"}
const MACHINES_FROM := {"park_kilns": [4, 1, 2], "park_track": [3]}
const SEEDS := 12
const DIRECTOR_S := 240
const LANDING_STEPS := 30
# The only places that may put a body down without asking the muster, and how often:
# bosses, wardens, vaults, site rogues, pieces of another machine, and the two doors
# the muster itself uses. And the Crown's posts: two workers at a machine who defend
# it are not a pack and have no leader, so _crown_posts() holds each home to a kind
# that lives there and each post to two bodies. And four places whose machine is named by the park's own rows: whoever is
# held at the start (hung_machine.gd), who guards a part (part_guard.gd), the false lamps that get up and who races or
# works beside a camp (both in world.gd). _placed() reads every such row.
const RAW_SPAWNS := {
	"res://src/combat/combat.gd": 1,
	"res://src/combat/fleet.gd": 3,
	"res://src/combat/pack_muster.gd": 1,
	"res://src/combat/splitter.gd": 2,
	"res://src/core/flow.gd": 1,
	"res://src/dev/dev_fight.gd": 2,
	"res://src/world/activities.gd": 2,
	"res://src/world/crown_crews.gd": 1,
	"res://src/world/hung_machine.gd": 1,
	"res://src/world/part_guard.gd": 1,
	"res://src/world/world.gd": 9,
}

var _t := T.new("enemies_per_world_test")
var _game
var _spawned: Array = []
var _unprepared := {}
var _posts := 0
var _lamps := 0


func _initialize() -> void:
	_rows()
	_t.eq("nothing else spawns without the muster", _raw_spawns("res://src"), RAW_SPAWNS)
	_run.call_deferred()


func _rows() -> void:
	_t.eq("the Dam replaces a burrower, cutter and ballast with the same three jobs",
		PackMuster.cast(["burrower", "line_cutter", "ballast_heavy"], 1, 1), ["chaser", "lobber", "plated_brute"])
	_t.eq("the Dig replaces all four Spillway jobs",
		PackMuster.cast(["chaser", "lobber", "mag_trapper", "plated_brute"], 2, 3), ["burrower", "lamp_swarm", "pit_jaw", "drill_crew"])
	_t.eq("Highdraft replaces all four Spillway jobs",
		PackMuster.cast(["chaser", "lobber", "mag_trapper", "plated_brute"], 3, 5), ["kite_drone", "line_cutter", "anchor_crew", "ballast_heavy"])
	for table in [ParkDefs, AlphaDefs]:
		var label := "park" if table == ParkDefs else "alpha"
		for row: Dictionary in table.DEFS:
			var stage := int(row.stage)
			var world := int(row.world)
			for pack: Dictionary in row.get("packs", table.packs()) + [row.get("elite", table.elite())]:
				_pack("%s stage %d %s" % [label, stage, pack.id], pack.kinds, world, stage, 3)
				_t.check("%s stage %d %s has a price" % [label, stage, pack.id], is_finite(Cards.cost(pack.kinds)), str(pack.kinds))
	for i in ParkDefs.DEFS.size():
		var row: Dictionary = ParkDefs.DEFS[i]
		var lock: Dictionary = LockRows.row(row.map).lock
		for wave in lock.waves.size():
			_pack("stage %d yard wave %d" % [i + 1, wave + 1], lock.waves[wave], int(row.world), i + 1, 3)
		for kind in [lock.get("sentry", {}).get("kind", ""), lock.overtime.elite]:
			_t.check("stage %d yard sends its own %s" % [i + 1, kind], kind == "" or PackMuster.lives(kind, int(row.world), i + 1), kind)
		for kind in Roster.THREAT_REINFORCEMENTS.get(row.ancient, []):
			_t.check("stage %d rising threat sends its own %s" % [i + 1, kind], PackMuster.lives(kind, int(row.world), i + 1), kind)
		_placed(i + 1, row)
	for map: String in MACHINES_FROM:
		var lent := ParkDefs.ALL.filter(func(row: Dictionary) -> bool: return row.map == map)
		var _found := _t.eq("%s is a park of the game" % map, lent.size(), 1)
		for row: Dictionary in lent:
			for pack: Dictionary in row.packs + [row.elite]:
				_pack("%s %s" % [map, pack.id], pack.kinds, int(row.world), int(row.stage), 3, MACHINES_FROM[map])
				var _priced := _t.check("%s %s has a price" % [map, pack.id], is_finite(Cards.cost(pack.kinds)), str(pack.kinds))
			_placed(int(row.stage), row, MACHINES_FROM[map])
	for drop: Dictionary in Dispatcher.ESCALATION:
		_t.check("the dispatcher calls its own %s" % drop.kind, PackMuster.lives(drop.kind, int(Roster.row("dispatcher").world)), drop.kind)
	for kind in Roster.ROWS:
		_t.check("%s says where it lives" % kind, not PackMuster.governs(kind) or Roster.row(kind).has("world"), "no world key")


static func _raw_spawns(dir: String) -> Dictionary:
	var out := {}
	for sub in DirAccess.get_directories_at(dir):
		out.merge(_raw_spawns(dir.path_join(sub)))
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			var text := FileAccess.get_file_as_string(dir.path_join(file))
			var calls := text.count("spawn_enemy(") - text.count("func spawn_enemy(")
			if calls > 0:
				out[dir.path_join(file)] = calls
	return out


# Every machine a park's rows put down by name, held or in a lamp's clothes.
func _placed(stage: int, row: Dictionary, worlds: Array = [int(row.world)]) -> void:
	var park: Dictionary = ParkSchema.read_file("res://src/world/park/%s.json" % row.map).data
	var held := {}
	for post: Dictionary in park.get("crew_rows", []) + park.get("hung_rows", []):
		held[post.id] = post.kind
	for post: Dictionary in park.get("rake_rows", []):
		if post.has("hangs"):
			held[post.id] = post.hangs.kind
	for post: Dictionary in park.get("pig_rows", []):
		if post.has("perch"):
			held[post.id] = post.perch.kind
	for post: Dictionary in PartGuard.rows_in(park):
		held[post.id] = post.enemy
	var camps: Array = CampActs.POSTS.get(String(row.map), []) + ([CampActs.RACES[row.map]] if CampActs.RACES.has(row.map) else [])
	for camp: Dictionary in camps:
		for i in camp.kinds.size():
			held["%s %d" % [camp.get("id", "race"), i]] = camp.kinds[i]
	if T.plant_active("--plant-stranger-held") and not held.is_empty():
		held[held.keys()[0]] = "kite_drone"
	if T.plant_active("--plant-stranger-lent") and not held.is_empty():
		held[held.keys()[0]] = "pit_jaw"
	for id: String in held:
		_t.check("%s %s holds its own %s" % ["stage %d" % stage if worlds == [int(row.world)] else row.map, id, held[id]], _lives(held[id], worlds, stage), held[id])
	for post: Dictionary in park.get("destructible_rows", []):
		var kind := String(SmashKits.KITS.get(post.get("kit", ""), {}).get("walks", ""))
		if kind != "":
			_lamps += 1
			_t.check("stage %d false lamp %s is its own %s" % [stage, post.id, kind], _lives(kind, worlds, stage), kind)


# Those of the sent that came for the ball: all but the ones somebody holds.
static func _came(sent: Array) -> Array:
	return sent.filter(func(entry: Array) -> bool: return is_instance_valid(entry[0]) and entry[0].get("hangs") != true)


static func _lives(kind: String, worlds: Array, stage: int) -> bool:
	return worlds.any(func(world: int) -> bool: return PackMuster.lives(kind, world, stage))


func _pack(label: String, kinds: Array, world: int, stage: int, least := 1, worlds: Array = [world]) -> void:
	var strangers := kinds.filter(func(kind) -> bool: return not _lives(String(kind), worlds, stage))
	var leaders := PackMuster.ranks(kinds).filter(func(rank: Dictionary) -> bool: return rank.lead)
	_t.check(label, strangers.is_empty() and kinds.size() >= least and kinds.size() <= PackMuster.MAX_PACK and leaders.size() == 1,
		"%s; strangers %s, %d leaders" % [kinds, strangers, leaders.size()])


func _run() -> void:
	seed(5)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.events.enemy_spawned.connect(func(enemy: Node3D, kind: String) -> void:
		_spawned.append([enemy, kind])
		var row := ParkDefs.of(_game.run.stage)
		if kind != "warden" and kind not in ParkMachines.kinds(row, ParkDefs):
			_unprepared["%s in park %d" % [kind, row.stage]] = true)
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(999999.0)
	for stage in range(1, 7):
		if stage > 1:
			_game.flow.enter_stage(stage, Vector3.ZERO, false)
		for i in 12:
			await physics_frame
		_game.player.set_physics_process(false)
		await _stage(stage)
		_clear()
		_game.player.set_physics_process(true)
	_t.check("the false lamps were found", _lamps > 0, "%d" % _lamps)
	_t.check("loading prepares every machine that came in the six parks", _unprepared.is_empty(), str(_unprepared.keys()))
	_t.check("the Crown's posts were staffed and counted", _posts > 0, "%d posts" % _posts)
	_game.free()
	await process_frame
	quit(_t.verdict())


func _clear() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	_spawned.clear()


func _stage(stage: int) -> void:
	var ctx = _game.ctx
	var world: int = ctx.stages.world_of(stage)
	var acts = _game.world.activities
	_game.world.set_physics_process(false)
	if _game.world.crown_works != null:
		_crown_posts(stage, world)
		_clear()
	_director(stage, world)
	await _live_director(stage, world)
	_game.run.extra["overrides"] = ["code_double_shift"]
	await _live_director(stage, world, true)
	_game.run.extra.erase("overrides")
	var site = null
	for s in acts.sites:
		if is_instance_valid(s) and s.id in ["enemy_camp", "hold_the_relay", "ambush_altar"]:
			site = s
			break
	if _t.check("stage %d has a fight site" % stage, site != null, "none"):
		var kept: Dictionary = site.rule
		var exits: Array[Vector3] = []
		for i in STRANGERS.size():
			exits.append(ctx.terrain.drop_point(site.global_position.x + i * 3.0, site.global_position.z, 1.0))
		var kept_exits: Array[Vector3] = site.crew_exits
		site.crew_exits = exits
		for door in Activities.CREW_DOORS:
			site.rule = Activities.RULES[DOOR_RULES[door]].duplicate(true)
			site.rule["pack"] = STRANGERS.duplicate()
			_path(stage, world, door, acts.call_crew.bind(door, site), false, _hauls.bind(site) if door == "hauler" else Callable())
		site.crew_exits = kept_exits
		site.brute = null
		site.started = false
		site.rule = kept
		var ward := Activities.MendWard.new()
		ctx.root.add_child(ward)
		ward.global_position = site.global_position
		_path(stage, world, "ward guard", acts.call_guard.bind(ward))
		ward.queue_free()
	for device in _game.world.interact.devices:
		if device is AmbushAltar:
			_path(stage, world, "ambush device", device.fire)
			device.running = false
	var locks = _game.world.locks
	var here: Vector3 = ctx.player.shown_position()
	for wave in locks.wave_count():
		_path(stage, world, "yard wave %d" % (wave + 1), locks.call_wave.bind(wave, here))
	_path(stage, world, "yard sentry", locks.call_sentry.bind(here), not locks.lock_row().has("sentry"))
	_path(stage, world, "overtime", locks.overtime.call_wave.bind({"waves": [STRANGERS], "elite": "deflector"}, here))
	var waking := preload("res://src/world/events/ancient.gd")
	_t.check("stage %d waking machine is mustered" % stage, waking.crew_for("deflector", world, stage).all(func(rank: Dictionary) -> bool: return PackMuster.lives(rank.kind, world, stage)), "stranger")
	var own: String = ParkSchema.WORLD_ANCIENTS[world]
	_spawned.clear()
	for rank in waking.crew_for(own, world, stage):
		PackMuster.send(ctx.spawner, rank, here)
	# An event-only remnant may wake here but is forbidden in a road pack.
	_t.check("stage %d the waking crew has its own bodies and one leader" % stage,
		_spawned.all(func(e): return e[1] == own) and _spawned.filter(func(e): return e[0].leads_pack).size() == 1)
	_t.eq("stage %d the waking machine fills one rack or stands alone" % stage, _spawned.size(), 6 if own == "swarm_remnant" else 1)
	_clear()
	_t.eq("stage %d still wakes its own machine" % stage, waking.crew_for(own, world, stage).map(func(rank: Dictionary) -> String: return rank.kind), [own])
	await physics_frame
	_game.world.set_physics_process(true)


# A second crew object over the same posts stands for a post that staffs itself again.
func _crown_posts(stage: int, world: int) -> void:
	var ctx = _game.ctx
	var homes: Array = ctx.terrain.map().park.home_rows
	var crews := [CrownCrews.new()]
	if T.plant_active("--plant-second-shift"):
		crews.append(CrownCrews.new())
	for crew in crews:
		crew.build(_game.world, false, ctx.root)
	_spawned.clear()
	var start: Vector3 = ctx.player.shown_position()
	for home: Dictionary in homes:
		_t.check("stage %d post %s sends its own %s" % [stage, home.id, home.enemy], PackMuster.lives(home.enemy, world, stage), home.enemy)
		var beside: Vector3 = ctx.terrain.drop_point(float(home.post.at[0]) + 30.0, float(home.post.at[1]), 2.0)
		ctx.player.reset_to(beside)
		for i in 3:
			for crew in crews:
				crew.step(0.1)
	ctx.player.reset_to(start)
	var hands := {}
	for entry in _spawned:
		var id: String = entry[0].get_meta("home_id", "")
		hands[id] = int(hands.get(id, 0)) + 1
	_posts += hands.size()
	_t.check("no Crown post is staffed by more than two", hands.values().all(func(n: int) -> bool: return n <= 2), str(hands))
	_t.eq("stage %d every post got its workers" % stage, hands.size(), homes.size())


func _hauls(site) -> void:
	_t.check("the hauler carries the crate", is_instance_valid(site.brute) and site.brute.is_bounty() and site.brute.has_node("BountyCrate"), "hauler %s" % site.brute)


func _path(stage: int, world: int, label: String, fire: Callable, may_be_empty := false, then := Callable()) -> void:
	_spawned.clear()
	fire.call()
	_judge("stage %d %s" % [stage, label], world, stage, _spawned.duplicate(), may_be_empty)
	if then.is_valid():
		then.call()
	for entry in _spawned:
		if is_instance_valid(entry[0]):
			entry[0].queue_free()
	_spawned.clear()


func _judge(label: String, world: int, stage: int, sent: Array, may_be_empty := false) -> void:
	var strangers := sent.filter(func(entry: Array) -> bool: return not PackMuster.lives(entry[1], world, stage)).map(func(entry: Array) -> String: return entry[1])
	var came := _came(sent)
	var leaders := came.filter(func(entry: Array) -> bool: return entry[0].get("leads_pack") == true)
	var fits := came.size() <= PackMuster.MAX_PACK and (leaders.size() == 1 or may_be_empty and came.is_empty())
	_t.check(label, strangers.is_empty() and fits, "%s; strangers %s, %d leaders, %d held" % [sent.map(func(entry: Array) -> String: return entry[1]), strangers, leaders.size(), sent.size() - came.size()])


# The park's own director, stepped a second at a time with a clear field.
func _director(stage: int, world: int) -> void:
	var live = _game.world.director
	var row: Dictionary = ParkDefs.DEFS[stage - 1]
	var tours := _tour()
	# Twice: the clock alone, whose packs are six at most, and with the hordes of the rhythm, whose groups are bigger.
	for horde: bool in [false, true]:
		var packs := {}
		var singles := []
		var most := Director.HORDE_PACK.y if horde else PackMuster.MAX_PACK
		var by := "with its hordes" if horde else "on the clock"
		for run_seed in SEEDS:
			var d := Director.new(run_seed * 7919 + stage)
			d.author(row, ParkDefs)
			d.use_row(row)
			if not horde:
				d.rhythm = null
			d.play_rect = live.play_rect
			d.terrain = _game.ctx.terrain
			d.threat = float(row.threat)
			var landing := {}
			for second in DIRECTOR_S:
				var ball: Vector2 = tours[(second / 6) % tours.size()]
				if second == 60:
					singles.append(d.request_arrivals("deflector", 9, ball, Vector2.DOWN))
				for spawn in d.advance(1.0, 0, ball, Vector2(0.0, -14.0), Vector2(0.0, -1.0)):
					var key := "%d/%d" % [run_seed, spawn.pack]
					if not packs.has(key):
						packs[key] = []
					packs[key].append(spawn)
			# A group whose last machines are still on their way at the end is not whole yet.
			for arrival in d.arrivals:
				landing["%d/%d" % [run_seed, arrival.pack]] = true
			for key: String in landing:
				var _unfinished := packs.erase(key)
		_t.check("stage %d requested reinforcements arrive within the pack limit %s" % [stage, by],
			singles.min() > 0 and singles.max() <= PackMuster.MAX_PACK, str(singles))
		var strangers := {}
		var crowds := []
		var headless := []
		for key in packs:
			var sent: Array = packs[key]
			for spawn in sent:
				var kind: String = Director.KIND_NAMES[spawn.kind]
				if not PackMuster.lives(kind, world, stage):
					strangers[kind] = int(strangers.get(kind, 0)) + 1
			if sent.size() > most:
				crowds.append(key)
			if sent.filter(func(spawn: Dictionary) -> bool: return spawn.get("rank", {}).get("lead", false)).size() != 1:
				headless.append([key, sent.map(func(spawn: Dictionary) -> String: return Director.KIND_NAMES[spawn.kind])])
		_t.check("stage %d director %s, %d seeds" % [stage, by, SEEDS], packs.size() > SEEDS * 5 and strangers.is_empty() and crowds.is_empty() and headless.is_empty(),
			"%d packs; strangers %s, over %d %s, leaderless %s" % [packs.size(), strangers, most, crowds.slice(0, 8), headless.slice(0, 4)])


func _tour() -> Array:
	var out := []
	var map = _game.ctx.terrain.map()
	for home in map.park.home_rows:
		for site in map.park.park_rows:
			if site.id == home.site:
				out.append(Vector2(float(site.at[0]) + 90.0, float(site.at[1])))
				out.append(Vector2(float(site.at[0]), float(site.at[1]) + 90.0))
	return out


# Rank and kind must survive the trip from the director's arrival to the body.
func _live_director(stage: int, world: int, doubled := false) -> void:
	var d = _game.world.director
	d.paused = true
	await _opening_over()
	_clear()
	await physics_frame
	d.arrivals.clear()
	_spawned.clear()
	var ball3: Vector3 = _game.ctx.player.shown_position()
	var ball := Vector2(ball3.x, ball3.z)
	d.request_arrivals("splitter", 4, ball, Vector2.DOWN)
	for arrival in d.arrivals:
		arrival["left"] = 0.0
	_game.world.set_physics_process(true)
	await physics_frame
	await physics_frame
	# The machines of a pack land one a step.
	var landing: Director = d
	var coming: Array = landing.arrivals
	for i in LANDING_STEPS:
		if coming.is_empty() and not landing.still_landing():
			break
		await physics_frame
	_game.world.set_physics_process(false)
	var _landed := _t.check("stage %d the whole pack has landed" % stage, coming.is_empty(), "%d on their way" % coming.size())
	d.paused = false
	if T.plant_active("--plant-let-go"):
		for entry in _spawned:
			entry[0].unhang(Vector3.ZERO)
	if doubled:
		_t.eq("stage %d Double Shift fills a pack without doubling its leader" % stage, _came(_spawned).size(), 6)
	_judge("stage %d arrivals on the ground" % stage, world, stage, _spawned.duplicate())
	_t.check("stage %d leader stands bigger than its crew" % stage, _came(_spawned).is_empty() or _bigger(_came(_spawned)), str(_spawned.map(func(entry: Array) -> float: return entry[0].body_size)))
	_clear()
	await physics_frame


# A park may hold its director back while it opens (the Crown for ten seconds).
func _opening_over() -> void:
	if T.plant_active("--plant-no-opening"):
		return
	_game.world.set_physics_process(true)
	for i in 15 * Engine.physics_ticks_per_second:
		var works = _game.world.crown_works
		if works == null or not works.quiet():
			break
		await physics_frame
	_game.world.set_physics_process(false)


static func _bigger(sent: Array) -> bool:
	var lead := 0.0
	var crew := 0.0
	for entry in sent:
		if entry[0].leads_pack:
			lead = entry[0].radius
		else:
			crew = maxf(crew, entry[0].radius)
	return sent.size() == 1 or lead > crew
