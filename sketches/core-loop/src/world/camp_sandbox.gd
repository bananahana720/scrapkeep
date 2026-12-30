extends Node

const Palette := preload("res://src/core/palette.gd")
const Roster := preload("res://src/combat/roster.gd")
const Fleet := preload("res://src/combat/fleet.gd")
const Combat := preload("res://src/combat/combat.gd")
const Sight := preload("res://src/combat/sight.gd")
const Swarm := preload("res://src/combat/swarm.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const Lobber := preload("res://src/combat/lobber.gd")
const Miniboss := preload("res://src/combat/miniboss.gd")
const Worlds := preload("res://src/core/worlds.gd")
const PICKER := "res://src/ui/camp_enemy_picker.gd"


const CAP := 4
const HULL := 100.0
const SAND := 0.12
const YARD_RADIUS := 24.0
const FALL_DEPTH := 40.0
const SPAWN_CLEARANCE := 2.4
const KEY := "interact"
const STATION_RADIUS := 3.5
const PAD_RADIUS_M := 4.0
const RAM_PAD_SPEED_MPS := 12.0
const Elements := preload("res://src/build/elements.gd")
const ModelKit := preload("res://src/world/model_kit.gd")
const TREADLES := "res://assets/models/camp/camp_treadles.glb"
const STAMPS := ["Rim", "Water", "Lip", "Jaw", "Core", "Heat", "Frost"]
const BIOME_PADS := [
	{"id": "water_sheet_ram", "shape": "Water", "color": Palette.ARC, "cue": "ride_sheet_swell",
		"offset": Vector2(0, 8), "label": "Water   ·   Roll in fast for a burst", "result": "Speed burst"},
	{"id": "bank_carve_lip", "shape": "Lip", "color": Palette.AMBER, "cue": "ride_hop_lift",
		"offset": Vector2(0, -6), "label": "Jump   ·   Hit the brass ramp", "result": "Jump   ·   Land on the grate"},
	{"id": "verb_switch_shield", "shape": "Jaw", "color": Palette.HAZARD, "cue": "reveal_clank",
		"offset": Vector2(-12, 5), "label": "Shield   ·   Crack nearby armor", "result": "Shell closed"},
	{"id": "chemistry_dummy", "shape": "Heat", "color": Palette.HAZARD, "cue": "weapon_zap",
		"offset": Vector2(12, 5), "label": "Heat   ·   Cross the flame", "result": "Heat + frost   ·   Blast"},
]
const EXCLUDED := ["warden", "vault"]
const BASE_KINDS := ["chaser", "lobber", "miniboss"]

const WHERE := {
	"chaser": "Spillway Works, stage one. It will find you first.",
	"lobber": "Spillway Works, stage one. Posts its mail from a distance.",
	"miniboss": "Spillway Works, once a stage, on a bad day.",
	"reactor_relic": "Spillway Works, with the reactor family. Bring a Geiger counter or a good excuse.",
	"swarm_remnant": "The Dig, in the swarm family's stage. The crew log counts them by the dozen.",
	"mind_hand": "The Highdraft, with the Mind's family. It reads the log, then reads you.",
}

signal changed
signal pad_hit

var hub
var game
var ctx
var combat
var ground := YardGround.new()
var live: Array[Node3D] = []
var hull := HULL
var wrecks := 0
var clears := 0
var walking := false
var inside := false
var page_open := false
var met_override = null

var _shells: Array[Node3D] = []
var _slots := {}
var _yard_centre := Vector3.ZERO
var _entry := Vector3.ZERO
var _page: Control
var _layer: CanvasLayer
var _frozen_here := false
var _via_screens := false
var _pads := {}
var _hint_id := ""


static func attach(camp_hub) -> void:
	var sandbox := new()
	sandbox.name = "CampSandbox"
	camp_hub.root.add_child(sandbox)
	sandbox.bind(camp_hub)


func bind(camp_hub) -> void:
	hub = camp_hub
	game = hub.game
	ctx = game.ctx
	combat = ctx.spawner
	ground.floor_y = hub.socket("camp_sandbox_yard", "enemy_spawn_0").origin.y - 0.5
	_entry = hub.socket("camp_sandbox_yard", "entry").origin
	var yard: Node3D = hub.piece("camp_sandbox_yard")
	_yard_centre = yard.global_position if yard != null else Vector3(_entry.x, 0.0, _entry.z - 21.5)
	hub.walk_entered.connect(_on_walk_entered)
	hub.walk_left.connect(_on_walk_left)
	walking = hub.get("walking") == true
	var box: Transform3D = hub.socket("camp_call_box", "interact")
	hub.add_station("sandbox_call_box", box.origin, "Call box", KEY, STATION_RADIUS, open_picker)
	_build_biome_pads()
	_picker().watch(game)


func _picker() -> Variant:
	return load(PICKER)


static func kinds() -> Array:
	var out: Array = []
	for kind in BASE_KINDS:
		out.append(kind)
	for kind in Roster.ROWS:
		if kind not in out and spawnable(kind):
			out.append(kind)
	return out


static func spawnable(kind: String) -> bool:
	if kind in EXCLUDED or not Roster.has(kind):
		return false
	return kind in BASE_KINDS or Fleet.SCRIPTS.has(kind) or (Roster.row(kind).has("script") and Roster.built(kind))


static func name_of(kind: String) -> String:
	return Roster.name_of(kind)


static func line_of(kind: String) -> String:
	var job := Roster.job_of(kind)
	var line := String(Roster.row(kind).get("line", ""))
	return line if job == "" else "%s %s" % [job, line]


static func where_met(kind: String) -> String:
	if WHERE.has(kind):
		return WHERE[kind]
	var row := Roster.row(kind)
	var world := int(row.get("world", 0))
	if world >= 1 and world <= Worlds.ROWS.size():
		return "%s. The reports on it are short." % Worlds.ROWS[world - 1]["name"]
	if kind in Roster.COUNTERS:
		return "Spillway Works, in reinforcement packs, once the stage clock has run a while."
	return "Not on the manifest."


func refusal(kind: String) -> String:
	if game.flow.in_play():
		return "in_run"
	_update_inside()
	if not walking or not inside:
		return "away"
	if not spawnable(kind):
		return "unknown"
	if not kind in _met():
		return "locked"
	if live_count() >= CAP:
		return "full"
	return ""


func live_count() -> int:
	_prune()
	return live.size()


func spawn(kind: String) -> Node3D:
	if refusal(kind) != "":
		return null
	var slot := 0
	while _slots.has(slot):
		slot += 1
	var enemy := stand(kind, hub.socket("camp_sandbox_yard", "enemy_spawn_%d" % slot).origin)
	_slots[slot] = enemy
	return enemy


func stand(kind: String, at: Vector3, health := 1.0) -> Node3D:
	var enemy := _make(kind)
	ctx.root.add_child(enemy)
	enemy.global_position = ground.drop_point(at.x, at.z, SPAWN_CLEARANCE)
	var target = Sight.new(ctx.player, combat, enemy, kind)
	var spec := _spec_for(kind)
	if health != 1.0:
		spec["stage_threat"] = 1.0
	enemy.setup(target, ground, ctx.root, _is_live, health, spec)
	enemy.hit_player.connect(_on_hit.bind(kind))
	if enemy.has_signal("fired"):
		enemy.fired.connect(_on_fired.bind(enemy))
	enemy.died.connect(func(_where: Vector3, _scrap: int): _forget(enemy))
	enemy.set_meta("sandbox_slot", true)
	live.append(enemy)
	ctx.events.enemy_spawned.emit(enemy, kind)
	changed.emit()
	return enemy


func mend() -> void:
	hull = HULL
	changed.emit()


func _make(kind: String) -> Node3D:
	match kind:
		"chaser":
			return Chaser.new()
		"lobber":
			return Lobber.new()
		"miniboss":
			return Miniboss.new()
	return combat.fleet.make(kind)


func _spec_for(kind: String) -> Dictionary:
	var plating := float(combat.warden_spec(1)["plating"])
	var spec := {"rest_scale": 1.0}
	if kind == "miniboss":
		spec["plating"] = float(roundi(Combat.MINIBOSS_PLATING_SCALE * plating))
	if combat.fleet.makes(kind):
		spec["kind"] = kind
		spec["holds"] = combat.fleet.holds
		spec["fleet"] = combat.fleet
		if Fleet.PLATING_SCALE.has(kind):
			spec["plating"] = float(roundi(Fleet.PLATING_SCALE[kind] * plating))
		if kind == "swarm_remnant":
			spec["swarm"] = Swarm.new(combat.fleet)
	return spec


func _is_live() -> bool:
	return walking and inside and not page_open


func fighting() -> bool:
	return _is_live()


func clear() -> void:
	for enemy in live:
		_free(enemy)
	for shell in _shells:
		_free(shell)
	live.clear()
	_shells.clear()
	_slots.clear()
	clears += 1
	if combat != null and combat.fleet != null and combat.fleet.holds != null:
		combat.fleet.holds.clear()
	changed.emit()


func _free(node: Node) -> void:
	if not is_instance_valid(node):
		return
	node.remove_from_group("enemy")
	node.remove_from_group("enemy_shot")
	if node.has_method("set_physics_process"):
		node.set_physics_process(false)
	node.queue_free()


func _forget(enemy: Node3D) -> void:
	var at := live.find(enemy)
	if at >= 0:
		live.remove_at(at)
	for slot in _slots.keys():
		if _slots[slot] == enemy:
			_slots.erase(slot)
	changed.emit()


func _prune() -> void:
	for enemy in live.duplicate():
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or (enemy.has_method("is_dead") and enemy.is_dead()):
			_forget(enemy)
	_shells = _shells.filter(func(shell): return is_instance_valid(shell) and not shell.is_queued_for_deletion())


func _on_fired(origin: Vector3, landing: Vector3, flight: float, lobber: Node3D) -> void:
	var shell := Projectile.new()
	ctx.root.add_child(shell)
	shell.setup(ctx.player, ground, ctx.root, _is_live, origin, landing, flight, lobber)
	shell.hit_player.connect(_on_hit.bind("lobber"))
	shell.returned_landed.connect(combat._on_shell_returned)
	shell.exploded.connect(func(at: Vector3, blast: float, _hit: bool): combat.effects.ring(at, blast, Palette.HAZARD))
	_shells.append(shell)


func _on_hit(amount: float, shove: Vector3, _source: String) -> void:
	if not _is_live():
		return
	hurt(amount)
	ctx.player.crowd_control("knock", shove / get_physics_process_delta_time())


func hurt(amount: float) -> void:
	if amount <= 0.0 or hull <= 0.0:
		return
	hull = maxf(0.0, hull - amount)
	if hull <= 0.0:
		wreck()
	changed.emit()


func wreck() -> void:
	wrecks += 1
	hull = HULL
	if combat != null and combat.fleet != null and combat.fleet.holds != null:
		combat.fleet.holds.clear()
	hub.ball.reset_to(_entry + Vector3.UP * 0.5)
	changed.emit()


func _physics_process(_delta: float) -> void:
	if not walking:
		return
	var was := inside
	_update_inside()
	if was and not inside:
		_release_pads()
		clear()
		hull = HULL
	if inside and hub.ball.ball_position().y < ground.floor_y - FALL_DEPTH:
		wreck()
	if inside:
		_step_biome_pads()
	_prune()


static func biome_pad_ids() -> Array[String]:
	var ids: Array[String] = []
	for p in BIOME_PADS:
		ids.append(String(p["id"]))
	return ids


func pad_state(pad_id: String) -> Dictionary:
	var state: Dictionary = _pads.get(pad_id, {}).duplicate()
	if not state.is_empty():
		state.at = state.node.global_position
	return state


func trigger_pad(pad_id: String, element := "") -> Dictionary:
	if not _pads.has(pad_id):
		return {"ok": false, "reason": "unknown_pad"}
	if element != "" and element not in ["heat", "frost", "cold"]:
		return {"ok": false, "reason": "unknown_element"}
	var pad: Dictionary = _pads[pad_id]
	var at: Vector3 = pad.node.global_position
	var color: Color = pad.color
	var radius := PAD_RADIUS_M
	pad.hits += 1
	var detail := {"pad": pad_id, "hits": pad.hits}
	match pad_id:
		"water_sheet_ram":
			var heading: Vector3 = hub.ball.planar_velocity().normalized()
			hub.ball.add_velocity(heading * 6.0)
			detail.wet = true
			for target in live:
				if _in_reach(target, at, radius):
					target.soak(3.0)
		"bank_carve_lip":
			hub.ball.add_velocity(Vector3.UP * 9.0)
			detail.vault = true
		"verb_switch_shield":
			var exposed: bool = pad.shield == "plated"
			pad.shield = "exposed" if exposed else "plated"
			detail.shield = pad.shield
			if exposed:
				for target in live:
					if _in_reach(target, at, radius) and target.has_method("strip_plate"):
						target.strip_plate()
			pad.node.get_node("Core").visible = exposed
			for side in [-1, 1]:
				var jaw: Node3D = pad.node.get_node("Jaw%d" % side)
				jaw.position.x = float(side) * 0.85 if exposed else 0.0
		"chemistry_dummy":
			var held := String(pad.element)
			var applied: String = element if element != "" else ("frost" if held == "heat" else "heat")
			var charge := "frost" if applied == "cold" else applied
			var row := Elements.fuse(held, charge) if held != "" else {}
			pad.element = charge if row.is_empty() else ""
			pad.last_fusion = "" if row.is_empty() else held + "+" + applied
			pad.reaction = row.get("behaviour", "")
			detail.element = applied
			detail.fusion = pad.last_fusion
			var hot: bool = pad.element == "heat"
			pad.node.get_node("Frost").visible = hot
			pad.node.get_node("Heat").visible = not hot
			if not row.is_empty():
				radius = float(row.radius)
				color = Palette.ICE
				for target in live.duplicate():
					if _in_reach(target, at, radius):
						target.take_damage(float(row.damage))
	combat.effects.ring(at + Vector3.UP * 0.2, radius, color)
	game.audio().play_at(pad.cue, at)
	pad_hit.emit()
	changed.emit()
	return detail


func _in_reach(target: Node3D, at: Vector3, radius: float) -> bool:
	if not is_instance_valid(target) or target.is_dead():
		return false
	var d := target.global_position - at
	return absf(d.y) <= radius and d.x * d.x + d.z * d.z <= radius * radius


func _build_biome_pads() -> void:
	var yard: Node3D = hub.piece("camp_sandbox_yard")
	for spec in BIOME_PADS:
		var pad: Dictionary = spec.duplicate()
		var holder := ModelKit.part(TREADLES, STAMPS, "Rim", yard)
		holder.name = "Pad_" + pad.id
		holder.position = Vector3(pad.offset.x, SAND + 0.02, pad.offset.y)
		pad.node = holder
		pad.hits = 0
		pad.pressed = false
		if pad.shape == "Jaw":
			for side in [-1, 1]:
				var jaw := ModelKit.part(TREADLES, STAMPS, "Jaw", holder)
				jaw.name = "Jaw%d" % side
				jaw.rotation.y = PI if side < 0 else 0.0
			ModelKit.part(TREADLES, STAMPS, "Core", holder).visible = false
			pad.shield = "plated"
		else:
			ModelKit.part(TREADLES, STAMPS, pad.shape, holder)
			if pad.shape == "Heat":
				ModelKit.part(TREADLES, STAMPS, "Frost", holder).visible = false
				pad.element = ""
		_pads[pad.id] = pad


func _step_biome_pads() -> void:
	var ball: Vector3 = hub.ball.shown_position()
	var look: Vector3 = game.camera.aim_forward()
	var nearest := ""
	var best := 15.0
	for id in _pads:
		var pad: Dictionary = _pads[id]
		var d: Vector3 = pad.node.global_position - ball
		var distance := Vector2(d.x, d.z).length()
		if distance > PAD_RADIUS_M + 0.65:
			pad.pressed = false
		elif not pad.pressed and distance <= PAD_RADIUS_M and d.y <= 0.0 and d.y >= -2.0:
			if id != "water_sheet_ram" or hub.ball.planar_velocity().length() >= RAM_PAD_SPEED_MPS:
				pad.pressed = true
				trigger_pad(id)
		var hold := 1.5 if _hint_id == id else 0.0
		var ahead := d.x * look.x + d.z * look.z
		if distance - hold < best and (distance <= PAD_RADIUS_M or ahead + hold > distance * 0.68):
			best = distance - hold
			nearest = id
	_hint_id = nearest
	_show_lesson(_pads.get(nearest, {}))


func _show_lesson(pad: Dictionary) -> void:
	if game.screens == null:
		return
	var line := String(pad.get("label", ""))
	if pad.get("element") == "heat":
		line = "Heat   ·   Roll back for a frost blast"
	elif pad.get("shield") == "exposed":
		line = "Shell open   ·   Return to reset"
	elif pad.get("pressed", false):
		line = pad.result
	game.screens.camp_page().practice_hint(line)


func _release_pads() -> void:
	for pad in _pads.values():
		pad.pressed = false
	_hint_id = ""
	_show_lesson({})


func _update_inside() -> void:
	var ball: Vector3 = hub.ball.ball_position()
	inside = Vector2(ball.x - _yard_centre.x, ball.z - _yard_centre.z).length() <= YARD_RADIUS


func _on_walk_entered() -> void:
	walking = true
	hull = HULL
	_update_inside()


func _on_walk_left() -> void:
	_release_pads()
	walking = false
	inside = false
	_close_page()
	clear()
	hull = HULL


func _met() -> Array:
	return met_override if met_override != null else _picker().met_of(game)


func open_picker() -> void:
	if page_open or not walking:
		return
	_page = _picker().new()
	_page.kind_chosen.connect(_on_chosen)
	_page.clear_chosen.connect(func():
		clear()
		_refresh())
	_page.closed.connect(_on_page_closed)
	_refresh()
	_via_screens = game.screens != null and game.screens.has_method("open_walk_page")
	if _via_screens:
		game.screens.open_walk_page(_page, _close_page)
		if _page.get_parent() == null:
			_page.free()
			_page = null
			return
		page_open = true
	else:
		page_open = true
		_layer = CanvasLayer.new()
		_layer.layer = 40
		var centre := CenterContainer.new()
		centre.set_anchors_preset(Control.PRESET_FULL_RECT)
		centre.add_child(_page)
		_layer.add_child(centre)
		game.add_child(_layer)
		ctx.player.set_frozen(true)
		_frozen_here = true
	_page.focus_first()


func _on_page_closed() -> void:
	if _via_screens and game.screens.walk_page() == _page:
		game.screens.close_walk_page()
	else:
		_close_page()


func _on_chosen(kind: String) -> void:
	spawn(kind)
	_refresh()


func _refresh() -> void:
	if is_instance_valid(_page):
		_page.refresh(_met(), live_count(), CAP)


func _close_page() -> void:
	page_open = false
	if _frozen_here:
		ctx.player.set_frozen(false)
		_frozen_here = false
	if is_instance_valid(_layer):
		_layer.queue_free()
	_layer = null
	if is_instance_valid(_page):
		_page.queue_free()
	_page = null


class YardGround extends RefCounted:
	var floor_y := 0.0

	func height_at(_point: Vector3) -> float:
		return floor_y

	func height(_x: float, _z: float) -> float:
		return floor_y

	func drop_point(x: float, z: float, clearance := 1.8) -> Vector3:
		return Vector3(x, floor_y + clearance, z)
