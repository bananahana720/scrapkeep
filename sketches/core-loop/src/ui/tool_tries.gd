extends RefCounted

const AbilityState := preload("res://src/core/ability_state.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const Bindings := preload("res://src/core/bindings.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")

# What a new player's tools do, shown out there: the first time a tool would do something to a thing in view, its key
# and its picture stand on that thing, and the first use says what it did. Only tools with a "did" in their row
# (ability_state.gd, active_defs.gd) have either. Each comes once for good, and never before EARLIEST or under a warning.
# In a fight they come too, between two blows: that is where most tools are used first. A gun has no key of its own here: the trigger has a lesson already (key_glyphs.gd).
const KEY := "try:"
const DID := "did:"
# A line tool used with no line out waits for the hook, and says so.
const LOADED := "Now hook something"
# An answer that a warning kept back is still about that press for so long.
const LATE := 4.0
const EARLIEST := 30.0
const LOOK_PERIOD := 0.25
const REST := 5.0
# A moment without anything to show is no end yet, so the key does not flicker at an edge.
const GAP := 0.3
# How far from the middle of the view a machine may stand and still be the one that is looked at.
const CONE := 0.85

var game
var profile
var _veteran := Callable()
var _now := ""
var _rest := 0.0
var _gap := 0.0
var _look := 0.0
var _prey: Node3D
var _late := {}


func _init(game_ref, profile_ref, veteran: Callable) -> void:
	game = game_ref
	profile = profile_ref
	_veteran = veteran
	game.events.run_started.connect(func(_class_id: String): _forget())
	game.events.active_fired.connect(func(id: String, _at: Vector3, _count: int): _used("active", id))
	game.events.line_skill_loaded.connect(func(id: String, seconds: float): _tell(AbilityState.LINE, id, "harpoon", LOADED, seconds))
	game.events.line_skill_fired.connect(func(id: String, _target: Node3D, _at: Vector3, on: String): _used(AbilityState.LINE, id, on))
	game.events.shot_fired.connect(func(id: String, _from: Vector3, _to: Vector3): _used(AbilityState.WEAPON, id))
	game.events.gauge_released.connect(func(id: String, _fraction: float): _used(AbilityState.SPECIAL, id))


# `on`: what a line was hooked to, "body" or "world".
static func words_of(slot: String, id: String, on := "body") -> String:
	var row: Dictionary = ActiveDefs.row(id) if slot == "active" else AbilityState.ABILITIES.get(id, {})
	var did = row.get("did", "")
	return did[on] if did is Dictionary else did


# `hushed`: something else has the screen, or is taught, right now.
func step(delta: float, hushed: bool) -> void:
	_rest = maxf(0.0, _rest - delta)
	_look = maxf(0.0, _look - delta)
	var keys = game.hud.key_glyphs
	var speaks := not hushed and may_speak()
	if not _late.is_empty():
		_late.left -= delta
		if _late.left <= 0.0:
			_late = {}
		elif speaks:
			_say()
	var offer := _offer() if speaks else {}
	_gap = _gap + delta if offer.is_empty() else 0.0
	if speaks and offer.is_empty() and _gap <= GAP:
		return
	if _now != "" and offer.get("id", "") != _now:
		keys.hold(_now)
		_now = ""
		_rest = REST
	if offer.is_empty() or _now == "" and _rest > 0.0:
		return
	_now = offer["id"]
	keys.teach_once(_now, offer["press"], offer["mark"], offer["at"])


# A blow about to land or a red mark: nothing is explained now.
func may_speak() -> bool:
	return game.run.run_time >= EARLIEST and not (_veteran.is_valid() and _veteran.call()) \
		and not game.hud.key_glyphs.warned() and not LandingBook.due_soon()


func _forget() -> void:
	_now = ""
	_rest = 0.0
	_gap = 0.0
	_look = 0.0
	_prey = null
	_late = {}


func _offer() -> Dictionary:
	for next: Callable in [_rack_offer, _line_offer, _special_offer]:
		var out: Dictionary = next.call()
		if not out.is_empty():
			return out
	return {}


func _open(slot: String, id: String) -> bool:
	return words_of(slot, id) != "" and profile.uses(KEY + slot + ":" + id) == 0


func _rack_offer() -> Dictionary:
	var rack = game.combat.get("actives")
	if rack == null or not rack.ready() or not _open("active", rack.active_id):
		return {}
	var machine := _machine(float(ActiveDefs.row(rack.active_id)["near"]))
	return {} if machine == null else {"id": KEY + "active:" + rack.active_id, "press": "active",
		"mark": _mark("active", rack.active_id), "at": machine.global_position}


# First the tool, with the tool in hand the trigger, and with the hook loaded the hook.
func _line_offer() -> Dictionary:
	var player = game.player
	var id: String = player.abilities.id_of(AbilityState.LINE)
	var loaded: bool = not game.combat.line_load().is_empty()
	if not _open(AbilityState.LINE, id) or profile.uses("harpoon") == 0 and not loaded:
		return {}
	var kit = player.kit
	var press := ""
	if loaded:
		press = "harpoon" if not kit.hooked and player.verb_ready("harpoon") else ""
	elif player.abilities.ready(AbilityState.LINE) and (kit.hooked or player.verb_ready("harpoon")):
		press = "fire" if player.abilities.selected == AbilityState.LINE else Bindings.SELECT_ACTIONS[AbilityState.BAR.find(AbilityState.LINE)]
	if press == "":
		return {}
	var at: Vector3 = kit.anchor if kit.hooked else kit.aim["point"]
	var cam: Camera3D = game.camera.cam
	# A hook above the picture cannot carry the key, so then it stands beside the ball.
	if cam.is_position_behind(at) or not cam.get_viewport().get_visible_rect().has_point(cam.unproject_position(at)):
		at = Vector3.INF
	return {"id": KEY + AbilityState.LINE + ":" + id, "press": press, "mark": _mark(AbilityState.LINE, id), "at": at}


# The special works from the ball outwards, so its key comes when enough machines stand where it reaches.
func _special_offer() -> Dictionary:
	var abilities = game.player.abilities
	var id: String = abilities.id_of(AbilityState.SPECIAL)
	if not _open(AbilityState.SPECIAL, id) or not abilities.ready(AbilityState.SPECIAL):
		return {}
	var reach: float = game.combat.special_reach()
	var crowd: int = AbilityState.ABILITIES[id]["crowd"]
	var machine := _machine(reach)
	if machine == null or game.combat.nearest_enemies(game.player.shown_position(), reach, crowd).size() < crowd:
		return {}
	var press: String = "fire" if abilities.selected == AbilityState.SPECIAL else Bindings.SELECT_ACTIONS[AbilityState.BAR.find(AbilityState.SPECIAL)]
	return {"id": KEY + AbilityState.SPECIAL + ":" + id, "press": press, "mark": _mark(AbilityState.SPECIAL, id), "at": machine.global_position}


func _machine(reach: float) -> Node3D:
	if _look <= 0.0 or not is_instance_valid(_prey):
		_look = LOOK_PERIOD
		var near: Array[Node3D] = game.combat.nearest_enemies(game.player.shown_position(), reach, 8)
		var seen := near.filter(_in_view)
		_prey = _prey if _prey in seen else (seen[0] if not seen.is_empty() else null)
	return _prey if is_instance_valid(_prey) and _prey.is_inside_tree() else null


func _in_view(machine: Node3D) -> bool:
	var cam: Camera3D = game.camera.cam
	return cam.global_position.direction_to(machine.global_position).dot(-cam.global_basis.z) > CONE


func _mark(slot: String, id: String) -> Texture2D:
	return EquipmentMarks.for_id("active:" + id) if slot == "active" else AbilitySlots.sign_in(game, slot)


func _used(slot: String, id: String, on := "body") -> void:
	_tell(slot, id, "active" if slot == "active" else "fire", words_of(slot, id, on), LATE)


func _tell(slot: String, id: String, press: String, words: String, seconds: float) -> void:
	if game.flow.in_play() and words_of(slot, id) != "" and profile.uses(DID + id) == 0:
		_late = {"slot": slot, "id": id, "press": press, "words": words, "left": seconds}


func _say() -> void:
	var slot: String = _late.slot
	var id: String = _late.id
	var done: bool = _late.words != LOADED
	if done and profile.uses(KEY + slot + ":" + id) == 0:
		game.hud.key_glyphs.hold(KEY + slot + ":" + id)
		profile.add_use(KEY + slot + ":" + id)
	game.hud.key_glyphs.answer(DID + id if done else "", _late.press, _mark(slot, id), _late.words)
	_late = {}
