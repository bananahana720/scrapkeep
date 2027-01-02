extends RefCounted

const AbilityState := preload("res://src/core/ability_state.gd")
const Bindings := preload("res://src/core/bindings.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Icons := preload("res://src/ui/icons.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const KitArt := preload("res://src/ui/kit_art.gd")
const ClassKit := preload("res://src/ui/class_kit.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const Augments := preload("res://src/movement/augments.gd")
const AugmentKit := preload("res://src/movement/augment_kit.gd")
const Sidestep := preload("res://src/movement/sidestep.gd")


const FIELDS := ["id", "icon", "key", "cooldown_frac", "charges", "max_charges", "state"]
const STATES := ["ready", "cooling", "active", "unavailable"]

var _warned := false
var _rack_id := ""
var _rack_mark: Texture2D
var _path: Array[String] = []
var _fitted: Array[Dictionary] = []


func slots(game, arriving: Texture2D = null) -> Array:
	var abilities = game.player.get("abilities") if game.player != null else null
	if abilities == null or not abilities.has_method("slots"):
		return []
	var by_slot := {}
	var rest := []
	for record in abilities.slots():
		var entry := normalized(record, game.run.class_def)
		if entry.has("slot"):
			by_slot[entry["slot"]] = entry
		else:
			rest.append(entry)
	var tree = game.player.get("tree")
	if tree is UpgradeTree:
		_fit_marks(tree, by_slot, arriving)
	var kit = game.player.get("kit")
	# A standing line makes this tool the winch, with the winch's picture and key. Otherwise it is the slam.
	if by_slot.has(AbilityState.SMASH) and kit != null:
		if kit.hooked:
			by_slot[AbilityState.SMASH]["shape"] = "reel"
		else:
			by_slot[AbilityState.SMASH]["key"] = slam_key(game)
	if by_slot.has(AbilityState.SMASH) and kit != null and kit.hooked and not kit.on_body:
		by_slot[AbilityState.SMASH]["hold"] = 1.0 if kit.winching else 0.0
	var out := []
	for name in AbilityState.BAR + AbilityState.CHIPS:
		if by_slot.has(name):
			out.append(by_slot[name])
	var step := _sidestep(kit)
	if not step.is_empty():
		out.append(step)
	out.append_array(rest)
	var rack = game.combat.get("actives") if game.get("combat") != null else null
	if rack != null:
		var record: Dictionary = rack.slot_record()
		if not record.is_empty():
			record["key"] = Glyphs.of("active")
			if _rack_id != record.id:
				_rack_id = record.id
				_rack_mark = EquipmentMarks.for_id("active:" + _rack_id.trim_prefix("active_"))
			if _rack_mark != null:
				record["gear_mark"] = _rack_mark
			out.append(record)
	if valid(out):
		return out
	if not _warned:
		_warned = true
		push_warning("ability_slots: the published slots are malformed; the bar stays empty")
	return []


static func _sidestep(kit: AugmentKit) -> Dictionary:
	if kit == null or not kit.on(Augments.SIDESTEP):
		return {}
	var left := clampf(kit.aside.wait / Sidestep.WAIT_S, 0.0, 1.0)
	return {"id": Augments.SIDESTEP, "icon": Bindings.icon("boost"), "group": "chip", "gauge": 0.0, "refill": "time", "pool": Augments.SIDESTEP,
		"key": Glyphs.of("harpoon" if ChallengeDials.f("kit.own_right_click") > 0.0 else "boost"), "charges": 0 if left > 0.0 else 1, "max_charges": 1,
		"cooldown_frac": 1.0 - left if left > 0.0 else 0.0, "state": "active" if kit.aside.left > 0.0 else "cooling" if left > 0.0 else "ready"}


# The bound key that slams as things stand, as Glyphs writes it: the one source for whoever shows the slam.
# "" while a press would not slam: on the ground, on a held line, on a mount, on a ride, or with Ctrl held since
# the ground.
static func slam_key(game) -> String:
	var player = game.player
	var kit = player.kit
	var slams: bool = not player.state.grounded and not player.slam_key_busy() and kit.on(Augments.SLAM) and not player.in_set_piece() \
		and not ride_holds_slam(game)
	return Glyphs.of("haul") if slams else ""


# Ctrl does nothing while a ride carries the ball: the one place that says so, for the row and the sign.
static func ride_holds_slam(game) -> bool:
	var world = game.get("world")
	return is_instance_valid(world) and world.carries_ball()


# The picture a tool has in the display: the one source for whoever else shows it.
static func sign_of(entry: Dictionary) -> Texture2D:
	return Icons.shape(entry.get("shape", Icons.glyph_of(entry["icon"])))


# The same for the tool in one of the player's slots, met or not.
static func sign_in(game, slot: String) -> Texture2D:
	for record in game.player.abilities.slots():
		if record["slot"] == slot:
			return sign_of(normalized(record, game.run.class_def))
	return null


static func normalized(record: Dictionary, def) -> Dictionary:
	var out := record.duplicate()
	var icon := String(out.get("icon", ""))
	if not (Icons.has(icon) or Icons.EXTRA.has(icon)):
		out["icon"] = ClassKit.fallback_icon(def, out.get("slot", ""), "weapon")
	var number := int(out.get("number", 0))
	if number >= 1 and number <= Bindings.SELECT_ACTIONS.size():
		out["key"] = Glyphs.of_action(Bindings.SELECT_ACTIONS[number - 1], "key_%d" % number)
	else:
		var raw_key := String(out.get("key", ""))
		for verb in Bindings.VERBS:
			if Bindings.label(verb) == raw_key:
				out["key"] = Glyphs.of(verb)
				break
	var key := String(out.get("key", ""))
	if not (key.begins_with("key_") or key.begins_with("pad_")):
		out["key"] = "key_" + key.to_lower()
	out["gauge"] = float(out.get("gauge", 0.0))
	if out.has("charge_frac"):
		out["charge_frac"] = clampf(float(out["charge_frac"]), 0.0, 1.0)
	return out


# Cache the small atlas tiles per loadout. Continue, retry and a live pick all
# resolve the same path, and a replaced mark stays put until its successor lands.
func _fit_marks(tree: UpgradeTree, by_slot: Dictionary, arriving: Texture2D) -> void:
	var path := tree.path()
	if path != _path:
		_path = path
		_fitted.clear()
		for id in path:
			var node := UpgradeTree.node(tree.class_id, id, tree.world_one)
			if node.is_empty():
				node = UpgradeTree.node(tree.class_id, id, not tree.world_one)
			var art := KitArt.for_node(id)
			if not node.is_empty() and not art.is_empty():
				_fitted.append({"id": id, "slot": node.key, "mark": art.mark})
	for choice in _fitted:
		if by_slot.has(choice.slot) and (arriving == null or choice.id != _path.back()):
			by_slot[choice.slot]["kit_mark"] = choice.mark


static func ultimate_of(game) -> Dictionary:
	var empty := {"id": "", "icon": "", "key": Glyphs.of("ultimate"), "fill": 0.0, "state": "charging", "works": false, "left": 0.0}
	var player = game.get("player") if game != null else null
	var abilities = player.get("abilities") if player != null else null
	if abilities == null or not abilities.has_method("ultimate"):
		return empty
	var record: Dictionary = abilities.ultimate()
	var out := empty.duplicate()
	out.merge(record, true)
	out["fill"] = clampf(float(out.get("fill", 0.0)), 0.0, 1.0)
	out["key"] = Glyphs.of("ultimate")
	var combat = game.get("combat")
	var piece = combat.get("ultimate") if combat != null else null
	out["left"] = 1.0 - piece.progress() if piece != null and out["state"] == "active" else 0.0
	return out


# The big one as a tool of the row: its rim fills like any other until it is ready.
static func ultimate_slot(game) -> Dictionary:
	var ult := ultimate_of(game)
	var state := {"ready": "ready", "active": "active"}.get(ult["state"], "cooling") as String
	var out := slot("ultimate", ult["icon"], ult["key"], 1.0 - float(ult["fill"]), 1 if state == "ready" else 0, 1, state)
	out.merge({"slot": "ultimate", "group": "chip", "refill": "time", "shape": "star"})
	if state == "active":
		out["runs"] = float(ult["left"])
	# Charged, but a press would do nothing now: no key.
	if state == "ready" and not ult["works"]:
		out["key"] = ""
	return out


static func meter_fill(game) -> float:
	return float(ultimate_of(game)["fill"])


static func slot(id: String, icon: String, key: String, cooldown_frac: float, charges: int, max_charges: int, state: String) -> Dictionary:
	return {"id": id, "icon": icon, "key": key, "cooldown_frac": clampf(cooldown_frac, 0.0, 1.0),
		"charges": charges, "max_charges": max_charges, "state": state, "gauge": 0.0}


static func gauge_of(list: Array) -> float:
	var best := 0.0
	for entry in list:
		best = maxf(best, float(entry.get("gauge", 0.0)))
	return best


static func valid(list: Array) -> bool:
	if list.is_empty():
		return false
	for entry in list:
		if not valid_slot(entry):
			return false
	return true


static func valid_slot(entry) -> bool:
	if not entry is Dictionary:
		return false
	for field in FIELDS:
		if not (entry as Dictionary).has(field):
			return false
	var frac = entry["cooldown_frac"]
	var charge_frac_ok := true
	if entry.has("charge_frac"):
		var cf = entry["charge_frac"]
		charge_frac_ok = (cf is float or cf is int) and cf >= 0.0 and cf <= 1.0
	return entry["id"] is String and entry["id"] != "" and entry["icon"] is String and entry["key"] is String \
		and (frac is float or frac is int) and frac >= 0.0 and frac <= 1.0 and charge_frac_ok \
		and entry["charges"] is int and entry["max_charges"] is int and entry["max_charges"] >= 1 \
		and entry["charges"] >= 0 and entry["charges"] <= entry["max_charges"] and entry["state"] in STATES
