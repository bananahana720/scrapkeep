extends RefCounted

const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const Palette := preload("res://src/core/palette.gd")

# The key beside words that ask for something: a line that says "slam" shows how, until the player has done it once in
# this fight. A row of objectives.gd names what it asks for in "acts", a boss in goal_act().
# A slam starts in the air. So on the ground its keys are the jump and then the slam, and the one that works now is lit.
const HEIGHT := 24.0
const GAP := 6.0
const LATER := 0.5
const SLAM := "haul"
const SKIP_STRUCK := "hoist_struck"

var game
var _done := {}
var _plates_before := 0


func _init(of_game) -> void:
	game = of_game
	game.events.slammed.connect(_on_slam)
	game.events.world_fact.connect(func(kind: String, _at: Vector3): if kind == SKIP_STRUCK: _done[SLAM] = true)
	game.events.grapple_fired.connect(func(_at: Vector3): _done["harpoon"] = true)
	game.events.shot_fired.connect(func(_id: String, _from: Vector3, _to: Vector3): _done["fire"] = true)


# A slam beside the thing taught nothing. The skips tell of one that counted, the plates count theirs, and only where
# nothing of the kind stands is any slam good.
func _on_slam(_at: Vector3, _strength: float, _flatness: float) -> void:
	var warden = game.flow.warden
	if _plates_slammed() < 0 and not (is_instance_valid(warden) and warden.get("pit") != null):
		_done[SLAM] = true


# -1 where no fight with plates is on.
func _plates_slammed() -> int:
	var boss = game.ctx.get("boss")
	return int(boss.slams_counted) if game.flow.state == game.flow.BOSS and is_instance_valid(boss) and boss.get("slams_counted") != null else -1


func begin() -> void:
	_done.clear()
	_plates_before = _plates_slammed()


# The keys for `acts` (verbs of bindings.gd) that were not done yet in this fight: {"key", "now"}.
func of(acts: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _plates_slammed() > maxi(_plates_before, 0):
		_done[SLAM] = true
	for act: String in acts:
		if act == "" or _done.has(act) or out.any(func(cap): return cap.key == Glyphs.of(act)):
			continue
		var air: bool = act != SLAM or not game.player.state.grounded
		if act == SLAM:
			out.append({"key": Glyphs.of("jump"), "now": not air})
		out.append({"key": Glyphs.of(act), "now": air})
	return out


static func width(keys: Array) -> float:
	var out := 0.0
	for cap in keys:
		out += GAP + Keycap.size_of(cap.key, HEIGHT).x
	return out


# From `x` to the right, each with its gap before it.
static func draw(canvas: CanvasItem, x: float, y: float, keys: Array) -> void:
	for cap in keys:
		var wide := Keycap.size_of(cap.key, HEIGHT).x
		Keycap.draw(canvas, Vector2(x + GAP + wide * 0.5, y), cap.key, Color(Palette.LEDGER_CREAM, 1.0 if cap.now else LATER), HEIGHT)
		x += GAP + wide
