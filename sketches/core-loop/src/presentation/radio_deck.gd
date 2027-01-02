extends Node

const InPieces := preload("res://src/core/in_pieces.gd")
const Radio := preload("res://src/core/radio.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const RadioDial := preload("res://src/ui/radio_dial.gd")
const RadioCache := preload("res://src/world/radio_cache.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")


const PLAN_EVERY := 0.25
# A song found while the score plays a tune for something on the screen (a strong enemy, an event, a special) is filed at
# once, but its card and the song itself wait together until that tune is over and the park's own has had this long.
# Else three tunes come within a second. After WAIT_MOST_S it waits no longer, nor once play ends, and the save keeps it.
# A cache the ball touched never waits.
const SETTLED_S := 8.0
const WAIT_MOST_S := 60.0
const SILENT_STATES := ["stage", "beacon", "gates", "launch", "boss", "dead"]

var game
var radio := Radio.new()
var dial
var applied := {}
var _audio
var _counts := {}
# The unheard score tune the radio yields to and names on the chip ("New signal: ...").
var cut_in := ""
var _plan_left := 0.0
var _dirty := false
var _after_song := false
var _tick_accum := 0.0
var _pending_takes_by_sig := {}
var _pending_takes_profile = null
# Found songs that are not yet announced, and how long each has waited.
var _waiting: Array[String] = []
var _waited := 0.0
var _settled := SETTLED_S


func _sync_pending_takes() -> void:
	var prof = game.ctx.profile if game != null and game.get("ctx") != null else null
	if is_same(prof, _pending_takes_profile) and not _pending_takes_by_sig.is_empty():
		return
	_pending_takes_profile = prof
	_pending_takes_by_sig.clear()
	var by_sig := RadioTakes.by_signal()
	for sig_name in by_sig:
		var unfound: Array = []
		for tid in by_sig[sig_name]:
			if prof == null or not prof.has_tune(tid):
				unfound.append(tid)
		_pending_takes_by_sig[sig_name] = unfound


func setup(game_ref) -> void:
	game = game_ref
	MusicCredit.read_ahead()
	_audio = game.audio()
	var saved: Dictionary = game.ctx.profile.radio()
	radio.from_dict(saved)
	var left: Variant = saved.get("waiting", [])
	for id: Variant in (left if left is Array else []):
		if id is String and RadioTakes.take(String(id)).size() > 0:
			_waiting.append(String(id))
	if game.hud != null:
		dial = RadioDial.new()
		dial.name = "RadioDial"
		dial.deck = self
		game.hud.mount_corner(dial)
	var events = game.events
	if events != null:
		events.run_started.connect(func(_class_id: String):
			_counts.clear()
			_drop_card())
		events.flow_changed.connect(_on_flow_changed)
		events.stage_entered.connect(func(_stage: int, _retry: bool):
			_drop_card()
			InPieces.last(_place_caches)
			_plan_now())
		var bus_args := _signal_args(events)
		for on in RadioTakes.by_signal():
			if not bus_args.has(on):
				push_warning("radio: no bus signal %s for a take" % on)
				continue
			_listen(events, on, bus_args[on])
	if _audio != null:
		if _audio.has_signal("tune_heard"):
			_audio.tune_heard.connect(_on_tune_heard)
		if _audio.has_signal("radio_yielded"):
			_audio.radio_yielded.connect(func(_reason: String): applied = {})


func _exit_tree() -> void:
	MusicCredit.release()


static func _signal_args(events: Object) -> Dictionary:
	var out := {}
	for info in events.get_signal_list():
		out[info["name"]] = info["args"].map(func(a): return a["name"])
	return out


func _listen(events: Object, on: String, names: Array) -> void:
	var handler := func(a = null, b = null, c = null, d = null, e = null, f = null):
		_sync_pending_takes()
		var pending: Array = _pending_takes_by_sig.get(on, [])
		if pending.is_empty():
			return
		var values := [a, b, c, d, e, f]
		var args := {}
		for i in names.size():
			args[names[i]] = values[i]
		bus_signal(on, args)
	events.connect(on, handler)


func bus_signal(on: String, args: Dictionary) -> void:
	var stage := _stage()
	_sync_pending_takes()
	for id in _pending_takes_by_sig.get(on, []):
		var rule: Dictionary = RadioTakes.take(id)["found"]
		# Most wait for one kind of machine, and that is the quickest thing to ask.
		var where: Dictionary = rule.get("where", {})
		var kind: Variant = where.get("kind")
		if kind != null and str(args.get("kind")) != str(kind):
			continue
		if _found(id) or not RadioTakes.counts(rule, args, stage):
			continue
		_counts[id] = int(_counts.get(id, 0)) + 1
		if int(_counts[id]) >= RadioTakes.needed(rule):
			find(id)


func _on_tune_heard(tune: String) -> void:
	for t in RadioTakes.takes():
		if t["found"].get("on") == "heard" and t["found"].get("tune") == tune:
			find(String(t["id"]))


func cache_found(id: String) -> bool:
	var t := RadioTakes.take(id)
	if t.is_empty() or t["found"].get("on") != "cache" or not is_live():
		return false
	find(id)
	return game.ctx.profile.has_tune(id)


func find(id: String) -> bool:
	var profile = game.ctx.profile
	if RadioTakes.take(id).is_empty() or not profile.hear_tune(id):
		return false
	_pending_takes_by_sig.clear()
	var t := RadioTakes.take(id)
	var rule: Dictionary = t["found"]
	if String(rule.get("on", "")) != "cache" and is_live() and radio.station != Radio.OFF and (_score_busy() or not _waiting.is_empty()):
		if _waiting.is_empty():
			_waited = 0.0
			_settled = 0.0
		_waiting.append(id)
	else:
		_announce(id)
	game.events.radio_take_found.emit(id, String(t["tier"]), String(rule.get("on", "")))
	_save()
	return true


func _score_busy() -> bool:
	var score: Object = _audio
	if bool(context().get("boss", false)) and not _waiting.is_empty():
		return true
	return score != null and score.has_method("plays_for_something") and bool(score.call("plays_for_something"))


func _tend_waiting(delta: float) -> void:
	if _waiting.is_empty():
		return
	_waited += delta
	_settled = 0.0 if _score_busy() else _settled + delta
	if _settled >= SETTLED_S or _waited >= WAIT_MOST_S:
		_announce_waiting()


# All cards at once, and the last song plays: one after another they would cut each other off.
func _announce_waiting() -> void:
	var due := _waiting
	_waiting = []
	for id in due:
		_announce(id)
	if not due.is_empty():
		_save()


func _announce(id: String) -> void:
	var t := RadioTakes.take(id)
	var hud: Object = game.hud
	if hud != null and hud.has_method("take_found"):
		hud.call("take_found", String(t["name"]), Radio.station_name(String(t["station"])), String(t["tier"]),
			MusicCredit.line(MusicCredit.of_track(id)))
	if _audio != null:
		_audio.play_as_it_opens("bay_jukebox", "UI")
	var before := radio.station
	if radio.premiere(id, context()) and radio.station != before and dial != null and not game.opening.live:
		dial.swell()
	_plan_now()


func _place_caches() -> void:
	# Called deferred, so the game may have closed meanwhile.
	if not is_inside_tree():
		return
	for old in get_tree().get_nodes_in_group(RadioCache.GROUP):
		old.queue_free()
	var terrain = game.ctx.get("terrain")
	var root = game.ctx.get("root")
	if terrain == null or root == null or not terrain.has_method("map") or terrain.map() == null:
		return
	var map = terrain.map()
	RadioCache.spawn_for(String(map.title), _found, root, self, game.ctx.player, map.sky_below() if map.has_method("sky_below") else -INF)


func _found(id: String) -> bool:
	return game.ctx.profile.has_tune(id)


func _unhandled_input(event: InputEvent) -> void:
	if not is_live() or event.is_echo():
		return
	if event.is_action_pressed("cl_radio_next"):
		turn(1)
	elif event.is_action_pressed("cl_radio_prev"):
		turn(-1)
	elif event.is_action_pressed("cl_radio_skip"):
		skip()
	elif event.is_action_pressed("cl_radio_pin"):
		toggle_pin()
	else:
		return
	get_viewport().set_input_as_handled()


func turn(direction: int) -> void:
	radio.turn(direction)
	cut_in = ""
	_blip(Radio.dial().find(radio.station))
	_changed()


func skip() -> void:
	if radio.station in [Radio.OFF, Radio.LIVE]:
		turn(1)
		return
	radio.skip(context())
	cut_in = ""
	_blip(3)
	_changed()


func toggle_off() -> void:
	radio.toggle_off()
	_blip(0)
	_changed()


func toggle_pin() -> void:
	radio.toggle_pin()
	if _audio != null and _audio.radio_hold != "":
		_audio.radio_pinned = radio.pinned
	_changed()


func tune(id: String) -> void:
	radio.tune(id)
	_changed()


# `asked`: the player pressed something. A song that has had its time changes by itself.
func _changed(asked := true) -> void:
	_dirty = true
	if dial != null:
		dial.swell(asked)
		if radio.station == Radio.OFF:
			dial.forget()
	_plan_now()


func _drop_card() -> void:
	if dial != null:
		dial.drop()


func _blip(step: int) -> void:
	if _audio != null:
		_audio.play("flow_changed", -4.0, pow(2.0, [0, 2, 4, 5, 7, 9, 11][posmod(step, 7)] / 12.0), "UI")


func is_live() -> bool:
	return game != null and game.flow != null and game.flow.in_play()


func music_engine() -> Variant:
	return _audio.engine if _audio != null else null


func _stage() -> int:
	var run = game.ctx.get("run") if game.ctx != null else null
	return int(run.stage) if run != null else 0


func context() -> Dictionary:
	var world := 0
	var fresh := false
	if _audio != null:
		var zone := String(_audio.music_state().get("zone", ""))
		world = int(zone.get_slice("-", 0)) if zone != "" else 0
		var wanted: String = _audio.score_tune_wanted()
		if _audio.tune_unheard(wanted):
			cut_in = wanted
		fresh = cut_in != "" and cut_in == wanted
		if not fresh:
			cut_in = ""
	var flow = game.flow
	var boss: bool = flow.state_name() == "boss" or (flow.has_method("engaged") and flow.engaged() and bool(flow.get("sealed")))
	var moment: bool = _audio != null and _audio.has_method("moment_live") and _audio.moment_live()
	var finale: bool = _audio != null and bool(_audio.get("radio_finale"))
	var sound: Object = _audio
	var rival := moment and bool(sound.get("miniboss_plays"))
	return {"found": game.ctx.profile.tune_ids(), "world": world, "boss": boss, "fresh": fresh, "moment": moment, "finale": finale,
		"rival": rival,
		"song_left": _audio.radio_song_left() if _audio != null and _audio.has_method("radio_song_left") else 0.0}


func _process(delta: float) -> void:
	if not is_live():
		return
	_tend_waiting(delta)
	_plan_left -= delta
	_tick_accum += delta
	if _tick_accum < 0.05 and _plan_left > 0.0 and delta > 0.0:
		return
	var step_dt := _tick_accum
	_tick_accum = 0.0
	var ctx := context()
	if radio.tick(step_dt, ctx):
		_after_song = true
		_changed(false)
		_after_song = false
	if _plan_left <= 0.0:
		_apply(radio.decide(ctx))


func _plan_now() -> void:
	_plan_left = 0.0
	if is_live():
		_apply(radio.decide(context()))


func _apply(plan: Dictionary) -> void:
	_plan_left = PLAN_EVERY
	if _audio == null or not _audio.sound_ready:
		return
	_audio.set_radio_silenced(plan["play"] == "silence")
	match plan["play"]:
		"track":
			if _audio.radio_hold != plan["id"]:
				if not _audio.radio_play(plan["id"], RadioTakes.record_of(plan["id"]), radio.pinned, _after_song):
					return
			_audio.radio_pinned = radio.pinned
		_:
			if _audio.radio_hold != "":
				_audio.radio_release(_after_song)
	applied = plan


func _on_flow_changed(state: String) -> void:
	if not state in SILENT_STATES and _audio != null:
		_audio.set_radio_silenced(false)
	if not game.flow.in_play():
		_announce_waiting()
		applied = {}
		if _dirty:
			_save()
	else:
		_plan_now()


func _save() -> void:
	_dirty = false
	var profile = game.ctx.profile
	profile.set_radio(radio.to_dict().merged({"waiting": _waiting}))
	if profile.can_save and not profile.save():
		push_warning("radio: not saved: %s" % profile.last_error)


func _hint(station: String) -> String:
	for id in RadioTakes.on_station(station):
		if RadioTakes.is_take(id) and not _found(id):
			return String(RadioTakes.take(id)["where"])
	return ""


# The dial carries no music credit: that lives on the radio page, the jukebox, Help and the ending.
func reading() -> Dictionary:
	var station := radio.station
	var st := RadioTakes.station(station)
	var on_air := String(applied.get("id", "")) if applied.get("play", "") == "track" else ""
	var row := RadioTakes.track(on_air)
	var line := ""
	match String(applied.get("why", radio.why)):
		"off":
			line = "Radio off"
		"live", "":
			line = "Live from the run"
		"new_signal":
			var fresh := String(RadioTakes.track(cut_in).get("name", ""))
			if fresh == "":
				line = "New signal. Listen in."
			elif _audio != null and _audio.tune_unheard(cut_in):
				line = "New signal: %s" % fresh
			else:
				line = "Live: %s" % fresh
		"boss":
			line = "The fight has the air"
		"finale":
			line = "The finale has the air"
		"no_signal":
			line = "No signal yet. " + _hint(station)
		"moment":
			line = "Stepping aside for the moment"
		_:
			line = String(row.get("name", ""))
	return {"station": station, "call": Radio.call_sign(station), "name": Radio.station_name(station),
		"dial": String(st.get("dial", "")), "color": String(st.get("color", "SLATE")), "line": line,
		"track": on_air, "pinned": radio.pinned and on_air != "", "off": station == Radio.OFF,
		"quiet": is_live() and game.flow.door_quiet()}
