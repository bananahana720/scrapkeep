extends RefCounted

const RACK_NEAR_M := 25.0
const Intent := preload("res://src/movement/intent.gd")
const EVENTS := [
	"enemy_struck", "enemy_killed", "scrap_collected", "cogs_collected", "carved",
	"harpoon_bit", "harpoon_smashed", "grapple_fired", "boss_attack_telegraphed",
	"attack_cued", "boss_phase_changed", "boss_weak_point_hit", "boss_defeated",
	"synergy_discovered", "special_used", "shot_fired", "part_gained", "evolution_fired",
	"reward_offered", "reward_chosen", "event_started", "event_progress", "tree_picked", "core_gained", "panel_gained", "active_fired", "run_ended",
]

var game
var console
var rng := RandomNumberGenerator.new()
var intent := Intent.Scripted.new()
var lane: String
var counts := {}
var near_rack := false
var racks_sold := 0
var destination := Vector3.INF
var focus_id := 0
var reaction := 0
var previous_speed := Vector3.ZERO
var card_index := -1
var menu_moves := 0
var proc_total := 0
var stuck_frames := 0
var detour_frames := 0
var detour_side := 1.0


func sample(host, dev, key: String, frames: int) -> Dictionary:
	game = host
	console = dev
	lane = key
	if game.run.run_seed_override == null or game.audio() == null:
		return {"ok": false, "text": "!highlight needs a seed and audio"}
	if lane == "camp" and not game.screens.walking():
		return {"ok": false, "text": "!camp walk unavailable"}
	if lane not in ["title", "camp"] and not game.flow.in_play():
		return {"ok": false, "text": "!highlight needs a live run"}
	rng.seed = game.run.run_seed_override
	var audio = game.audio()
	var rows := []
	var old_source = game.player.source if game.player != null else null
	if lane != "title":
		game.player.source = intent
	_counts()
	var cues: int = audio.cue_log_total
	var first := Engine.get_process_frames()
	var flags := _flags()
	var valid := true
	for i in frames:
		if flags != _flags() or console.fight.frozen() or console.fight.time_scale() != 1.0:
			valid = false
			break
		var row := {}
		if lane == "title":
			_navigate(row)
		else:
			_play(row)
		await game.get_tree().process_frame
		row.merge(_counts())
		row["cues"] = audio.cue_log_total - cues
		cues = audio.cue_log_total
		row["audible"] = int(AudioServer.get_bus_peak_volume_left_db(0, 0) > -75.0)
		rows.append(row)
	if lane != "title":
		game.player.source = old_source
	if not valid or flags != _flags():
		return {"ok": false, "text": "!capture settings changed"}
	var data := {"lane": lane, "seed": game.run.run_seed_override, "run_seed": game.run.run_seed, "start": first, "samples": rows,
		"flags": flags, "pilot": game.run.class_id(), "flow": game.flow.state_name()}
	return {"ok": true, "text": "sampled %d frames" % frames, "data": data}


func _flags() -> Dictionary:
	var title := lane == "title"
	var start = game.screens.button_for("start") if title else null
	return {"profile": game.tuning.option("profile"), "god": console.fight.god, "calm": game.ctx.calm,
		"hud_visible": game.flow.state_name() == "title" and start != null and start.is_visible_in_tree() if title else game.hud.visible}


func _counts() -> Dictionary:
	var row := {}
	if lane == "builds":
		var total_procs := 0
		for count in game.build.item_procs().values():
			total_procs += int(count)
		row["procs"] = maxi(0, total_procs - proc_total)
		row["synergies"] = game.build.active_synergies().size()
		proc_total = total_procs
	for event in EVENTS:
		var total: int = console.inspect.event_count(event)
		if total > int(counts.get(event, 0)):
			row[event] = total - int(counts.get(event, 0))
		counts[event] = total
	return row


func _navigate(row: Dictionary) -> void:
	var focus = game.get_viewport().gui_get_focus_owner()
	var id: int = focus.get_instance_id() if focus != null else 0
	row["focus"] = int(id != focus_id)
	focus_id = id
	reaction -= 1
	if reaction <= 0:
		reaction = rng.randi_range(18, 42)
		var event := InputEventAction.new()
		event.action = "ui_down" if focus == null or rng.randf() < 0.65 else "ui_up"
		event.pressed = true
		game.get_viewport().push_input(event)
		event.pressed = false
		game.get_viewport().push_input(event)


func _play(row: Dictionary) -> void:
	var player = game.player
	var pos: Vector3 = player.shown_position()
	var velocity: Vector3 = player.state.velocity
	var enemies: Array = console.fight.living()
	var speed := velocity.length()
	row["speed"] = snappedf(speed, 0.01)
	row["turn"] = snappedf(previous_speed.cross(velocity.normalized()).length() * speed, 0.01)
	previous_speed = velocity.normalized()
	row["crowd"] = enemies.size()
	row["near"] = 0
	row["line"] = int(player.kit.hooked)
	row["boss"] = int(game.flow.boss_active)
	if lane == "camp":
		if not destination.is_finite() or pos.distance_to(destination) < 4.0:
			row["visit"] = int(destination.is_finite())
			var zones: Array = game.camp_hub.zone_ids()
			destination = game.camp_hub.zone_position(zones[rng.randi_range(0, zones.size() - 1)])
	else:
		var nearest := Vector3.INF
		for enemy in enemies:
			var at: Vector3 = enemy.global_position
			if pos.distance_to(at) < 20.0:
				row["near"] += 1
			if pos.distance_squared_to(at) < pos.distance_squared_to(nearest):
				nearest = at
		destination = _target(pos, nearest, row)
		if _choose_card(row) or (lane == "ui" and _browse_menu(row)):
			return
	var local: Vector3 = game.camera.yaw_basis().inverse() * (destination - pos)
	var move := Vector2(local.x, -local.z).normalized()
	var approach := lane in ["reward", "runarc", "creatures"]
	var distance := Vector2(local.x, local.z).length()
	if approach:
		var drift: Vector3 = game.camera.yaw_basis().inverse() * velocity
		move = _steer(move, distance, Vector2(drift.x, -drift.z))
	elif game.flow.boss_active and local.length() < 24.0:
		move = move.rotated(1.2)
	intent.hold["move"] = move
	if lane != "camp":
		var turn := clampf(atan2(local.x, -local.z) * 1.5, -1.0, 1.0)
		game.camera.look_stick(Vector2(turn, 0), game.get_process_delta_time())
		intent.hold["fire_held"] = lane != "horde"
		intent.hold["harpoon_held"] = player.kit.hooked
	if reaction <= 0:
		reaction = rng.randi_range(12, 30)
		intent.press = {"shift_pressed": distance > 45.0 if approach else speed < 18.0, "fire_pressed": lane != "horde", "active_pressed": row["near"] > 0,
			"harpoon_pressed": not approach and not player.kit.hooked and (lane == "harpoon" or row["near"] > 0),
			"jump_pressed": speed < 2.0 or detour_frames > 0}
	reaction -= 1


func _steer(heading: Vector2, distance: float, velocity: Vector2) -> Vector2:
	stuck_frames = stuck_frames + 1 if distance > 10.0 and velocity.length() < 5.0 else 0
	if stuck_frames >= 15 and detour_frames == 0:
		detour_side *= -1.0
		detour_frames = 30
		stuck_frames = 0
	if detour_frames > 0:
		intent.hold["brake_held"] = false
		detour_frames -= 1
		return heading.rotated(detour_side * 1.3)
	var desired := heading * clampf(distance * 0.7, 5.0, 32.0)
	intent.hold["brake_held"] = distance < 40.0 and velocity.dot(heading) < velocity.length() * 0.65
	return (desired - velocity).normalized()


func _browse_menu(row: Dictionary) -> bool:
	var menu = game.get_node_or_null("PauseMenu")
	if menu == null or menu_moves >= 4:
		return false
	if not menu.is_open():
		if not menu.can_open():
			return false
		menu.open()
	_navigate(row)
	menu_moves += row.focus
	if menu_moves >= 4:
		menu.close()
	return true


func _choose_card(row: Dictionary) -> bool:
	var workshop = game.get_node_or_null("Workshop")
	var kit: bool = workshop != null and workshop.pick.is_open()
	if not kit and not game.flow.start_pick_open():
		return false
	var card = workshop.pick if kit else game.flow.start_card
	row["cards"] = 1
	reaction -= 1
	if reaction > 0:
		return true
	var focused: int = card.focused_index() if kit else card.focused_tile()
	if card_index < 0:
		var options: int = card.cards().size() if kit else game.run.start_pick_options().size()
		card_index = rng.randi_range(0, maxi(options - 1, 0))
	if focused == card_index:
		card.confirm()
		card_index = -1
		row["picked"] = 1
	else:
		card.step_focus(signi(card_index - focused))
	reaction = rng.randi_range(10, 24)
	return true


func _target(pos: Vector3, nearest: Vector3, row: Dictionary) -> Vector3:
	var build = game.build
	if game.flow.boss_active:
		var boss = game.ctx.boss
		if boss != null and "ship" in boss and is_instance_valid(boss.ship):
			return boss.ship.global_position
	if not build.gates.offers.is_empty():
		return build.gates.offers[0].at
	if lane in ["runarc", "pois", "reward"]:
		var wares: Array = build.racks.wares().filter(func(ware: Dictionary) -> bool: return ware["price"] <= game.run.cogs)
		wares.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return pos.distance_to(a["at"]) < pos.distance_to(b["at"]))
		var at_rack: bool = not wares.is_empty() and wares[0]["kind"] != "" and pos.distance_to(wares[0]["at"]) < RACK_NEAR_M
		row["station"] = int(at_rack)
		row["arrival"] = int(at_rack and not near_rack)
		row["purchase"] = int(build.racks.sold > racks_sold)
		near_rack = at_rack
		racks_sold = build.racks.sold
		row["overtime"] = int(game.overtime_active())
		var closest := Vector3.INF
		for site in game.world.activities.sites:
			if is_instance_valid(site) and site.is_inside_tree() and pos.distance_to(site.global_position) < pos.distance_to(closest):
				closest = site.global_position
		if not wares.is_empty() and pos.distance_to(wares[0]["at"]) < pos.distance_to(closest):
			return wares[0]["at"]
		if closest.is_finite():
			return closest
	if lane == "horde" and nearest.is_finite() and pos.distance_to(nearest) < 18.0:
		return pos + (pos - nearest).rotated(Vector3.UP, 0.6)
	if nearest.is_finite() and lane not in ["roll", "world1", "dig", "highdraft"]:
		return nearest
	return game.flow.beacon.global_position
