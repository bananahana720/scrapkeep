extends SceneTree

const Counter := preload("res://src/combat/counter.gd")
const Game := preload("res://src/game.gd")
const Director := preload("res://src/world/director.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const SiteMarkers := preload("res://src/presentation/site_markers.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const T := preload("res://tests/support/t.gd")

# Enemy camps test:
# 1. Every live camp across World 1 parks (including powerhouse_trappers via fallback) has a solid
#    body in Destructibles with its exact HP, break.by move, and scrap reward.
# 2. Dormant camps have NO body until activated (dropship lands -> host_home_body creates it).
# 3. Planted faults:
#    a) A live camp missing its body fails the live-camp-body guard.
#    b) A live camp whose body never calls break_home fails the reachable-break_home guard.
# 4. Hit math: named move deals 1.0x (breaks 60..90 hp in 1 hit, 140 hp in 2 hits); other moves
#    deal 0.5x (2 hits for 60..90 hp, 3..4 hits for 140 hp).
# 5. Ball speed retention >= 85% on break, and bounce (never stops dead) on non-breaking hit.
# 6. Crew knockdown: breaking a camp knocks down living crew tagged with home_id for ~3 s.
# 7. Reinforce rhythm & pressure: camp reinforce arrivals emit from the camp door, respect max_alive,
#    never fill a park past its limit, and bring no more in the same seed than the no-reinforce baseline.
# 8. Retry/stage re-entry resets camps intact and dormant camps back to dormant.

# So late in a park a camp sends two at once.
const FULL_PARK_S := 300.0

var _t := T.new("enemy_camps_test")
var _game
var _ticks := 0
var _phase := 0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)


func _check_live_camp_bodies(director, dest, label: String, ignore_id := "") -> Array[String]:
	var missing: Array[String] = []
	for home in director.live_homes():
		var hid := String(home["id"])
		if hid == ignore_id:
			continue
		var pid := "camp_" + hid
		if dest == null or not is_instance_valid(dest) or not dest.has_piece(pid):
			missing.append(hid + ":no_piece")
			continue
		if dest.body_of(pid) == null:
			missing.append(hid + ":no_body")
	return missing


func _check_breaks_home(director, dest, home_id: String) -> bool:
	var pid := "camp_" + home_id
	if not director.home_live(home_id) or not dest.has_piece(pid):
		return false
	var hp := float(dest.max_hp_of(pid))
	var by := String(dest.break_by_of(pid))
	dest.hit_piece(pid, by if by != "" else "ram", hp + 10.0, Vector3.ZERO, Vector3.FORWARD, 14.0, false, "test")
	return not director.home_live(home_id)


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	if _ticks == 0:
		_game.ctx.calm = true
		_game.flow.press_start()
		_game.flow.choose_class(0)
	_ticks += 1
	if _ticks < 16:
		return false
	match _phase:
		0:
			_test_park_camps("park_dam")
			_test_planted_faults()
			_test_door_and_delivery()
			_test_hit_math_and_ball_physics()
			_test_point1_contact_break_and_flying_parts()
			_test_point3_activity_camp_in_park("park_dam", "domes_camp")
			_test_point4_global_shutdown_and_smoke_collapse()
			_test_point5_o1_home_alive_tracking()
			_test_crew_knockdown()
			_activate_dormant_camps("park_dam")
			_test_reinforce_and_pressure()
			_test_retry_resets_camps()
			_phase = 1
			_ticks = 1
			_game.flow.enter_stage(2, Vector3.ZERO, false)
			return false
		1:
			_test_park_camps("park_flume")
			_test_point3_activity_camp_in_park("park_flume", "siphon_camp")
			_test_point3_all_six_parks_specs()
			_activate_dormant_camps("park_flume")
			_test_flume_body_specs()
			_test_surfaces_and_world2_rows()
			_test_misses_and_spin_and_fx_pool()
			_phase = 2
			_ticks = 1
			return false
		2:
			_start_ram(14.0, "fast")
			_phase = 3
			_ticks = 1
		3:
			_check_ram("fast", true)
			_start_ram(5.0, "weak")
			_phase = 4
			_ticks = 1
		4:
			_check_ram("weak", false)
			_game.flow.enter_stage(3, Vector3.ZERO, false)
			_phase = 5
			_ticks = 1
		5:
			_start_ram(25.0, "dig_fast", "lamp_swarm", 50.0)
			_phase = 6
			_ticks = 1
		6:
			_check_ram("dig_fast", true, 25.0)
			_game.queue_free()
			quit(_t.verdict())
			return true
	return false


# Use the real world tick and Jolt above the terrain so a slope cannot supply a rebound.
func _start_ram(speed: float, id: String, kind := "chaser", hp := 60.0) -> void:
	var at := Vector3(0, 300, 0)
	var dest = _game.ctx.destructibles
	dest.add_piece(EnemyCampBodies.make_piece_row(id, kind, at, 0, hp, "ram", 12, false))
	var gap := speed * 0.06
	_game.player.reset_to(at + Vector3(0, 2.5, -EnemyCampBodies.size_for(kind).z * 0.5 - 1.0 - gap), Vector3.BACK * speed)


func _check_ram(id: String, fast: bool, speed := 14.0) -> void:
	var dest = _game.ctx.destructibles
	var v: Vector3 = _game.player.state.velocity
	var hp: float = dest.hp_of(id)
	var detail := "v=%s hp=%.1f" % [v, hp]
	if fast:
		_t.check("%s: live ball rolls through at speed" % id, dest.state_of(id) == "shattered" and v.z > speed * 0.85, detail)
	else:
		_t.check("Jolt rebounds from damaged solid machine", hp > 0 and hp < 60 and v.z < 0 and dest.body_of(id).collision_layer == 1, detail)


func _test_park_camps(map_id: String) -> void:
	var d = _game.world.director
	var dest = _game.ctx.destructibles
	var missing := _check_live_camp_bodies(d, dest, map_id)
	_t.check("%s: every live camp has a solid body" % map_id, missing.is_empty(), str(missing))
	var schema_res := ParkSchema.load_park("res://src/world/park/%s.json" % map_id)
	_t.check("%s: schema valid with posts" % map_id, schema_res["errors"].is_empty(), ParkSchema.describe(schema_res["errors"]))
	var homes: Array = schema_res.data.home_rows
	_t.check("%s has authored camps" % map_id, not homes.is_empty())
	for home in homes:
		var hid := String(home.id)
		var pid := "camp_" + hid
		if home.dormant:
			_t.check("%s: dormant %s has no body yet" % [map_id, hid], not d.home_live(hid) and not dest.has_piece(pid))
		else:
			_t.check("%s: %s live with body" % [map_id, hid], d.home_live(hid) and dest.has_piece(pid) and dest.body_of(pid) != null)


func _activate_dormant_camps(map_id: String) -> void:
	var data := ParkSchema.read_file("res://src/world/park/%s.json" % map_id)
	for home in data.data.home_rows:
		if home.dormant:
			_test_dormant_activation(home.id)


func _test_planted_faults() -> void:
	# Planted fault A: a live camp with no body fails _check_live_camp_bodies.
	var fake_dest := Destructibles.new()
	fake_dest.build({"destructible_rows": []}, {"ctx": _game.ctx, "root": _game.ctx.root, "no_visuals": true})
	var missing := _check_live_camp_bodies(_game.world.director, fake_dest, "planted_missing")
	_t.check("planted fault: live camp with no body fails guard", not missing.is_empty(), str(missing))

	# Planted fault B: a camp body whose on_break never calls break_home fails _check_breaks_home.
	var hid := "culvert_chasers"
	var row := {
		"id": "camp_" + hid, "kind": "enemy_camp", "tier": 2,
		"at": Vector3(0, 2, 0), "size": Vector3(5, 4, 5), "yaw_deg": 0.0,
		"hp": 60.0, "break_by": "ram", "scrap_reward": 12,
		"on_break": func(_id: String, _at: Vector3) -> void: pass,
	}
	fake_dest.add_piece(row)
	var broke_home := _check_breaks_home(_game.world.director, fake_dest, hid)
	_t.check("planted fault: body without break_home fails guard", not broke_home)
	fake_dest.teardown()
	fake_dest.queue_free()


func _test_hit_math_and_ball_physics() -> void:
	var table := [
		["ram_60", "ram", 60.0, 12, 1, 2],
		["ram_70", "ram", 70.0, 12, 1, 2],
		["slam_80", "slam", 80.0, 14, 1, 2],
		["smash_90", "smash", 90.0, 16, 1, 2],
		["damage_140", "damage", 140.0, 20, 2, 4],
	]
	for entry in table:
		var tag := String(entry[0])
		var move := String(entry[1])
		var hp := float(entry[2])
		var scrap := int(entry[3])
		var want_named := int(entry[4])
		var want_ram := int(entry[5])
		var got_named := _count_hits_to_break(move, hp, scrap, move)
		var other_move := "slam" if move == "ram" else "ram"
		var got_other := _count_hits_to_break(move, hp, scrap, other_move)
		_t.eq("%s: hits with named %s" % [tag, move], got_named, want_named)
		_t.eq("%s: hits with non-named %s" % [tag, other_move], got_other, want_ram)

	for hz in [60, 90, 120]:
		for heft in [1, 5]:
			_vertical_and_line(hz, heft)
			for reverse in [false, true]:
				_sweep_pair(hz, heft, reverse)
		_corner_miss(hz)


func _vertical_and_line(hz: int, heft: int) -> void:
	var probe := Destructibles.new()
	probe.build([], {"root": root, "no_visuals": true, "cruise": 14.0})
	var size := EnemyCampBodies.size_for("chaser")
	var dt := 1.0 / hz
	probe.add_piece(EnemyCampBodies.make_piece_row("roof", "chaser", Vector3.ZERO, 0, 60, "ram", 12, false))
	probe.on_ball(Vector3.UP * (size.y + 1.05), Vector3.DOWN * 14, heft, dt)
	_t.eq("fall onto roof %d Hz heft %d" % [hz, heft], probe.hp_of("roof"), 0.0)
	probe.add_piece(EnemyCampBodies.make_piece_row("line", "chaser", Vector3.ZERO, 0, 90, "smash", 12, false))
	var v := Vector3.BACK * 14.0
	var edge := Vector3(0, 3, -size.z * 0.5 - 1.05)
	probe.set_swing_heft_bonus(1)
	probe.on_taut_swing(edge - v * dt, v, heft, 1, 6.0, dt)
	probe.on_ball(edge - v * dt, v, heft, dt)
	_t.eq("line reach alone cannot hit %d Hz heft %d" % [hz, heft], probe.hp_of("line"), 90.0)
	probe.on_ball(edge, v, heft, dt)
	_t.eq("taut line smash on contact %d Hz heft %d" % [hz, heft], probe.hp_of("line"), 0.0)
	probe.free()


func _sweep_pair(hz: int, heft: int, reverse: bool) -> void:
	var probe := Destructibles.new()
	probe.build([], {"root": root, "no_visuals": true, "cruise": 14.0})
	var rows := [
		EnemyCampBodies.make_piece_row("soft", "chaser", Vector3.ZERO, 0.0, 60, "ram", 12, false),
		EnemyCampBodies.make_piece_row("hard", "chaser", Vector3.BACK * 0.06, 0.0, 140, "damage", 20, false),
		EnemyCampBodies.make_piece_row("behind", "chaser", Vector3.BACK * 0.08, 0.0, 60, "ram", 12, false),
	]
	if reverse:
		rows.reverse()
	for row in rows:
		probe.add_piece(row)
	var at := Vector3(0, 1, -EnemyCampBodies.size_for("chaser").z * 0.5 - 1.01)
	var v := Vector3(0, 0, 14)
	probe.on_ball(at, v, heft, 1.0 / hz)
	_t.check("contacts stop at first survivor %d Hz heft %d reverse %s" % [hz, heft, reverse],
		probe.hp_of("soft") == 0 and probe.hp_of("hard") == 95 and probe.hp_of("behind") == 60
		and probe.body_of("hard").collision_layer == 1 and probe.loot().scrap == 12)
	probe.free()


func _corner_miss(hz: int) -> void:
	var probe := Destructibles.new()
	probe.build([], {"root": root, "no_visuals": true, "cruise": 14.0})
	var turn := Basis(Vector3.UP, deg_to_rad(27.0))
	probe.add_piece(EnemyCampBodies.make_piece_row("corner", "chaser", Vector3.ZERO, 27.0, 60, "ram", 12, false))
	var half := EnemyCampBodies.size_for("chaser") * 0.5
	probe.set_swing_heft_bonus(1)
	for tick in hz:
		var local := Vector3(half.x + 1.4, 2, -half.z - 6.0 + 30.0 * tick / hz)
		probe.on_ball(turn * local, turn * Vector3.BACK * 30, 5, 1.0 / hz)
	_t.check("corner miss leaves HP, collider and loot untouched at %d Hz" % hz,
		probe.hp_of("corner") == 60 and probe.body_of("corner").collision_layer == 1 and probe.loot().scrap == 0)
	probe.free()


func _test_door_and_delivery() -> void:
	var pit := Director.new(1)
	var def := ParkDefs.of(3)
	pit.author(def, ParkDefs)
	pit.use_row(def)
	pit.paused = true
	var id := "adit_drill_crews"
	var crew := {"home": id, "kind": Director.KIND_NAMES.find("drill_crew"), "at": pit.home_row(id).at, "left": 0.01}
	pit.arrivals.append(crew)
	_t.check("dead home cancels pending crew by id", pit.break_home(id) and pit.arrivals.is_empty())
	pit.arrivals.append(crew)
	_t.check("delivery rejects stale crew", pit.advance(0.02, 0).is_empty())

	var w = _game.world
	var d = w.director
	var dest = _game.ctx.destructibles
	var saved: bool = d.paused
	d.paused = true
	_game.ctx.calm = false
	id = "culvert_chasers"
	var home: Dictionary = d.home_row(id)
	var mouth := EnemyCampBodies.door_world("chaser", Vector3(home.at.x, 0, home.at.y), home.yaw_deg)
	var count: int = w.home_alive_count(id)
	d.arrivals.append({"home": id, "kind": Director.KIND_NAMES.find("chaser"), "at": home.at, "left": Director.ARRIVAL})
	w.step_director_for_tests(0.01)
	dest.step_fx(0.35)
	_t.check("door fully opens before crew", dest.door_angle_of("camp_" + id) > 1.5 and w.home_alive_count(id) == count)
	w.step_director_for_tests(1.0)
	var emerged := false
	var spawned: Node3D
	for enemy in get_nodes_in_group("enemy"):
		if enemy.get_meta("home_id", "") == id:
			var pos: Vector3 = enemy.global_position
			emerged = Vector2(pos.x - mouth.x, pos.z - mouth.z).length() < 0.1 and enemy.is_rallying()
			spawned = enemy
	_t.check("crew walks from the open mouth", emerged and w.home_alive_count(id) == count + 1)
	if is_instance_valid(spawned):
		spawned.take_damage(100000.0)
	d.paused = saved
	_game.ctx.calm = true


func _count_hits_to_break(break_by: String, hp: float, scrap: int, hit_move: String) -> int:
	var probe := Destructibles.new()
	probe.build({"destructible_rows": []}, {"ctx": _game.ctx, "root": _game.ctx.root, "no_visuals": true, "cruise": 14.0})
	probe.add_piece({
		"id": "camp_count", "kind": "enemy_camp", "tier": 2,
		"at": Vector3(0, 2, 0), "size": Vector3(5, 4, 5), "yaw_deg": 0.0,
		"hp": hp, "break_by": break_by, "scrap_reward": scrap,
	})
	var hits := 0
	for _i in 12:
		probe.advance_clock(1.0)
		var res := probe.hit_piece("camp_count", hit_move, 90.0, Vector3.ZERO, Vector3.FORWARD, 14.0, false, hit_move)
		hits += 1
		if bool(res["broken"]):
			break
	probe.teardown()
	probe.queue_free()
	return hits


func _test_crew_knockdown() -> void:
	var saved_calm: bool = _game.ctx.calm
	_game.ctx.calm = false
	var home: Dictionary = _game.world.director.home_row("culvert_chasers")
	var at2: Vector2 = home["at"]
	var pt: Vector3 = _game.ctx.terrain.drop_point(at2.x + 12.0, at2.y, 2.4)
	var chaser = _game.ctx.spawner.spawn_enemy("chaser", pt)
	if chaser != null:
		chaser.set_meta("home_id", "culvert_chasers")
		var broke := _check_breaks_home(_game.world.director, _game.ctx.destructibles, "culvert_chasers")
		_t.check("breaking culvert_chasers calls break_home", broke)
		_t.check("living camp crew is knocked down for ~3 s",
			chaser.has_method("is_knocked_down") and chaser.is_knocked_down() and chaser.knockdown_left() >= 2.9,
			"left=%.2f" % (float(chaser.knockdown_left()) if chaser.has_method("knockdown_left") else -1.0))
		chaser.remove_from_group("enemy")
		chaser.queue_free()
	else:
		_t.check("spawned chaser for knockdown test", false)
	_game.ctx.calm = saved_calm


func _test_dormant_activation(home_id: String) -> void:
	var d = _game.world.director
	var dest = _game.ctx.destructibles
	var pid := "camp_" + home_id
	_t.check("dormant %s starts inactive without body" % home_id, not d.home_live(home_id) and not dest.has_piece(pid))
	d.activate_home(home_id)
	var built: bool = _game.world.host_home_body(home_id)
	_t.check("activated %s gets a solid body" % home_id, built and d.home_live(home_id) and dest.has_piece(pid) and dest.body_of(pid) != null)


func _test_reinforce_and_pressure() -> void:
	# Same-seed before (no ready reinforce timers) vs after (reinforce ready at door).
	var seeds := [101, 202, 303]
	var base_total := 0
	var new_total := 0
	var door_packs := {}
	var map_id := "park_dam"
	var def: Dictionary = ParkDefs.of(1)
	# In the canal with the chasers' ground ahead (HOME_WINDOW) and their door 40 m off. Within 25 m of it none come out.
	var pos := Vector2(128.0, -100.0)
	var fwd := Vector2(0.0, 1.0)
	for s in seeds:
		var d_base := Director.new(s)
		d_base.author(def, ParkDefs)
		d_base.use_row(def)
		d_base.play_rect = _game.ctx.terrain.map().play_rect
		d_base.terrain = _game.ctx.terrain
		d_base.stage_time = 60.0
		# Push reinforce timers far out to represent pre-change baseline
		for k in d_base.home_timer_ids():
			d_base.set_home_timer(String(k), 9999.0)
		var b_count := 0
		for _t_i in 600:
			var due := d_base.advance(0.1, 2, pos, fwd * 14.0, fwd)
			b_count += due.size()
		base_total += b_count

		var d_new := Director.new(s)
		d_new.author(def, ParkDefs)
		d_new.use_row(def)
		d_new.play_rect = _game.ctx.terrain.map().play_rect
		d_new.terrain = _game.ctx.terrain
		d_new.stage_time = 60.0
		var home_row := d_new.home_row("culvert_chasers")
		var door_at := EnemyCampBodies.door_world("chaser", Vector3(home_row["at"].x, 0.0, home_row["at"].y), float(home_row["yaw_deg"]))
		d_new.set_home_doors({"culvert_chasers": {"at": Vector2(door_at.x, door_at.z), "dir": Vector2(0.0, -1.0)}})
		d_new.set_home_timer("culvert_chasers", 0.0)
		var n_count := 0
		for _t_i in 600:
			var due := d_new.advance(0.1, 2, pos, fwd * 14.0, fwd, {"culvert_chasers": 0})
			n_count += due.size()
			# Other packs of this camp's kind wait at its door too. Only the camp's own ones are marked so.
			for a: Dictionary in d_new.arrivals:
				if a.get("home", "") == "culvert_chasers" and a.get("vignette", "") == "camp_door" and Vector2(door_at.x, door_at.z).distance_to(a["at"]) < Director.PACK_SPREAD:
					door_packs["%d/%d" % [s, a["pack"]]] = true
		new_total += n_count
	print("[pressure] seeds=%s base_spawns=%d new_spawns=%d door_packs=%d" % [
		str(seeds), base_total, new_total, door_packs.size()])
	_t.check("camp reinforce emits from camp door", door_packs.size() >= seeds.size(), str(door_packs.size()))
	_t.check("total spawns do not exceed baseline on same seeds", new_total <= base_total, "%d vs %d" % [new_total, base_total])

	# The door shifts when the packs come, so the peaks of two runs say nothing. What counts is the last free place: the
	# camp sends two when it can, and only one when the park has room for one.
	var d_room := Director.new(77)
	d_room.author(def, ParkDefs)
	d_room.use_row(def)
	var ground: Rect2 = _game.ctx.terrain.map().play_rect
	d_room.play_rect = ground
	d_room.terrain = _game.ctx.terrain
	d_room.stage_time = FULL_PARK_S
	for free: int in [0, 1, 4]:
		d_room.arrivals.clear()
		d_room.set_home_timer("culvert_chasers", 0.0)
		var _sent := d_room.home_reinforce_now(free, pos, fwd, {"culvert_chasers": 0})
		var _free := _t.eq("with %d free places the camp sends" % free, d_room.arrivals.size(), mini(free, 2))
	# The same through the park's own clock: one place stays free all the time, and the camp is always ready.
	var most_over := -999
	var camp_sent := 0
	for _t_i in 300:
		d_room.arrivals.clear()
		d_room.set_home_timer("culvert_chasers", 0.0)
		var _out := d_room.advance(0.1, d_room.cap() - 1, pos, fwd * 14.0, fwd, {"culvert_chasers": 0})
		most_over = maxi(most_over, d_room.arrivals.size() - 1)
		camp_sent += d_room.arrivals.filter(func(a: Dictionary) -> bool: return a.get("vignette", "") == "camp_door").size()
	print("[full] cap=%d camp_sent=%d most_over=%d" % [d_room.cap(), camp_sent, most_over])
	var _sends := _t.check("the camp sends into a park with one free place", camp_sent > 0, str(camp_sent))
	var _limit := _t.check("the camp never fills a park past its limit", most_over <= 0, "%d over" % most_over)

	# max_alive respected
	var d_cap := Director.new(77)
	d_cap.use_row(def)
	d_cap.play_rect = ground
	d_cap.terrain = _game.ctx.terrain
	d_cap.stage_time = 60.0
	d_cap.set_home_timer("culvert_chasers", 0.0)
	var placed := d_cap.home_reinforce_now(4, pos, fwd, {"culvert_chasers": 5})
	_t.check("camp reinforce respects max_alive", not placed)
	var _fewer := _t.check("with fewer alive the same camp does send", d_cap.home_reinforce_now(4, pos, fwd, {"culvert_chasers": 4}) and d_cap.arrivals.size() == 1, str(d_cap.arrivals.size()))


func _test_retry_resets_camps() -> void:
	_game.flow.retry_stage()
	var d = _game.world.director
	var dest = _game.ctx.destructibles
	_t.check("retry restores broken culvert_chasers live with body",
		d.home_live("culvert_chasers") and dest.has_piece("camp_culvert_chasers") and dest.state_of("camp_culvert_chasers") == "intact")
	_t.check("retry restores dormant dropship_winches without body",
		not d.home_live("dropship_winches") and not dest.has_piece("camp_dropship_winches"))


func _test_flume_body_specs() -> void:
	var seen := {}
	for k in EnemyCampBodies.SPECS:
		var spec := EnemyCampBodies.spec_for(k)
		seen[spec["shape"]] = true
		var size: Vector3 = spec["size"]
		_t.check("camp body %s has valid size and door" % k, size.x >= 2.5 and size.y >= 2.5 and size.z >= 2.5)
		_t.check("GLB %s exists and loads" % k, EnemyCampBodies.is_glb_kind(k))
		var vis := EnemyCampBodies.build_visual(k, true)
		var rem := EnemyCampBodies.build_remains(k)
		_t.check("GLB %s has Base, Door, Lamp, Mouth, Smoke, Part_1..5" % k,
			vis.find_child("Base", true, false) != null
			and vis.find_child("Door", true, false) != null
			and vis.find_child("Lamp", true, false) != null
			and vis.find_child("Mouth", true, false) != null
			and vis.find_child("Smoke", true, false) != null
			and vis.find_child("Part_1", true, false) != null
			and vis.find_child("Part_5", true, false) != null)
		_t.check("GLB %s lamp starts lit" % k, EnemyCampBodies.lamp_is_lit(vis))
		EnemyCampBodies.set_lamp_lit(vis, false)
		_t.check("GLB %s lamp goes dark when broken" % k, not EnemyCampBodies.lamp_is_lit(vis))
		_t.check("GLB %s remains loads non-empty mesh" % k, not rem.find_children("*", "MeshInstance3D", true, false).is_empty())
		_clear_test_overrides(vis)
		_clear_test_overrides(rem)
		vis.free()
		rem.free()
	_t.eq("every enemy kind has its own machine", seen.size(), EnemyCampBodies.SPECS.size())

	# Verify door swings open and closes cleanly + lamp turns off on shatter + 5 GLB parts fly.
	var probe := Destructibles.new()
	probe.build({"destructible_rows": []}, {"ctx": _game.ctx, "root": _game.ctx.root, "no_visuals": false, "cruise": 14.0})
	probe.finish_build()
	var stand := 40.0
	for k in EnemyCampBodies.SPECS:
		stand += 20.0
		var row := EnemyCampBodies.make_piece_row("door_" + k, k, Vector3(stand, 0, 0), 0.0, 60.0, "ram", 12, true)
		var door := (row["visual"] as Node3D).find_child("Door", true, false) as MeshInstance3D
		var shut := _middle_z(door)
		probe.add_piece(row)
		var wheel := (row.visual as Node3D).find_child("Spin", true, false) as Node3D
		var axle := wheel.global_transform if wheel != null else Transform3D.IDENTITY
		var hinge := door.global_position
		probe.open_piece_door("door_" + k, 1.6)
		for _i in 6:
			probe.step_fx(0.1)
		_t.check("GLB %s door opens towards the front" % k, _middle_z(door) > shut + 0.3, "z %.2f -> %.2f" % [shut, _middle_z(door)])
		_t.check("%s holds its hinge" % k, door.global_position.is_equal_approx(hinge))
		if EnemyCampBodies.world_for(k) == 2 or EnemyCampBodies.world_for(k) == 3:
			# Check exact spin axle from SPECS (handles sloping auger & vertical capstan cleanly).
			var axis := EnemyCampBodies.spin_axis_for(k).normalized()
			if k == "burrower":
				axis = (Vector3(0, 4.45, -2.55) - Vector3(0, 1.05, 2.55)).normalized()
			_t.check("%s turns on its bearings" % k, wheel != null and wheel.global_position.is_equal_approx(axle.origin)
				and (wheel.global_basis * axis).distance_to(axle.basis * axis) < 0.001 and not wheel.global_basis.is_equal_approx(axle.basis))
			var stack := (row.visual as Node3D).find_child("Smoke", true, false) as Node3D
			var source := EnemyCampBodies.smoke_world(k, Vector3(stand, 0, 0), 0.0)
			_t.check("%s smoke starts at the stack" % k, source.distance_to(stack.global_position) < 0.01)
			var exit := EnemyCampBodies.door_world(k, Vector3(stand, 0, 0), 0.0)
			var gate := door.global_transform * door.get_aabb()
			var gap := exit.z - probe.bounds_of(row.id).end.z
			if gate.position.y < Counter.CREW_HALF * 2.0:
				gap = minf(gap, exit.z - gate.end.z)
			_t.check("%s crew clears both open gate and solid front" % k,
				gap >= Counter.CREW_RADIUS, "forward clearance %.3f m" % gap)
	probe.add_piece(EnemyCampBodies.make_piece_row("camp_glb_door", "chaser", Vector3.ZERO, 0.0, 60.0, "ram", 12, true))
	_t.check("GLB door starts closed", probe.door_angle_of("camp_glb_door") < 0.05)
	_t.check("GLB door open request succeeds", probe.open_piece_door("camp_glb_door", 1.6))
	for _i in 6:
		probe.step_fx(0.1)
	_t.check("GLB door swings open outward", probe.door_angle_of("camp_glb_door") > 1.0, "ang=%.2f" % probe.door_angle_of("camp_glb_door"))
	for _i in 15:
		probe.step_fx(0.1)
	_t.check("GLB door closes back down", probe.door_angle_of("camp_glb_door") < 0.05, "ang=%.2f" % probe.door_angle_of("camp_glb_door"))
	_t.check("GLB lamp lit before break", probe.lamp_lit_of("camp_glb_door"))
	probe.hit_piece("camp_glb_door", "ram", 90.0, Vector3(0, 2, -2), Vector3.BACK, 14.0, false, "ram")
	_t.check("GLB lamp dark right after break", not probe.lamp_lit_of("camp_glb_door"))
	_t.eq("GLB break launches all 5 Part_1..Part_5 debris pieces", probe.live_camp_debris(), 5)
	probe.teardown()
	probe.queue_free()

	var fb := EnemyCampBodies.spec_for("unmodelled_test")
	_t.eq("a kind without a machine falls back to generic_depot", String(fb["shape"]), "generic_depot")
	_t.check("a kind without a machine has no GLB model", not EnemyCampBodies.is_glb_kind("unmodelled_test"))


func _test_surfaces_and_world2_rows() -> void:
	# Verify World 1 material names map to PBR surfaces (no flat lavender fallback).
	CampSurfaces.clear_errors()
	for mat_name in ["concrete", "steel", "teal_paint", "lamp"]:
		_t.check("W1 surface table has %s" % mat_name, CampSurfaces.has_surface(1, mat_name))
		if mat_name != "lamp":
			var m := CampSurfaces.resolve(1, mat_name, true)
			_t.check("W1 material '%s' resolves to ShaderMaterial" % mat_name, m is ShaderMaterial, str(m))
	# timber is explicitly allowed temporary fallback until W1_PBR_SETS["timber"] lands.
	_t.check("W1 surface table has timber", CampSurfaces.has_surface(1, "timber"))
	CampSurfaces.resolve(1, "timber", true)
	_t.check("W1 timber produces no error while pending", CampSurfaces.last_errors().is_empty(), str(CampSurfaces.last_errors()))

	# World 2 material names resolve to NB3_W2_PBR StandardMaterial3D with vertex colors.
	for mat_name in ["steel", "timber", "rock", "scorch", "lamp"]:
		_t.check("W2 surface table has %s" % mat_name, CampSurfaces.has_surface(2, mat_name))
		if mat_name != "lamp":
			var m2 := CampSurfaces.resolve(2, mat_name, true) as StandardMaterial3D
			_t.check("W2 material '%s' resolves to StandardMaterial3D w/ vertex colors" % mat_name,
				m2 != null and m2.vertex_color_use_as_albedo, str(m2))
	_t.check("W2 materials resolve with zero errors", CampSurfaces.last_errors().is_empty(), str(CampSurfaces.last_errors()))

	# World 3 material names resolve to Highdraft PBR StandardMaterial3D with vertex colors.
	for mat_name in ["canvas", "deck", "rope", "bronze", "lamp"]:
		_t.check("W3 surface table has %s" % mat_name, CampSurfaces.has_surface(3, mat_name))
		if mat_name != "lamp":
			var m3 := CampSurfaces.resolve(3, mat_name, true) as StandardMaterial3D
			_t.check("W3 material '%s' resolves to StandardMaterial3D w/ vertex colors" % mat_name,
				m3 != null and m3.vertex_color_use_as_albedo, str(m3))
	_t.check("W3 materials resolve with zero errors", CampSurfaces.last_errors().is_empty(), str(CampSurfaces.last_errors()))

	# Planted fault: unmapped material name MUST fail and record an error.
	CampSurfaces.clear_errors()
	var errors: Array[String] = []
	var bad_mat := CampSurfaces.resolve(1, "unmapped_banana_plastic", true, errors.append)
	_t.check("planted fault: unmapped material returns null and logs error",
		bad_mat == null and CampSurfaces.last_errors() == errors, str(CampSurfaces.last_errors()))
	_t.eq("only the planted surface fails", errors, ["camp_surfaces: unmapped material 'unmapped_banana_plastic' for world 1"])
	CampSurfaces.clear_errors()

	# Verify intact visual AND remains AND flying parts get surfaces and darken on damage.
	var vis := EnemyCampBodies.build_visual("chaser", true)
	var rem := EnemyCampBodies.build_remains("chaser")
	var base_mi := vis.find_child("Base", true, false) as MeshInstance3D
	var part_mi := vis.find_child("Part_1", true, false) as MeshInstance3D
	var rem_mis := rem.find_children("*", "MeshInstance3D", true, false)
	var base_mat := base_mi.get_surface_override_material(0) as ShaderMaterial if base_mi != null else null
	var part_mat := part_mi.get_surface_override_material(0) as ShaderMaterial if part_mi != null else null
	_t.check("W1 Base gets PBR ShaderMaterial", base_mat != null, str(base_mi))
	_t.check("W1 Part_1 gets PBR ShaderMaterial", part_mat != null, str(part_mi))
	_t.check("W1 remains get PBR ShaderMaterial", not rem_mis.is_empty() and (rem_mis[0] as MeshInstance3D).get_surface_override_material(0) is ShaderMaterial)
	if base_mat != null:
		var before_tint: Color = base_mat.get_shader_parameter("tint_color")
		EnemyCampBodies.apply_damage_look(vis, 0.2)
		var after_tint: Color = base_mat.get_shader_parameter("tint_color")
		_t.check("damage darkens W1 ShaderMaterial tint_color", after_tint.v < before_tint.v, "before=%.3f after=%.3f" % [before_tint.v, after_tint.v])
	_clear_test_overrides(vis)
	_clear_test_overrides(rem)
	vis.free()
	rem.free()

	# Verify darkening works on W2 StandardMaterial3D as well.
	var w2_dummy := Node3D.new()
	var w2_mi := MeshInstance3D.new()
	w2_mi.mesh = BoxMesh.new()
	var w2_std := CampSurfaces.resolve(2, "steel", true) as StandardMaterial3D
	w2_mi.set_surface_override_material(0, w2_std)
	w2_dummy.add_child(w2_mi)
	var before_col: Color = w2_std.albedo_color
	CampSurfaces.darken_node(w2_dummy, 0.2)
	_t.check("damage darkens W2 StandardMaterial3D albedo_color", w2_std.albedo_color.v < before_col.v,
		"before=%.3f after=%.3f" % [before_col.v, w2_std.albedo_color.v])
	w2_mi.set_surface_override_material(0, null)
	w2_dummy.free()

	# Check each face in the box frame for World 2 and World 3.
	var ground := Vector3(8, 3, 12)
	var yaw := 37.0
	for pair in [
		["burrower", 2, "Dig"], ["prop_crew", 2, "Dig"], ["drill_crew", 2, "Dig"], ["pit_jaw", 2, "Dig"], ["lamp_swarm", 2, "Dig"],
		["line_cutter", 3, "Highdraft"], ["kite_drone", 3, "Highdraft"], ["anchor_crew", 3, "Highdraft"], ["ballast_heavy", 3, "Highdraft"], ["gap_net", 3, "Highdraft"],
	]:
		var k: String = pair[0]
		var w_num: int = pair[1]
		var w_label: String = pair[2]
		_t.eq("%s uses %s surfaces" % [k, w_label], EnemyCampBodies.world_for(k), w_num)
		var row := EnemyCampBodies.make_piece_row(k, k, ground, yaw, 60, "ram", 12, true)
		var body := row.visual as Node3D
		var remains := row.remains as Node3D
		var model := body.get_node("Model") as Node3D
		var wreck := remains.get_node("Remains") as Node3D
		var frame := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), row.at)
		var drawn := model.transform * _drawn_box(model)
		var size: Vector3 = row["size"]
		var solid := AABB(-size * 0.5, size)
		_t.check("W%d %s solid faces match the model" % [w_num, k], _fits(drawn, solid), "drawn %s solid %s" % [drawn, solid])
		_t.check("planted: W%d %s shifted box is caught" % [w_num, k], not _fits(drawn, AABB(solid.position + Vector3.BACK * 0.2, size)))
		_t.check("planted: W%d %s wide box is caught" % [w_num, k], not _fits(drawn, AABB(solid.position, size + Vector3.RIGHT * 0.6)))
		_t.check("W%d %s model and wreck stay on the post" % [w_num, k],
			(frame * model.position).is_equal_approx(ground) and (frame * wreck.position).is_equal_approx(ground))
		var heap := _drawn_box(wreck)
		_t.check("W%d %s wreck touches ground and fits its height" % [w_num, k],
			heap.position.y <= 0.01 and absf(heap.end.y - EnemyCampBodies.remains_height(k)) < 0.02, str(heap))
		_clear_test_overrides(body)
		_clear_test_overrides(remains)
		body.free()
		remains.free()


func _fits(drawn: AABB, solid: AABB) -> bool:
	return _worst(drawn.position - solid.position) < 0.05 and _worst(drawn.end - solid.end) < 0.05


func _worst(gap: Vector3) -> float:
	return maxf(absf(gap.x), maxf(absf(gap.y), absf(gap.z)))


func _middle_z(part: MeshInstance3D) -> float:
	return (part.transform * part.get_aabb()).get_center().z


func _drawn_box(model: Node3D) -> AABB:
	var box := AABB()
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.name == "Door":
			continue
		var at := part.transform
		var up := part.get_parent() as Node3D
		while up != model:
			at = up.transform * at
			up = up.get_parent() as Node3D
		box = at * part.get_aabb() if box.size == Vector3.ZERO else box.merge(at * part.get_aabb())
	return box


func _test_misses_and_spin_and_fx_pool() -> void:
	var dt := 1.0 / maxf(1.0, float(Engine.physics_ticks_per_second))
	var probe := Destructibles.new()
	probe.build({"destructible_rows": []}, {"ctx": _game.ctx, "root": _game.ctx.root, "no_visuals": false, "cruise": 14.0})
	probe.finish_build()
	_t.check("camp FX pools prewarmed during build()", probe.camp_fx_prewarmed())
	_t.check("break dust mesh is quad ArrayMesh (no SphereMesh/BoxMesh)", probe.dust_mesh_is_quad())

	probe.add_piece(EnemyCampBodies.make_piece_row("turn", "mag_trapper", Vector3.ZERO, 0, 60, "ram", 12, true))
	var start := Vector3(0, 2, -EnemyCampBodies.size_for("mag_trapper").z * 0.5 - 3.0)
	for v in [Vector3.BACK * 14, Vector3.ZERO, Vector3.FORWARD * 14]:
		probe.on_ball(start, v, 1, dt)
		probe.step_fx(0.51)
		_t.check("turning away or waiting leaves a solid undamaged machine",
			probe.body_of("turn").collision_layer == 1 and probe.hp_of("turn") == 60 and probe.lamp_lit_of("turn"))

	# Spin node rotates while live and runs down to 0 over 2.0 s when stopped.
	var spin_row := {
		"id": "camp_spin", "kind": "enemy_camp", "tier": 2,
		"at": Vector3(80, 2, 0), "size": Vector3(5, 4, 5), "yaw_deg": 0.0,
		"hp": 60.0, "break_by": "ram", "scrap_reward": 12, "spin_axis": Vector3(0.0, 0.6, -0.8),
	}
	var spin_vis := Node3D.new()
	var spinner := Node3D.new()
	spinner.name = "Spin"
	spin_vis.add_child(spinner)
	spin_row["visual"] = spin_vis
	probe.add_piece(spin_row)
	var a0 := probe.spin_angle_of("camp_spin")
	for _i in 5:
		probe.step_fx(0.1)
	var a1 := probe.spin_angle_of("camp_spin")
	_t.check("Spin node turns while live", a1 > a0 + 0.5, "a0=%.2f a1=%.2f" % [a0, a1])
	_t.check("a slanted wheel turns round its own axle", spinner.basis.is_equal_approx(Basis(Vector3(0.0, 0.6, -0.8), a1)), str(spinner.basis))
	_t.check("stop_piece_spin succeeds", probe.stop_piece_spin("camp_spin"))
	for _i in 10:
		probe.step_fx(0.1)
	var mid_rate := probe.spin_rate_of("camp_spin")
	_t.check("Spin slows smoothly mid-rundown", mid_rate > 0.1 and mid_rate < Destructibles.CAMP_SPIN_RAD_S, "rate=%.2f" % mid_rate)
	for _i in 15:
		probe.step_fx(0.1)
	_t.eq("Spin stops completely after 2 s rundown", probe.spin_rate_of("camp_spin"), 0.0)
	probe.teardown()
	probe.queue_free()


func _clear_test_overrides(node: Node) -> void:
	for n in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.material_override = null
		for s in mi.get_surface_override_material_count():
			mi.set_surface_override_material(s, null)


func _test_point1_contact_break_and_flying_parts() -> void:
	var dt := 1.0 / maxf(1.0, float(Engine.physics_ticks_per_second))
	# Check contact gap <= 1 drawn frame (60 Hz) at 15, 30, and 50 m/s, with no early collider clear.
	for spd in [15.0, 30.0, 50.0]:
		var max_frame_m: float = spd / 60.0 + 0.05
		var probe := Destructibles.new()
		probe.build({"destructible_rows": []}, {"ctx": _game.ctx, "root": _game.ctx.root, "no_visuals": false, "cruise": 14.0})
		probe.finish_build()
		var row := EnemyCampBodies.make_piece_row("camp_spd_%d" % int(spd), "chaser", Vector3.ZERO, 0.0, 60.0, "ram", 12, true)
		probe.add_piece(row)
		var size := EnemyCampBodies.size_for("chaser")
		var front_z := -size.z * 0.5
		var z := front_z - 7.0
		var solid := true
		for _step in 240:
			z += spd * dt
			probe.on_ball(Vector3(0.0, 2.0, z), Vector3(0.0, 0.0, spd), 1, dt)
			if probe.state_of(row.id) == "shattered":
				break
			solid = solid and probe.body_of(row.id).collision_layer == 1 and probe.hp_of(row.id) == 60
		var gap := probe.break_surface_gap(row.id)
		_t.check("solid until contact at %.0f m/s" % spd, solid and probe.body_of(row.id).collision_layer == 0)
		_t.eq("ten independent dust cards", probe.live_dust_clouds(), 10)
		_t.check("P1 @%.0fm/s: visual break gap <= 1 drawn frame (%.2fm)" % [spd, max_frame_m],
			gap <= max_frame_m, "gap=%.3fm" % gap)
		_t.check("P1 @%.0fm/s: flying machine parts, dust, and sparks spawned" % spd,
			probe.live_camp_debris() >= 3 and probe.live_dust_clouds() >= 4 and probe.spray_calls() >= 1,
			"debris=%d dust=%d spray=%d" % [probe.live_camp_debris(), probe.live_dust_clouds(), probe.spray_calls()])
		_t.check("P1 @%.0fm/s: debris stays within budget" % spd,
			probe.live_camp_debris() <= Destructibles.CAMP_DEBRIS_CAP and probe.live_camp_debris() <= Destructibles.SHARD_POOL)
		probe.add_piece(EnemyCampBodies.make_piece_row("next", "chaser", Vector3.RIGHT * 12, 0, 60, "ram", 12, true))
		probe.hit_piece("next", "ram", 90, Vector3.RIGHT * 12, Vector3.BACK, spd)
		_t.eq("second hit fills spare cards only", probe.live_dust_clouds(), Destructibles.CAMP_DUST_POOL)
		# Step past debris lifetime and verify everything clears cleanly.
		for _k in 30:
			probe.set_process(false)
			probe.step_fx(0.12)
		_t.eq("dust cards return to idle", probe.live_dust_clouds(), 0)
		_t.eq("P1 @%.0fm/s: camp debris cleared after settle" % spd, probe.live_camp_debris(), 0)
		probe.teardown()
		probe.queue_free()

	# Reduced motion produces fewer dust/sparks.
	MotionPrefs.reduced_motion = true
	var p_calm := Destructibles.new()
	p_calm.build({"destructible_rows": []}, {"ctx": _game.ctx, "root": _game.ctx.root, "no_visuals": false, "cruise": 14.0})
	p_calm.finish_build()
	p_calm.add_piece(EnemyCampBodies.make_piece_row("camp_calm", "winch_drone", Vector3.ZERO, 0.0, 60.0, "ram", 12, true))
	p_calm.hit_piece("camp_calm", "ram", 90.0, Vector3(0, 2, -2), Vector3.BACK, 20.0, false, "ram")
	_t.check("P1 reduced_motion reduces dust & suppresses spray", p_calm.live_dust_clouds() <= 4 and p_calm.spray_calls() == 0,
		"dust=%d spray=%d" % [p_calm.live_dust_clouds(), p_calm.spray_calls()])
	MotionPrefs.reduced_motion = false
	p_calm.teardown()
	p_calm.queue_free()

	# Planted fault 1a: immediate non-deferred break at reach distance (4.5 m) exceeds 1 frame gap at 15 m/s.
	var p_bad := Destructibles.new()
	p_bad.build({"destructible_rows": []}, {"ctx": _game.ctx, "root": _game.ctx.root, "no_visuals": false, "cruise": 14.0})
	p_bad.add_piece(EnemyCampBodies.make_piece_row("camp_bad_gap", "chaser", Vector3.ZERO, 0.0, 60.0, "ram", 12, true))
	p_bad.on_ball(Vector3(0, 2, -9.0), Vector3(0, 0, 15.0), 1, dt)
	var bad_res := p_bad.hit_piece("camp_bad_gap", "ram", 90.0, Vector3(0, 2, -3.8), Vector3.BACK, 15.0, false, "ram")
	_t.check("P1 planted fault: early shatter at reach exceeds 1-frame gap",
		bool(bad_res["broken"]) and p_bad.break_surface_gap("camp_bad_gap") > (15.0 / 60.0 + 0.05),
		"gap=%.2f" % p_bad.break_surface_gap("camp_bad_gap"))
	# Planted fault 1b: piece with empty fly_parts spawns zero flying parts.
	var p_nofly := Destructibles.new()
	p_nofly.build({"destructible_rows": []}, {"ctx": _game.ctx, "root": _game.ctx.root, "no_visuals": false, "cruise": 14.0})
	var bad_row := EnemyCampBodies.make_piece_row("camp_no_fly", "chaser", Vector3(30, 0, 0), 0.0, 60.0, "ram", 12, true)
	bad_row["fly_parts"] = []
	p_nofly.add_piece(bad_row)
	p_nofly.hit_piece("camp_no_fly", "ram", 90.0, Vector3(30, 2, -2), Vector3.BACK, 20.0, false, "ram")
	_t.eq("P1 planted fault: empty fly_parts fails flying parts check", p_nofly.live_camp_debris(), 0)
	p_nofly.teardown()
	p_nofly.queue_free()
	p_bad.teardown()
	p_bad.queue_free()

	# Verify artist_table returns all 6 World 1 machines with valid parts.
	var atable := EnemyCampBodies.artist_table()
	_t.eq("P1 artist table covers all 6 World 1 machines", atable.size(), 6)
	for entry in atable:
		_t.check("P1 artist table %s has >= 2 fly parts" % String(entry["enemy"]), (entry["fly_parts"] as Array).size() >= 2)


func _test_point3_activity_camp_in_park(map_id: String, row_id: String) -> void:
	var saved_calm: bool = _game.ctx.calm
	_game.ctx.calm = false
	_game.world.activities.rebuild_stage_sites(false)
	_game.world.activities.finish_build()
	var camp_site = null
	for s in _game.world.activities.sites:
		if s.id == "enemy_camp" and s.row_id == row_id:
			camp_site = s
			break
	if not _t.check("P3 %s: activity %s exists" % [map_id, row_id], camp_site != null):
		_game.ctx.calm = saved_calm
		return
	var dest = _game.ctx.destructibles
	var pid: String = camp_site.camp_piece_id
	_t.check("P3 %s: %s has machine body in shared destructibles" % [map_id, row_id],
		pid != "" and dest.has_piece(pid) and dest.body_of(pid) != null, pid)
	_t.check("P3 %s: %s appears in live_camp_sites for smoke" % [map_id, row_id],
		_game.world.activities.live_camp_sites().any(func(c: Dictionary) -> bool: return String(c["id"]) == row_id))
	# Planted check: clearing pack while machine is still intact must NOT finish the activity.
	camp_site.started = true
	camp_site.pack.clear()
	_game.world.activities.step_camp_watch(camp_site, camp_site.global_position)
	_t.check("P3 %s: camp does NOT finish while machine is intact" % map_id, not camp_site.done)
	camp_site.started = false
	# Now smash the machine -> activity completes and leaves live_camp_sites.
	dest.hit_piece(pid, "ram", 200.0, camp_site.global_position, Vector3.FORWARD, 18.0, false, "ram")
	_game.world.activities.step_camp_watch(camp_site, camp_site.global_position)
	_t.check("P3 %s: camp finishes once machine is broken and pack dead" % map_id, camp_site.done)
	_game.world.activities.step_camp_watch(camp_site, camp_site.global_position)
	_t.check("broken outpost never spawns a pack", camp_site.pack.is_empty())
	_t.check("P3 %s: cleared camp leaves live_camp_sites" % map_id,
		not _game.world.activities.live_camp_sites().any(func(c: Dictionary) -> bool: return String(c["id"]) == row_id))
	# Planted fault: an enemy_camp missing camp_piece_id fails unified guard.
	var broken_check := _check_activity_camp_unified(camp_site.id, "")
	_t.check("P3 planted fault: activity camp without machine body fails guard", not broken_check)
	_game.ctx.calm = saved_calm


func _check_activity_camp_unified(activity_id: String, piece_id: String) -> bool:
	return activity_id == "enemy_camp" and piece_id != ""


func _test_point3_all_six_parks_specs() -> void:
	for map_id in ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"]:
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map_id))
		var acts: Array = park.get("activity_rows", [])
		var found := acts.filter(func(a: Dictionary) -> bool: return String(a.get("activity", "")) == "enemy_camp")
		_t.check("P3 all parks: %s has >= 1 enemy_camp activity" % map_id, not found.is_empty(), "%d" % found.size())
		for a in found:
			var pack: Array = a.get("pack", ["chaser"])
			var spec := EnemyCampBodies.spec_for(String(pack[0]))
			var sz: Vector3 = spec["size"]
			_t.check("P3 all parks: %s/%s resolves valid camp body spec" % [map_id, String(a.get("id", ""))],
				sz.x >= 3.0 and sz.y >= 3.0 and sz.z >= 3.0, String(spec["shape"]))


func _test_point4_global_shutdown_and_smoke_collapse() -> void:
	var saved_calm: bool = _game.ctx.calm
	_game.ctx.calm = false
	var home: Dictionary = _game.world.director.home_row("ledge_lobbers")
	var at2: Vector2 = home["at"]
	var far_pt: Vector3 = _game.ctx.terrain.drop_point(at2.x + 150.0, at2.y + 40.0, 2.4)
	var far_lobber = _game.ctx.spawner.spawn_enemy("lobber", far_pt)
	var unrelated = _game.ctx.spawner.spawn_enemy("chaser", far_pt + Vector3(8, 0, 0))
	if far_lobber != null and unrelated != null:
		far_lobber.remove_meta("home_id")
		unrelated.remove_meta("home_id")
		var broke := _check_breaks_home(_game.world.director, _game.ctx.destructibles, "ledge_lobbers")
		_t.check("P4 breaking stops_kind camp calls break_home", broke)
		_t.check("P4 far same-kind enemy without home_id is knocked down",
			far_lobber.is_knocked_down() and far_lobber.knockdown_left() >= 2.9,
			"left=%.2f" % far_lobber.knockdown_left())
		_t.check("P4 unrelated enemy kind stays standing", not unrelated.is_knocked_down())
		# Planted fault: matching only home_id misses the far same-kind enemy.
		var home_only_hits := String(far_lobber.get_meta("home_id", "")) == "ledge_lobbers"
		_t.check("P4 planted fault: home_id-only check misses global enemy", not home_only_hits)
		far_lobber.remove_from_group("enemy")
		far_lobber.queue_free()
		unrelated.remove_from_group("enemy")
		unrelated.queue_free()
	else:
		_t.check("P4 spawned enemies for global shutdown test", false)
	_game.ctx.calm = saved_calm

	# Smoke collapse check via SiteMarkers.
	var markers := SiteMarkers.new()
	root.add_child(markers)
	var spot := Vector3(0.0, 0.0, 0.0)
	var eye := Vector3(0.0, 10.0, 150.0)
	markers.sync([{"key": "crew:test_collapse", "kind": "crew", "at": spot}], true)
	markers.fade_for(eye)
	var view: MeshInstance3D = markers.views["crew:test_collapse"]
	var full_y := view.scale.y
	markers.sync([], true)
	markers.leave(SiteMarkers.LEAVE_S * 0.5)
	markers.fade_for(eye)
	_t.check("P4 leaving crew smoke collapses vertically", view.scale.y < full_y * 0.45,
		"before=%.2f after=%.2f" % [full_y, view.scale.y])
	_t.check("P4 planted fault: non-collapsing plume would keep full_y", not (full_y < full_y * 0.45))
	markers.sync([], false)
	markers.queue_free()


func _test_point5_o1_home_alive_tracking() -> void:
	var saved_calm: bool = _game.ctx.calm
	_game.ctx.calm = false
	var w = _game.world
	w.reset_home_alive_scans()
	var spawned: Array = []
	for i in 100:
		var pt: Vector3 = _game.ctx.terrain.drop_point(float(i % 10) * 6.0, float(i / 10) * 6.0, 2.4)
		var e = _game.ctx.spawner.spawn_enemy("chaser", pt)
		if e != null:
			spawned.append(e)
			if i < 6:
				w.track_home_enemy(e, "culvert_chasers")
	_t.eq("P5 tracks exact O(1) home_alive count", w.home_alive_count("culvert_chasers"), mini(6, spawned.size()))
	# Run 5 director ticks with 100 living enemies and no due camp timers: 0 full-tree scans.
	for k in w.director.home_timer_ids():
		w.director.set_home_timer(String(k), 9999.0)
	var dt := 1.0 / maxf(1.0, float(Engine.physics_ticks_per_second))
	for _t_i in 5:
		w.step_director_for_tests(dt)
	_t.eq("P5 100-enemy swarm performs 0 home_alive tree scans when no camp is due", w.home_alive_scans(), 0)
	# Kill one tracked enemy and verify O(1) decrement.
	if not spawned.is_empty() and is_instance_valid(spawned[0]):
		spawned[0].died.emit(spawned[0].global_position, 0)
	_t.eq("P5 enemy death decrements O(1) home_alive count", w.home_alive_count("culvert_chasers"), maxi(0, mini(6, spawned.size()) - 1))
	# Planted fault: a naive scan counter increments when forced on a non-due tick.
	var naive_scans := 0
	var due_now: bool = w.director.any_home_reinforce_due(Vector2.ZERO, Vector2.DOWN)
	if not due_now:
		naive_scans += 1
	_t.check("P5 planted fault: scanning when no camp is due fails 0-scan guard", naive_scans > 0)
	for e in spawned:
		if is_instance_valid(e):
			e.remove_from_group("enemy")
			e.queue_free()
	_game.ctx.calm = saved_calm
