extends Node

const FlourishRows := preload("res://src/presentation/flourish_rows.gd")
const BrindleFall := preload("res://src/presentation/brindle_fall.gd")
const Worlds := preload("res://src/core/worlds.gd")


const HOLD_CAP := 2.0
const SHOWN_SECONDS := 0.5
const STOP_ON_ENGAGE := ["world_clear", "stage_clear", "cold_open", "warden_reveal", "handoff"]
const RISE_OUT := 16.0
const RISE_UP := 12.0

var ctx
var player
var crash_spray: Callable
var reward_pending: Callable
var _played_this_run := {}
var _earned_in_fight := {}
var _world_beaten := {}
var _revealed_worlds := {}
var _asked_reveals := {}
var _after_fight: Array = []
var _after_clear := ""
var _clear_due := ""
var _chain: Array[String] = []
var _victory_ids := {}
var _chain_from := ""
var _beat_due := false
var _playing := {}
var _world := []
var _slow := {}


func setup(ctx_ref, player_ref) -> void:
	ctx = ctx_ref
	player = player_ref
	name = "FlourishCues"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	var events = ctx.events
	events.run_started.connect(func(_class_id: String):
		_played_this_run.clear()
		_world_beaten.clear()
		_revealed_worlds.clear()
		_asked_reveals.clear()
		_after_fight.clear()
		_after_clear = ""
		_drop_clear()
		_chain.clear()
		_beat_due = false
		_end_slow()
		if player != null:
			player.stop_all())
	events.boss_arena_entered.connect(_on_arena_entered)
	events.boss_phase_changed.connect(_on_phase)
	events.boss_defeated.connect(_on_boss_defeated)
	events.world_entered.connect(_on_world_entered)
	events.beacon_unsealed.connect(_on_beacon_unsealed)
	events.stage_entered.connect(_on_stage_entered)
	events.rescue_completed.connect(_on_rescue_completed)
	events.warden_sighted.connect(_on_warden_sighted)
	events.warden_engaged.connect(_on_warden_engaged)
	events.achievement_earned.connect(func(id: String): _earned_in_fight[id] = true)
	events.flow_changed.connect(_on_flow_changed)
	if player != null and player.has_signal("finished"):
		player.finished.connect(_on_finished)
	if ctx.flow != null and "victory_plan" in ctx.flow:
		ctx.flow.victory_plan = plan_victory
		ctx.flow.victory_waits = _telling_win


func _boss_id() -> String:
	var row: Dictionary = ctx.flow.boss_row(ctx.stages.world_of(ctx.run.stage))
	return String(row.get("kind", ""))


func _on_arena_entered() -> void:
	_earned_in_fight.clear()
	for id in matching("arrival", _boss_id()):
		if _played_this_run.has(id):
			continue
		_played_this_run[id] = true
		_play(id)


func names_boss() -> bool:
	return matching("arrival", _boss_id()).any(func(id): return player != null and player.reading(id))


func _on_phase(phase: int, _name: String) -> void:
	BrindleFall.seat_admiral(_anchors().get("scooter"))
	for id in matching("phase", _boss_id()):
		if phase in FlourishRows.row(id).get("phases", []):
			_play(id)


func plan_victory() -> Dictionary:
	var boss := _boss_id()
	var routs := matching("rout", boss)
	if routs.is_empty():
		return {"hold": 0.0, "veil": 0.0}
	var rout := routs[0]
	_chain.clear()
	_victory_ids = {rout: true}
	_chain_from = rout
	for id in matching("sign_on", boss):
		if _earned_in_fight.has(String(FlourishRows.row(id).get("earned", ""))):
			_chain.append(id)
			_victory_ids[id] = true
	var base: float = ctx.flow.VICTORY_SECONDS
	var veil := length_of(rout)
	var total := veil
	for id in _chain:
		total += length_of(id)
	var row := FlourishRows.row(rout)
	var hold := clampf(total - base, 0.0, float(row.get("hold_cap", HOLD_CAP)))
	var start := 0.0
	var paid := {}
	for id in [rout] + _chain:
		var end := start + length_of(id)
		paid[id] = clampf(minf(end, base + hold) - maxf(start, base), 0.0, hold)
		start = end
	if player != null:
		player.stop_all()
	_play(rout, paid[rout])
	for id in _chain:
		_playing[id] = {"held": paid[id]}
	return {"hold": hold, "veil": veil, "play_out": bool(row.get("play_out", false))}


static func matching(on: String, boss: String) -> Array[String]:
	var out: Array[String] = []
	for id in FlourishRows.ROWS:
		var row: Dictionary = FlourishRows.ROWS[id]
		if String(row.get("on", "")) == on and String(row.get("boss", "")) == boss:
			out.append(String(id))
	return out


static func matching_world(on: String, world: int) -> Array[String]:
	var out: Array[String] = []
	for id in FlourishRows.ROWS:
		var row: Dictionary = FlourishRows.ROWS[id]
		if String(row.get("on", "")) == on and int(row.get("world_id", 0)) == world:
			out.append(String(id))
	return out


# The reveal for this world's Warden: the row that names its mounting, else the world's first.
static func warden_card(world: int, mounting: String) -> String:
	var rows := matching_world("warden_reveal", world)
	for id in rows:
		if mounting != "" and String(FlourishRows.row(id).get("mounting", "")) == mounting:
			return id
	return "" if rows.is_empty() else rows[0]


static func world_beats(id: String, short: bool) -> Array:
	var world = FlourishRows.row(id).get("world", {})
	return world.get("short" if short else "full", []) if world is Dictionary else []


func length_of(id: String) -> float:
	return FlourishRows.length(id, _short(id))


func _short(id: String) -> bool:
	var profile = ctx.get("profile")
	return profile != null and profile.is_seen(FlourishRows.SEEN_PREFIX + id)


func _play(id: String, held := 0.0, extra_anchors := {}) -> void:
	var full := not _short(id)
	var anchors := _anchors()
	for k in extra_anchors:
		anchors[k] = extra_anchors[k]
	if player == null or not player.play(id, _seed(), anchors):
		return
	_playing[id] = {"held": held, "full": full}
	for beat in world_beats(id, not full):
		_world_beat(id, beat, anchors)


func _seed() -> int:
	return int(ctx.run.run_seed) if ctx.run != null else 0


func _anchors() -> Dictionary:
	var out := {}
	var boss = ctx.get("boss")
	if boss != null:
		for key in ["ship", "scooter", "arena", "warden", "pad"]:
			var node = boss.get(key)
			if node is Node3D and is_instance_valid(node):
				out[key] = node
		if out.has("ship"):
			out["ship_body"] = out.ship.model if out.ship.get("model") is Node3D else out.ship
		if out.has("warden") and not out.has("boss_body"):
			out["boss_body"] = out.warden
		if out.has("pad") and not out.has("arena"):
			out["arena"] = out.pad
		var wreck: Node3D = boss.rout_anchor() if boss.has_method("rout_anchor") else null
		if wreck != null:
			out["wreck"] = wreck
	if ctx.player != null and ctx.player.has_method("body"):
		out["ball"] = ctx.player.body()
	return out


func _on_boss_defeated() -> void:
	if ctx.run != null and ctx.stages != null:
		_world_beaten[ctx.stages.world_of(int(ctx.run.stage))] = true


func _on_world_entered(world: int) -> void:
	var cleared_world := world - 1
	if not _world_beaten.get(cleared_world, false):
		return
	var rows := matching_world("world_clear", cleared_world)
	if rows.is_empty():
		return
	_world_beaten.erase(cleared_world)
	var id := rows[0]
	if _played_this_run.has(id):
		return
	_drop_clear()
	_clear_due = id
	var busy = ctx.get("screen_busy")
	if busy != null:
		busy.request(_clear_due, true)
	set_process(true)
	_ask_clear()


func _on_beacon_unsealed(stage: int) -> void:
	for held in _after_fight:
		_play(held[0], 0.0, held[1])
	_after_fight.clear()
	if ctx.stages == null or not ctx.stages.is_world_last(stage):
		return
	var world: int = ctx.stages.world_of(stage)
	for id in matching_world("stage_clear", world):
		if _played_this_run.has(id):
			continue
		_played_this_run[id] = true
		_play(id)
	if _boss_built(world):
		for id in matching_world("handoff", world):
			if _played_this_run.has(id):
				continue
			_played_this_run[id] = true
			_play(id)


func _on_stage_entered(stage: int, retry: bool) -> void:
	_after_fight.clear()
	if retry:
		_drop_clear()
		_after_clear = ""
		if player != null and player.playing and String(FlourishRows.row(player.id).get("on", "")) in STOP_ON_ENGAGE:
			player.stop_all()
		return
	if ctx.stages == null:
		return
	var world: int = ctx.stages.world_of(stage)
	if stage != ctx.stages.first_of(world):
		return
	var rows := matching_world("cold_open", world)
	if rows.is_empty() or _played_this_run.has(rows[0]):
		return
	var id := rows[0]
	if _clear_pending():
		_after_clear = id
	else:
		_played_this_run[id] = true
		_play(id)


func _on_warden_sighted(stage: int) -> void:
	if ctx.stages == null or ctx.flow == null:
		return
	var world: int = ctx.stages.world_of(stage)
	if _revealed_worlds.has(world):
		return
	var warden = ctx.flow.warden
	var mounting = warden.get("mounting") if is_instance_valid(warden) else null
	var id := warden_card(world, String(mounting) if mounting != null else "")
	if id == "":
		return
	if player != null and player.has(id):
		return
	var extra := {"warden": warden} if is_instance_valid(warden) and warden is Node3D else {}
	_asked_reveals[id] = world
	_play(id, 0.0, extra)


func _on_rescue_completed(quest: String) -> void:
	if ctx.run == null or ctx.stages == null:
		return
	var world: int = ctx.stages.world_of(int(ctx.run.stage))
	var matched := ""
	for id in matching_world("rescue", world):
		if quest in FlourishRows.row(id).get("quests", []):
			matched = id
			break
	if matched == "":
		return
	var extra := {}
	var world_node = ctx.root.get("world") if ctx.root != null else null
	var rescue = world_node.get("rescue") if world_node != null else null
	if rescue != null and rescue.has_method("guest_in") and rescue.guest_in(quest) != "":
		return
	if rescue != null and rescue.has_method("cage"):
		var cage = rescue.cage(quest)
		if cage is Node3D:
			extra["cage"] = cage
	if _fight_live():
		_after_fight.append([matched, extra])
	else:
		_play(matched, 0.0, extra)


func _fight_live() -> bool:
	return ctx.flow != null and ctx.flow.engaged() and ctx.flow.sealed


func _clear_pending() -> bool:
	if _clear_due != "":
		return true
	if player != null and player.playing and player.id in ["spillway_clear", "dig_clear"]:
		return true
	var host = get_parent()
	var story = host.get("spillway_story") if host != null else null
	return story != null and bool(story.get("_clear_due"))


func _boss_built(world: int) -> bool:
	var row: Dictionary = Worlds.boss_of(world)
	return bool(row.get("built", false))


func _on_warden_engaged(_stage: int) -> void:
	if _clear_due != "":
		_drop_clear()
	_after_clear = ""
	if player != null and (
		(player.playing and String(FlourishRows.row(player.id).get("on", "")) in STOP_ON_ENGAGE)
		or player.queued().any(func(q): return String(FlourishRows.row(q).get("on", "")) in STOP_ON_ENGAGE)
	):
		player.stop_all()


func _ask_clear() -> void:
	if _clear_due == "":
		return
	var hud = ctx.root.get("hud") if ctx.root != null else null
	var busy = ctx.get("screen_busy")
	if hud != null and hud.launch_card.showing():
		if busy != null:
			busy.ready(_clear_due)
		return
	if busy != null and not busy.may_show(_clear_due, 0.0):
		return
	var id := _clear_due
	_clear_due = ""
	_rest()
	_played_this_run[id] = true
	if player == null or not player.play(id, _seed(), _anchors()):
		if busy != null:
			busy.done(id)
	else:
		_playing[id] = {"held": 0.0, "full": not _short(id), "busy": true}


func _drop_clear() -> void:
	if _clear_due == "":
		return
	var id := _clear_due
	_clear_due = ""
	var busy = ctx.get("screen_busy") if ctx != null else null
	if busy != null:
		busy.done(id)
	_rest()


func _on_finished(id: String, skipped: bool) -> void:
	if (id == "spillway_clear" or id == "dig_clear") and _after_clear != "":
		var next_open := _after_clear
		_after_clear = ""
		if not skipped and not _played_this_run.has(next_open) and not _fight_live():
			_played_this_run[next_open] = true
			_play(next_open)
	if _asked_reveals.has(id):
		var world := int(_asked_reveals[id])
		_asked_reveals.erase(id)
		var record: Dictionary = player.played.back() if player != null and not player.played.is_empty() else {}
		var cut := String(record.get("cut", ""))
		if cut != "expired" and not (cut == "stopped" and float(record.get("s", 0.0)) < SHOWN_SECONDS):
			_revealed_worlds[world] = true
	if not _playing.has(id):
		return
	var info: Dictionary = _playing.get(id, {})
	_playing.erase(id)
	if skipped and is_instance_valid(info.get("fall")):
		info.fall.settle()
	if bool(info.get("busy", false)) and ctx.get("screen_busy") != null:
		ctx.screen_busy.done(id)
	if String(_slow.get("id", "")) == id:
		_end_slow()
	var held := float(info.get("held", 0.0))
	var cut := "" if player.played.is_empty() else String(player.played.back().get("cut", ""))
	if skipped and _victory_ids.has(id):
		# Moving on: this beat's share of the wait is given back and the next one comes up.
		if ctx.flow != null and ctx.flow.has_method("cut_victory"):
			ctx.flow.cut_victory(held)
		held = 0.0
	if not player.played.is_empty() and String(player.played.back().get("id", "")) == id:
		player.played.back()["held"] = snappedf(held, 0.01)
	elif skipped:
		held = 0.0
	if cut in ["", "skipped"] and id == _chain_from and not _chain.is_empty():
		_next_beat()


# The new crew member waits for the trophy: the hit, the trophy, then the crew.
func _next_beat() -> void:
	_beat_due = reward_pending.is_valid() and bool(reward_pending.call())
	if _beat_due:
		set_process(true)
		return
	var next: String = _chain.pop_front()
	_chain_from = next
	_play(next, float(_playing.get(next, {}).get("held", 0.0)))


func _telling_win() -> bool:
	return reward_pending.is_valid() and bool(reward_pending.call()) or not _chain.is_empty() \
		or player != null and player.playing and _victory_ids.has(player.id)


func _rest() -> void:
	set_process(_beat_due or _clear_due != "" or not _slow.is_empty())


func _on_flow_changed(state: String) -> void:
	if state in ["title", "class_select", "summary", "dead"]:
		_drop_clear()
		_after_clear = ""
		_after_fight.clear()
		_earned_in_fight.clear()
		_asked_reveals.clear()
		_chain.clear()
		_victory_ids.clear()
		_chain_from = ""
		_beat_due = false
		for active_id in _playing.keys():
			if bool(_playing[active_id].get("busy", false)) and ctx.get("screen_busy") != null:
				ctx.screen_busy.done(active_id)
		_playing.clear()
		_end_slow()
		for node in _world:
			if is_instance_valid(node):
				node.queue_free()
		_world.clear()


func _reduced_motion() -> bool:
	return ctx.camera != null and bool(ctx.camera.get("reduced_motion"))


func _world_beat(id: String, beat: Dictionary, anchors: Dictionary) -> void:
	var still := _reduced_motion()
	if still and (beat.get("kind") != "collapse" or FlourishRows.row(id).has("fall")):
		return
	match String(beat.get("kind", "")):
		"slow":
			_slow_for(id, float(beat.get("at", 0.0)), float(beat.get("for", 0.0)), float(beat.get("scale", 1.0)))
		"rise":
			_rise(float(beat.get("at", 0.0)), float(beat.get("seconds", 1.0)))
		"collapse":
			if anchors.has("arena"):
				var motion: Dictionary = FlourishRows.row(id).get("fall", {})
				var kit: Node3D
				if not motion.is_empty():
					kit = ctx.boss.fallen_kit() if ctx.boss.has_method("fallen_kit") else null
					if kit == null:
						return
				var fall := BrindleFall.new()
				if crash_spray.is_valid() and not still:
					fall.landed.connect(crash_spray)
				anchors.arena.add_child(fall)
				_world.append(fall)
				_playing[id]["fall"] = fall
				if kit != null:
					anchors["wreck"] = fall.stage_kit(kit, motion, ctx.player.shown_position(), beat.seconds, ctx.root.audio(), Callable())
				elif still:
					# Nothing tumbles and the lens stays put. He simply lies where he would have come to rest.
					anchors["wreck"] = fall.stage(anchors.get("scooter"), ctx.player.shown_position(), beat.seconds, ctx.root.audio())
					fall.settle()
				else:
					fall.stage(anchors.get("scooter"), ctx.player.shown_position(), beat.seconds, ctx.root.audio())
					anchors["wreck"] = fall.frame_rout(ctx.player.shown_position)
		"glance":
			_glance(String(beat.get("anchor", "ship")), float(beat.get("seconds", 0.9)), float(beat.get("at", 0.0)), id)


func _glance(anchor: String, seconds: float, at := 0.0, id := "") -> void:
	if ctx.camera == null or not ctx.camera.has_method("glance_at"):
		return
	if not _hands_on():
		return
	var subject = _anchors().get(anchor)
	if not subject is Node3D:
		return
	if at <= 0.0:
		ctx.camera.glance_at(subject, seconds)
		return
	get_tree().create_timer(at, false).timeout.connect(func():
		if _playing.has(id) and not _reduced_motion() and is_instance_valid(subject) and subject.is_inside_tree() and ctx.camera != null:
			ctx.camera.glance_at(subject, seconds))


func _hands_on() -> bool:
	return ctx.root != null and not bool(ctx.root.get("bot_driven"))


func _slow_for(id: String, at: float, seconds: float, scale: float) -> void:
	if not _hands_on() or seconds <= 0.0 or ctx.root == null or not ctx.root.has_method("slow_motion"):
		return
	_slow = {"id": id, "from": at, "to": at + seconds, "scale": scale}
	set_process(true)


func _process(_delta: float) -> void:
	if _clear_due != "":
		_ask_clear()
	if _beat_due:
		if _chain.is_empty():
			_beat_due = false
		else:
			_next_beat()
	if _slow.is_empty():
		_rest()
		return
	if not player.has(String(_slow.id)):
		_end_slow()
		return
	var on: bool = not get_tree().paused and player.in_window(String(_slow.id), float(_slow.from), float(_slow.to))
	ctx.root.slow_motion(float(_slow.scale) if on else 1.0)


func _end_slow() -> void:
	if _slow.is_empty():
		return
	_slow = {}
	_rest()
	ctx.root.slow_motion(1.0)


func _rise(at: float, seconds: float) -> void:
	if not _hands_on():
		return
	var boss = ctx.get("boss")
	var ship = boss.get("ship") if boss != null else null
	var arena = boss.get("arena") if boss != null else null
	if not (ship is Node3D) or not is_instance_valid(ship) or ship.get("model") == null or not (arena is Node3D):
		return
	var model: Node3D = ship.model
	var tween := model.create_tween()
	tween.tween_interval(at)
	tween.tween_method(func(f: float):
		if not is_instance_valid(model) or not is_instance_valid(ship) or not is_instance_valid(arena):
			return
		var out := Vector3(ship.global_position.x - arena.global_position.x, 0.0, ship.global_position.z - arena.global_position.z).normalized()
		var e := 1.0 - pow(1.0 - f, 3.0)
		var offset := out * RISE_OUT * (1.0 - e) + Vector3.UP * (RISE_UP * (1.0 - e) + 4.0 * sin(PI * e) * (1.0 - e))
		model.position = ship.global_basis.inverse() * offset, 0.0, 1.0, seconds)
	tween.tween_callback(func():
		if is_instance_valid(model):
			model.position = Vector3.ZERO)
