extends Node3D

const Augments := preload("res://src/movement/augments.gd")
const Palette := preload("res://src/core/palette.gd")
const LoopTally := preload("res://src/core/loop_tally.gd")
const Parts := preload("res://src/build/parts.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")


const VERBS := ["DUNK", "CHAIN", "BOWL"]
const CALL_WINDOW_S := 4.0
const CYCLE_S := 0.5
const AIM_DOT := 0.8
const CHAIN_COMBO := 4
const CAUSE_S := 0.4
const STAMP_UP_M := 7.0
const SUB_DROP_M := 1.45
const URGENT_WINDOW_S := 1.2
const STAMP_INK := Color(0.97, 0.95, 0.9)

var ctx
var state := ""
var called := ""
var verdict := ""
var window_left := 0.0
var held_s := 0.0
var _clock := 0.0
var _causes := {}
var _stamp: Label3D
var _sub: Label3D
var _warden: Node3D

signal changed(state: String, call: String)


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "CalledShot"
	ctx.events.warden_engaged.connect(_on_engaged)
	ctx.events.stage_entered.connect(func(_stage: int, _retry: bool): clear())
	ctx.events.enemy_struck.connect(_on_struck)
	ctx.events.line_state_changed.connect(_on_line_state)
	ctx.player.dunk.spent.connect(func(_record: Dictionary, enemy: Node3D): _note(enemy, "DUNK"))
	if ctx.spawner != null and ctx.spawner.has_signal("flung"):
		ctx.spawner.flung.connect(func(enemy: Node3D): _note(enemy, "BOWL"))
	set_physics_process(false)


func enabled() -> bool:
	return ctx != null and ctx.player != null and ctx.player.tuning.option("called_shot") == "on"


func clear() -> void:
	set_physics_process(false)
	state = ""
	called = ""
	verdict = ""
	window_left = 0.0
	held_s = 0.0
	_causes.clear()
	_warden = null
	if _stamp != null:
		_stamp.queue_free()
	_stamp = null
	if _sub != null:
		_sub.queue_free()
	_sub = null


static func showing(seconds: float) -> String:
	if seconds < CYCLE_S:
		return ""
	return VERBS[int(floor(seconds / CYCLE_S) - 1.0) % VERBS.size()]


func high_impact_met() -> bool:
	return verdict == "met"


func gate_rarities() -> Array:
	settle()
	var stage: int = int(ctx.run.stage) if ctx != null and ctx.run != null else 1
	var bonus: int = ctx.run.gate_tier_bonus() if ctx != null and ctx.run != null else 0
	var rarities: Array = Parts.gate_rarities(bonus, stage)
	if verdict != "met":
		return rarities
	if bonus >= 1 or stage >= Parts.WORLD_ESCALATION_STAGE_W2:
		return ["rare", "relic"]
	var lifted: Array = rarities.filter(func(r): return r != "common")
	return lifted if not lifted.is_empty() else ["rare"]


func settle() -> void:
	if state != "called" or verdict != "":
		return
	var at := float(_causes.get(called, -INF))
	verdict = "met" if _clock - at <= CAUSE_S else "missed"
	state = "settled"
	var where: Vector3 = _stamp.global_position if _stamp != null else ctx.player.ball_position()
	if verdict == "missed":
		ctx.run.lose_core()
		ctx.events.world_fact.emit("call_missed", where)
		_crack_stamp()
	else:
		ctx.events.world_fact.emit("call_met", where)
		_slam_stamp()
	changed.emit(state, called)


func _on_engaged(_stage: int) -> void:
	if not enabled() or state != "":
		return
	_warden = ctx.flow.warden
	if not is_instance_valid(_warden) or (_warden.has_method("takes_calls") and not _warden.takes_calls()):
		return
	state = "window"
	set_physics_process(true)
	window_left = CALL_WINDOW_S
	held_s = 0.0
	ctx.events.world_fact.emit("call_window", _warden.global_position)
	changed.emit(state, called)


func _physics_process(delta: float) -> void:
	_clock += delta
	if state == "window":
		_step_window(delta)
	_follow()
	if state != "window" and state != "called":
		set_physics_process(false)


func _step_window(delta: float) -> void:
	window_left -= delta
	held_s = held_s + delta if _line_free() and _aiming() else 0.0
	if window_left <= 0.0:
		state = "closed"
		_show("", false)
		changed.emit(state, called)
		return
	_show(showing(held_s), false)


func can_call() -> bool:
	return state == "window" and showing(held_s) != "" and _line_free() and _aiming()


func call_shot() -> bool:
	if not can_call():
		return false
	_release()
	return true


func _release() -> void:
	called = showing(held_s)
	state = "called"
	LoopTally.note(ctx.run, "called_shot")
	_show(called, true)
	ctx.events.world_fact.emit("shot_called", _stamp.global_position)
	changed.emit(state, called)


func _line_free() -> bool:
	var kit = ctx.player.kit
	return not kit.hooked and kit.line_state == Augments.LINE_IDLE


func _aiming() -> bool:
	if not is_instance_valid(_warden) or ctx.camera == null:
		return is_instance_valid(_warden)
	var to: Vector3 = _warden.global_position - ctx.aim_origin()
	var look: Vector3 = ctx.aim_forward()
	var to_flat := Vector2(to.x, to.z)
	var look_flat := Vector2(look.x, look.z)
	return to_flat.length() > 0.01 and look_flat.length() > 0.01 and to_flat.normalized().dot(look_flat.normalized()) >= AIM_DOT


func _on_struck(enemy: Node3D, kind: String, _force: float) -> void:
	if state != "called" or enemy != _warden:
		return
	if kind == "ram" and int(ctx.player.state.tier) >= SpeedTier.BLAZING:
		_note(enemy, "BOWL")


func stamp_text() -> String:
	return _stamp.text if _stamp != null and _stamp.visible else ""


func sub_text() -> String:
	return _sub.text if _sub != null and _sub.visible else ""


func sub_color() -> Color:
	return _sub.modulate if _sub != null and _sub.visible else Color.TRANSPARENT


func preview_call(verb: String, inked: bool) -> void:
	_show(verb, inked)


func stamp_met() -> void:
	_slam_stamp()


func _on_line_state(id: String, target: Node3D, _at: Vector3, cause: String) -> void:
	if state == "called" and id == "chain_end" and cause == "paid" and ctx.player.chain.last_paid_combo() >= CHAIN_COMBO:
		_note(target, "CHAIN")


func _note(enemy: Node3D, verb: String) -> void:
	if state == "called" and enemy == _warden:
		_causes[verb] = _clock


func _stake_words() -> String:
	var stage: int = int(ctx.run.stage) if ctx != null and ctx.run != null else 1
	var bonus: int = ctx.run.gate_tier_bonus() if ctx != null and ctx.run != null else 0
	return "RARE+RELIC" if (bonus >= 1 or stage >= Parts.WORLD_ESCALATION_STAGE_W2) else "RARE+"


func _show(verb: String, inked: bool) -> void:
	if verb == "":
		if _stamp != null:
			_stamp.visible = false
		if _sub != null:
			_sub.visible = false
		return
	if _stamp == null:
		_stamp = Label3D.new()
		_stamp.name = "CalledStamp"
		_stamp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_stamp.shaded = false
		_stamp.no_depth_test = true
		_stamp.font_size = 128
		_stamp.outline_size = 36
		_stamp.pixel_size = 0.012
		_stamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_stamp)
		_follow()
	if _sub == null:
		_sub = Label3D.new()
		_sub.name = "CalledSub"
		_sub.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_sub.shaded = false
		_sub.no_depth_test = true
		_sub.font_size = 44
		_sub.outline_size = 14
		_sub.pixel_size = 0.0085
		_sub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_sub)
		_follow()
	_stamp.visible = true
	_stamp.text = verb
	_stamp.modulate = Palette.BRASS if inked else Color(1.0, 1.0, 1.0, 0.0)
	_stamp.outline_modulate = Color(0.08, 0.08, 0.08, 1.0) if inked else Color(1.0, 1.0, 1.0, 0.9)
	_sub.visible = true
	var stake := _stake_words()
	if inked:
		_sub.text = "LOCKED · %s" % stake
		_sub.modulate = Palette.BRASS
	else:
		var urgent := window_left <= URGENT_WINDOW_S
		_sub.text = "%s · Interact to call · Risk 1 core · %.1fs" % [stake, maxf(window_left, 0.0)]
		_sub.modulate = Palette.RUST if urgent else STAMP_INK
	_sub.outline_modulate = Color(0.06, 0.05, 0.05, 0.96)


func _follow() -> void:
	if _stamp != null and is_instance_valid(_warden):
		_stamp.global_position = _warden.global_position + Vector3.UP * STAMP_UP_M
	if _sub != null and is_instance_valid(_warden):
		_sub.global_position = _warden.global_position + Vector3.UP * (STAMP_UP_M - SUB_DROP_M)


func _slam_stamp() -> void:
	if _stamp == null:
		return
	_stamp.text = "CALLED"
	_stamp.modulate = Palette.SODIUM
	_stamp.scale = Vector3.ONE * 1.75
	create_tween().tween_property(_stamp, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _sub != null:
		_sub.visible = true
		_sub.text = "CALL MET · %s" % _stake_words()
		_sub.modulate = Palette.SODIUM


func _crack_stamp() -> void:
	if _stamp == null:
		return
	var tween := create_tween()
	tween.tween_property(_stamp, "rotation:z", 0.5, 0.25)
	tween.parallel().tween_property(_stamp, "global_position:y", _stamp.global_position.y - 6.0, 0.6)
	tween.tween_callback(func(): if _stamp != null: _stamp.visible = false)
	if _sub != null:
		_sub.visible = true
		_sub.text = "MISSED"
		_sub.modulate = Palette.RUST
		var st := create_tween()
		st.tween_property(_sub, "global_position:y", _sub.global_position.y - 6.0, 0.6)
		st.tween_callback(func(): if _sub != null: _sub.visible = false)
