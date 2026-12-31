extends Node

const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const ActiveFx := preload("res://src/combat/actives/active_fx.gd")
const ActiveOffers := preload("res://src/combat/actives/active_offers.gd")
const Consumables := preload("res://src/build/consumables.gd")
const ItemGen := preload("res://src/build/item_gen.gd")
const Palette := preload("res://src/core/palette.gd")
const WorldPrompt := preload("res://src/ui/world_prompt.gd")

const REFUSE_NONE := "empty"
const REFUSE_COOLING := "cooling"
const REFUSE_JAMMED := "jammed"
const PICKUP := 2.5
const REARM := 4.0

var ctx
var combat
var active_id := ""
var charges := 0
var progress := 0.0
var bonus := 0
var fires := 0
var echo_fires := 0
var _locked := 0.0
var winding := 0.0
var _granted := false
var _kinds := {}
var dropped: Array = []
var _saved := {}


func setup(context, owner_combat) -> void:
	ctx = context
	combat = owner_combat
	for id in ActiveDefs.ROWS:
		var kind = ActiveDefs.ROWS[id]["kind"].new()
		kind.setup(ctx, combat)
		_kinds[id] = kind
	ctx.events.run_started.connect(func(_class_id: String): reset())
	ctx.events.enemy_killed.connect(_on_killed)
	ctx.events.stage_content_cleared.connect(func(reason: String):
		_cancel_windup()
		_clear_flight()
		_clear_dropped()
		_attempt(reason == "arena_retry"))
	ctx.events.stage_entered.connect(func(_stage: int, retry: bool):
		_clear_dropped()
		_attempt(retry))
	ctx.events.player_died.connect(_clear_flight)


func enabled() -> bool:
	return ctx != null and ctx.tuning != null and ctx.tuning.option("actives") == "on"


func ready() -> bool:
	return enabled() and active_id != "" and charges > 0 and not locked() and winding <= 0.0


func reset() -> void:
	active_id = ""
	charges = 0
	progress = 0.0
	bonus = 0
	fires = 0
	echo_fires = 0
	_locked = 0.0
	winding = 0.0
	_granted = false
	_saved = {}
	_clear_flight()
	_clear_dropped()


func rack(id: String, fill := true) -> bool:
	if _row(id).is_empty():
		return false
	_cancel_windup()
	active_id = id
	charges = int(_row(id)["max_charges"]) if fill else 0
	progress = 0.0
	return true


func take(id: String, at: Vector3) -> bool:
	var new_id := ActiveOffers.active_of(id) if ActiveOffers.is_offer(id) else id
	if new_id == active_id or _row(new_id).is_empty():
		return false
	_cancel_windup()
	var old := {"id": active_id, "charges": charges, "progress": progress}
	rack(new_id)
	_granted = true
	if old["id"] != "":
		_drop(old, at)
	return true


func rows() -> Dictionary:
	return ActiveDefs.ROWS


func kinds() -> Dictionary:
	return _kinds


func held() -> Array:
	var out: Array = [active_id] if active_id != "" else []
	for entry in dropped:
		out.append(entry["id"])
	return out


func now() -> Dictionary:
	return {"id": active_id, "charges": charges + (1 if winding > 0.0 else 0), "progress": progress, "bonus": bonus, "granted": _granted}


func _attempt(retry: bool) -> void:
	if not retry:
		_saved = now()
		return
	if _saved.is_empty():
		return
	_cancel_windup()
	_take_back(_saved)


# What a save says was held; anything that does not read as a held tool changes nothing.
func take_up(left: Variant) -> void:
	if not left is Dictionary or not left.get("id") is String:
		return
	if left.id != "" and not _kinds.has(left.id):
		return
	for key in ["charges", "progress", "bonus"]:
		if typeof(left.get(key, 0)) not in [TYPE_INT, TYPE_FLOAT]:
			return
	_take_back(left)


func _take_back(left: Dictionary) -> void:
	active_id = String(left["id"])
	charges = int(left.get("charges", 0))
	progress = float(left.get("progress", 0.0))
	bonus = int(left.get("bonus", 0))
	_granted = bool(left.get("granted", false))


func row_of(id: String) -> Dictionary:
	return _row(id)


func lock(seconds: float) -> void:
	_locked = maxf(_locked, seconds)
	_cancel_windup()


func _cancel_windup() -> void:
	if winding > 0.0:
		winding = 0.0
		charges = mini(charges + 1, int(_row(active_id)["max_charges"]))
		if _kinds[active_id].has_method("cancel"):
			_kinds[active_id].cancel()


func locked() -> bool:
	return _locked > 0.0


func lock_remaining() -> float:
	return maxf(0.0, _locked)


func _physics_process(delta: float) -> void:
	if not enabled() or ctx.flow == null or not ctx.flow.in_play() or ctx.run.class_def == null:
		return
	if not _granted:
		_granted = true
		if active_id == "":
			rack(ActiveDefs.STARTER, false)
	_locked = maxf(0.0, _locked - delta)
	if active_id != "":
		var rate: float = ctx.tuning.mod("active_recharge") if ctx.tuning != null else 1.0
		_recharge(delta * rate / float(_row(active_id)["recharge"]))
	for id in _kinds:
		_kinds[id].step(delta)
	_step_dropped(delta)
	if winding > 0.0:
		winding -= delta
		if winding <= 0.0:
			winding = 0.0
			_release()
	elif ctx.player.intent.active_pressed:
		press()


func press() -> String:
	var reason := ""
	if active_id == "":
		reason = REFUSE_NONE
	elif winding > 0.0:
		reason = REFUSE_COOLING
	elif locked():
		reason = REFUSE_JAMMED
	elif charges < 1:
		reason = REFUSE_COOLING
	if reason != "":
		ctx.events.verb_failed.emit("active", reason, ctx.player.ball_position())
		return reason
	var row := _row(active_id)
	charges -= 1
	if float(row["windup"]) > 0.0:
		winding = float(row["windup"])
		if _kinds[active_id].has_method("begin"):
			_kinds[active_id].begin(self, row)
		return ""
	_release()
	return ""


func _release() -> void:
	var row := _row(active_id)
	# Its own kills add to `bonus` while it goes off. A second blast grows by them; the count told below is what was saved before.
	var carried := bonus
	var count: int = _kinds[active_id].fire(self, row, carried)
	if ctx.build != null and ctx.build.has_method("maker_fires_twice") and ctx.build.maker_fires_twice():
		count += int(_kinds[active_id].fire(self, row, bonus))
	if ctx.run != null and Consumables.consume_overload_fuse(ctx.run):
		echo_fires += 1
		if _kinds[active_id].has_method("fire_echo"):
			count += int(_kinds[active_id].fire_echo(self, row, bonus, Consumables.OVERLOAD_ECHO_MULT))
		else:
			count += Consumables.echo_active_fallback(ctx, combat, active_id, Consumables.OVERLOAD_ECHO_MULT)
	if carried > 0: ctx.events.overflow_cashed.emit(active_id, carried)
	bonus = 0
	fires += 1
	ctx.events.active_fired.emit(active_id, ctx.player.ball_position(), count)


func recharge(amount: float) -> void:
	_recharge(amount)


func _recharge(amount: float) -> void:
	var cap := int(_row(active_id)["max_charges"])
	if charges >= cap:
		progress = 0.0
		return
	progress += amount
	while progress >= 1.0 and charges < cap:
		charges += 1
		progress -= 1.0
	if charges >= cap:
		progress = 0.0


func _on_killed(_kind: String, _at: Vector3, _scrap: int) -> void:
	if not enabled() or active_id == "" or not ctx.flow.in_play():
		return
	var row := _row(active_id)
	_recharge(float(row["kill_charge"]))
	var meter = ctx.player.abilities.meter if ctx.player != null and ctx.player.abilities != null else null
	if meter != null and meter.full():
		bonus = mini(bonus + 1, int(row["bonus_cap"]))


func _row(id: String) -> Dictionary:
	return ActiveDefs.row(id)


func _drop(record: Dictionary, at: Vector3) -> void:
	var entry := record.duplicate()
	entry["at"] = at
	entry["armed"] = false
	entry["node"] = _drop_node(entry["id"], at)
	dropped.append(entry)


func _step_dropped(delta: float) -> void:
	if dropped.is_empty() or ctx.player == null:
		return
	var ball: Vector3 = ctx.player.ball_position()
	for entry in dropped.duplicate():
		if is_instance_valid(entry["node"]):
			entry["node"].rotate_y(delta * 1.8)
		var gap := ball.distance_to(entry["at"])
		if not entry["armed"]:
			entry["armed"] = gap >= REARM
		elif gap <= PICKUP:
			_pick_up(entry, ball)
			return


func _pick_up(entry: Dictionary, ball: Vector3) -> void:
	dropped.erase(entry)
	if is_instance_valid(entry["node"]):
		entry["node"].queue_free()
	_cancel_windup()
	var old := {"id": active_id, "charges": charges, "progress": progress}
	active_id = entry["id"]
	charges = int(entry["charges"])
	progress = float(entry["progress"])
	if old["id"] != "":
		_drop(old, ball)


func _clear_dropped() -> void:
	for entry in dropped:
		if is_instance_valid(entry["node"]):
			entry["node"].queue_free()
	dropped.clear()


static func reset_for_tests() -> void:
	pass


static func build_drop_pod_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hull := Color(0.62, 0.64, 0.66)
	var core := Color(1.0, 1.0, 1.0)
	var cap := Color(0.45, 0.46, 0.48)
	var sides := 6
	var levels := [
		[-0.68, 0.16, cap],
		[-0.48, 0.42, hull],
		[-0.18, 0.54, core],
		[0.18, 0.54, core],
		[0.48, 0.42, hull],
		[0.68, 0.16, cap],
	]
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		for k in levels.size() - 1:
			var l0: Array = levels[k]
			var l1: Array = levels[k + 1]
			var p00 := d0 * float(l0[1]) + Vector3(0.0, float(l0[0]), 0.0)
			var p01 := d1 * float(l0[1]) + Vector3(0.0, float(l0[0]), 0.0)
			var p10 := d0 * float(l1[1]) + Vector3(0.0, float(l1[0]), 0.0)
			var p11 := d1 * float(l1[1]) + Vector3(0.0, float(l1[0]), 0.0)
			var c: Color = l1[2]
			st.set_color(c); st.add_vertex(p00)
			st.set_color(c); st.add_vertex(p01)
			st.set_color(c); st.add_vertex(p11)
			st.set_color(c); st.add_vertex(p00)
			st.set_color(c); st.add_vertex(p11)
			st.set_color(c); st.add_vertex(p10)
		st.set_color(cap); st.add_vertex(Vector3(0.0, 0.72, 0.0))
		st.set_color(cap); st.add_vertex(d1 * 0.16 + Vector3(0.0, 0.68, 0.0))
		st.set_color(cap); st.add_vertex(d0 * 0.16 + Vector3(0.0, 0.68, 0.0))
		st.set_color(cap); st.add_vertex(Vector3(0.0, -0.72, 0.0))
		st.set_color(cap); st.add_vertex(d0 * 0.16 + Vector3(0.0, -0.68, 0.0))
		st.set_color(cap); st.add_vertex(d1 * 0.16 + Vector3(0.0, -0.68, 0.0))
	st.generate_normals()
	return st.commit()


func _drop_node(id: String, at: Vector3) -> Node3D:
	if combat == null or not combat.is_inside_tree():
		return null
	var row := _row(id)
	var tint: Color = ItemGen.RARITY.get(ItemGen.resolve_rarity(String(row.get("rarity", "rare"))), ItemGen.RARITY["rare"])["color"]
	var node := Node3D.new()
	node.name = "DroppedActive"
	node.set_meta("active_id", id)
	combat.add_child(node)
	node.global_position = at + Vector3.UP * 1.2
	var pod := MeshInstance3D.new()
	pod.name = "ActiveModulePod"
	pod.mesh = build_drop_pod_mesh()
	pod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var old_works := id in ["glass_lance", "lift_pulse"]
	pod.material_override = ActiveFx.hardware_material(tint, 0.45, old_works)
	node.add_child(pod)
	var label := WorldPrompt.new()
	label.name = "Prompt"
	label.set_equipment(ActiveOffers.offer_id(id))
	label.set_parts(row.name, "Roll over to swap", ActiveOffers.ICON)
	label.attach(node, Vector3(0.0, 1.4, 0.0), 30.0)
	node.add_child(label)
	return node


func _clear_flight() -> void:
	winding = 0.0
	for id in _kinds:
		_kinds[id].clear()


func slot_record() -> Dictionary:
	if not enabled() or active_id == "":
		return {}
	var row := _row(active_id)
	var cap := int(row["max_charges"])
	var state := "unavailable" if locked() else ("active" if winding > 0.0 else ("ready" if charges > 0 else "cooling"))
	return {"id": "active_" + active_id, "icon": "cat_damage", "key": "key_f", "group": "chip",
		"cooldown_frac": 0.0 if charges >= cap else clampf(1.0 - progress, 0.0, 1.0),
		"charge_frac": 0.0 if charges >= cap else clampf(progress, 0.0, 1.0),
		"charges": charges, "max_charges": cap, "state": state, "gauge": 0.0, "bonus": bonus,
		"pool": "active", "refill": "contact"}
