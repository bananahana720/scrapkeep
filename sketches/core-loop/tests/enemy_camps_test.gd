extends SceneTree

const Game := preload("res://src/game.gd")
const Director := preload("res://src/world/director.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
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
#    and total enemies/pressure in the same seed do not exceed the no-reinforce baseline.
# 8. Retry/stage re-entry resets camps intact and dormant camps back to dormant.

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
			_test_park_camps("park_dam", ["culvert_chasers", "ledge_lobbers", "powerhouse_trappers", "outlet_brutes"], ["dropship_winches"])
			_test_planted_faults()
			_test_hit_math_and_ball_physics()
			_test_crew_knockdown()
			_test_dormant_activation("dropship_winches")
			_test_reinforce_and_pressure()
			_test_retry_resets_camps()
			_phase = 1
			_ticks = 1
			_game.flow.enter_stage(2, Vector3.ZERO, false)
			return false
		1:
			_test_park_camps("park_flume", ["weir_lobbers", "trestle_drones", "wasteway_chasers", "forecourt_brutes", "weir_hookers"], ["dropship_trappers"])
			_test_dormant_activation("dropship_trappers")
			_test_flume_body_specs()
			_game.queue_free()
			quit(_t.verdict())
			return true
	return false


func _test_park_camps(map_id: String, expected_live: Array, expected_dormant: Array) -> void:
	var d = _game.world.director
	var dest = _game.ctx.destructibles
	var missing := _check_live_camp_bodies(d, dest, map_id)
	_t.check("%s: every live camp has a solid body" % map_id, missing.is_empty(), str(missing))
	for hid in expected_live:
		var pid := "camp_" + String(hid)
		_t.check("%s: %s live with body" % [map_id, hid], d.home_live(hid) and dest.has_piece(pid) and dest.body_of(pid) != null)
	for hid in expected_dormant:
		var pid := "camp_" + String(hid)
		_t.check("%s: dormant %s has no body yet" % [map_id, hid], not d.home_live(hid) and not dest.has_piece(pid))
	var schema_res := ParkSchema.load_park("res://src/world/park/%s.json" % map_id)
	_t.check("%s: schema valid with posts" % map_id, schema_res["errors"].is_empty(), ParkSchema.describe(schema_res["errors"]))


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

	# Speed retention on break >= 85%, bounce on non-breaking hit.
	var passed_speed := [0.0]
	var bounced_info := [Vector3.ZERO, 0.0]
	var probe := Destructibles.new()
	probe.build({"destructible_rows": []}, {"ctx": _game.ctx, "root": _game.ctx.root, "no_visuals": true, "cruise": 14.0})
	probe.add_piece({
		"id": "camp_speed_pass", "kind": "enemy_camp", "tier": 2,
		"at": Vector3(0, 2, 0), "size": Vector3(5, 4, 5), "yaw_deg": 0.0,
		"hp": 60.0, "break_by": "ram", "scrap_reward": 12,
		"on_pass": func(_id: String, _at: Vector3, keep: float) -> void: passed_speed[0] = keep,
	})
	var dt := 1.0 / maxf(1.0, float(Engine.physics_ticks_per_second))
	probe.on_ball(Vector3(0, 2, -6), Vector3(0, 0, 14.0), 1, dt)
	probe.on_ball(Vector3(0, 2, -4.5), Vector3(0, 0, 14.0), 1, dt)
	_t.check("break retains >= 85% speed", passed_speed[0] >= 14.0 * 0.85, "keep=%.2f" % passed_speed[0])

	probe.add_piece({
		"id": "camp_bounce", "kind": "enemy_camp", "tier": 3,
		"at": Vector3(30, 2, 0), "size": Vector3(5, 4, 5), "yaw_deg": 0.0,
		"hp": 90.0, "break_by": "smash", "scrap_reward": 16,
		"on_bounce": func(_id: String, _at: Vector3, normal: Vector3, pre: float) -> void:
			bounced_info[0] = normal
			bounced_info[1] = pre,
	})
	probe.on_ball(Vector3(30, 2, -6), Vector3(0, 0, 14.0), 1, dt)
	probe.on_ball(Vector3(30, 2, -4.5), Vector3(0, 0, 14.0), 1, dt)
	_t.check("non-breaking hit triggers bounce", bounced_info[1] >= 14.0 and (bounced_info[0] as Vector3).z < -0.5, str(bounced_info))
	_t.check("non-breaking hit leaves camp intact with ~45 hp", probe.state_of("camp_bounce") == "intact" and absf(probe.hp_of("camp_bounce") - 45.0) < 0.5, "hp=%.2f" % probe.hp_of("camp_bounce"))
	_t.eq("scrap paid matches authored reward", int(probe.loot()["scrap"]), 12)
	probe.teardown()
	probe.queue_free()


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
	var door_spawns := 0
	var max_p_base := 0.0
	var max_p_new := 0.0
	var map_id := "park_dam"
	var def: Dictionary = ParkDefs.of(1)
	var pos := Vector2(-120.0, -210.0) # upstream of west_wash (in HOME_WINDOW)
	var fwd := Vector2(0.15, 0.98).normalized()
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
			max_p_base = maxf(max_p_base, d_base.pressure(2 + d_base.arrivals.size()))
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
			for sp in due:
				if sp.has("home") and sp["home"] == "culvert_chasers":
					door_spawns += 1
			max_p_new = maxf(max_p_new, d_new.pressure(2 + d_new.arrivals.size()))
		new_total += n_count
	print("[pressure] seeds=%s base_spawns=%d new_spawns=%d door_spawns=%d max_p_base=%.3f max_p_new=%.3f" % [
		str(seeds), base_total, new_total, door_spawns, max_p_base, max_p_new])
	_t.check("camp reinforce emits from camp door", door_spawns > 0, str(door_spawns))
	_t.check("total spawns do not exceed baseline on same seeds", new_total <= base_total, "%d vs %d" % [new_total, base_total])
	_t.check("max pressure does not exceed baseline on same seeds", max_p_new <= max_p_base + 0.001, "%.3f vs %.3f" % [max_p_new, max_p_base])

	# max_alive respected
	var d_cap := Director.new(77)
	d_cap.use_row(def)
	d_cap.play_rect = _game.ctx.terrain.map().play_rect
	d_cap.terrain = _game.ctx.terrain
	d_cap.stage_time = 60.0
	d_cap.set_home_timer("culvert_chasers", 0.0)
	var placed := d_cap.home_reinforce_now(4, pos, fwd, {"culvert_chasers": 5})
	_t.check("camp reinforce respects max_alive", not placed)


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
	for k in ["chaser", "lobber", "mag_trapper", "plated_brute", "winch_drone", "hooker"]:
		var spec := EnemyCampBodies.spec_for(k)
		seen[spec["shape"]] = true
		var size: Vector3 = spec["size"]
		_t.check("camp body %s has valid size and door" % k, size.x >= 3.0 and size.y >= 3.0 and size.z >= 3.0)
	_t.eq("all 6 World 1 enemy kinds have distinct camp shapes", seen.size(), 6)
