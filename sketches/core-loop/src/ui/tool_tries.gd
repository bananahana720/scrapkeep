extends RefCounted

const AbilityState := preload("res://src/core/ability_state.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const Bindings := preload("res://src/core/bindings.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")

# What a new player's tools do, shown out there: the first time a tool would do something to a thing in view, its key
# and its picture stand on that thing, and the first use says what it did. Only tools with a "did" in their row
# (ability_state.gd, active_defs.gd) have either. Each comes once for good, and never before EARLIEST, under a warning
# or in a Warden's fight. A gun has no key of its own here: the trigger has a lesson already (key_glyphs.gd).
const KEY := "try:"
const DID := "did:"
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


func _init(game_ref, profile_ref, veteran: Callable) -> void:
	game = game_ref
	profile = profile_ref
	_veteran = veteran
	game.events.run_started.connect(func(_class_id: String): _forget())
	game.events.active_fired.connect(func(id: String, _at: Vector3, _count: int): _used("active", id))
	game.events.line_skill_fired.connect(func(id: String, _target: Node3D, _at: Vector3, _on: String): _used(AbilityState.LINE, id))
	game.events.shot_fired.connect(func(id: String, _from: Vector3, _to: Vector3): _used(AbilityState.WEAPON, id))


static func words_of(slot: String, id: String) -> String:
	var row: Dictionary = ActiveDefs.row(id) if slot == "active" else AbilityState.ABILITIES.get(id, {})
	return String(row.get("did", ""))


# `hushed`: something else has the screen, or is taught, right now.
func step(delta: float, hushed: bool) -> void:
	_rest = maxf(0.0, _rest - delta)
	_look = maxf(0.0, _look - delta)
	var keys = game.hud.key_glyphs
	var speaks := not hushed and may_speak()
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


# A blow on its way, a red mark or a Warden's fight: nothing is explained now.
func may_speak() -> bool:
	return game.run.run_time >= EARLIEST and not game.flow.engaged() and not (_veteran.is_valid() and _veteran.call()) \
		and not game.hud.key_glyphs.warned() and LandingBook.next_striker() == null


func _forget() -> void:
	_now = ""
	_rest = 0.0
	_gap = 0.0
	_look = 0.0
	_prey = null


func _offer() -> Dictionary:
	var out := _rack_offer()
	return out if not out.is_empty() else _line_offer()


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
	if not _open(AbilityState.LINE, id) or profile.uses("harpoon") == 0:
		return {}
	var kit = player.kit
	var loaded: bool = not game.combat.line_load().is_empty()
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


func _used(slot: String, id: String) -> void:
	if not game.flow.in_play():
		return
	if profile.uses(KEY + slot + ":" + id) == 0 and words_of(slot, id) != "":
		game.hud.key_glyphs.hold(KEY + slot + ":" + id)
		profile.add_use(KEY + slot + ":" + id)
	if words_of(slot, id) == "" or profile.uses(DID + id) > 0 or not may_speak():
		return
	game.hud.key_glyphs.answer(DID + id, "active" if slot == "active" else "fire", _mark(slot, id), words_of(slot, id))
