extends SceneTree

# Things too heavy for the ball (src/presentation/heavy_knock.gd, src/core/heavy.gd): run into, they sound by what they are
# made of in the same call, give a hand's breadth within 0.1 s, drop dust from their top edge and come back to exactly where they stood.
# The ball and the solid body never move by it.
# PLANT --plant-stiff -> [gives a hand's breadth within 0.1 s]
# PLANT --plant-mute -> [sounds in the same call]
# PLANT --plant-drifts -> [comes back to where it stood]
# PLANT --plant-bare -> [dust falls from its top edge]
# PLANT --plant-unmarked -> [piece too heavy for the ball is marked]

const HeavyKnock := preload("res://src/presentation/heavy_knock.gd")
const Heavy := preload("res://src/core/heavy.gd")
const Lean := preload("res://src/core/lean.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("heavy_knock_test")
var _events := GameEvents.new()
var _knock: HeavyKnock
var _said := Said.new()


class Said:
	var sounds := []

	func play_at(kind: String, _at: Vector3, db := 0.0, _pitch := 1.0, _bus := "SFX", sound := "") -> void:
		sounds.append([kind, db, sound])


class Ctx:
	var events


func _initialize() -> void:
	if T.plant_active("--plant-stiff"):
		_plant(HeavyKnock, "const GIVES_M := 0.14", "const GIVES_M := 0.0")
	if T.plant_active("--plant-mute"):
		_plant(HeavyKnock, "		_audio.play_at(", "		str(")
	if T.plant_active("--plant-bare"):
		_plant(HeavyKnock, "	FxLibrary.fire(", "	str(")
	if T.plant_active("--plant-drifts"):
		_plant(Lean, "	_node.transform = _home\n", "	pass\n")
	if T.plant_active("--plant-unmarked"):
		_plant(Destructibles, "		Heavy.mark(body,", "		str(body,")
	_run.call_deferred()


func _plant(script: Resource, was: String, now: String) -> void:
	var code := script as GDScript
	assert(code.source_code.contains(was))
	code.source_code = code.source_code.replace(was, now)
	code.reload()


func _run() -> void:
	var ctx := Ctx.new()
	ctx.events = _events
	_knock = HeavyKnock.new()
	root.add_child(_knock)
	_knock.setup(ctx, _said)
	var kinds := {"metal": "", "wood": HeavyKnock.TIMBER, "rock": HeavyKnock.STONE}
	var x := 0.0
	for stuff: String in kinds:
		_post(stuff, x)
		x += 40.0
	var plain := _post("metal", x)
	plain.remove_meta(Heavy.META)
	await physics_frame
	await physics_frame
	x = 0.0
	for stuff: String in kinds:
		for hz: int in [60, 90, 120]:
			_one(stuff, kinds[stuff], x, hz)
		x += 40.0
	_said.sounds.clear()
	_hit(x, 20.0)
	_events.bumped.emit(Vector3(0.0, 3.0, 0.0), Vector3.UP, 20.0)
	_t.eq("what has no mark, and a top that is landed on, say nothing", _said.sounds.size(), 0)
	_t.eq("and nothing moves", _knock.moving(), 0)
	_hit(0.0, 10.0)
	_hit(0.0, 28.0)
	_t.check("a harder blow is louder", _said.sounds.size() == 2 and _said.sounds[1][1] > _said.sounds[0][1] + 3.0)
	_events.stage_entered.emit(2, false)
	_t.eq("the next park starts still", _knock.moving(), 0)
	for sound: String in [EventKinds.WORLD_ROWS[HeavyKnock.KIND]["sound"], HeavyKnock.TIMBER, HeavyKnock.STONE]:
		_t.check("the bank has %s" % sound, SfxBank.TRIM_DB.has(sound))
	_pieces()
	quit(_t.verdict())


func _one(stuff: String, sound: String, x: float, hz: int) -> void:
	var told := "%s at %d Hz" % [stuff, hz]
	var body := root.get_node("Post%d" % int(x)) as Node3D
	var view := body.get_child(1) as Node3D
	var home := view.global_transform
	var stood := body.global_transform
	_said.sounds.clear()
	for dust in _dusts():
		dust.visible = false
	_hit(x, 20.0)
	_t.check("%s sounds in the same call" % told, _said.sounds.size() == 1 and _said.sounds[0][2] == sound, str(_said.sounds))
	var falling := _dusts().filter(func(dust: Node3D) -> bool: return dust.visible)
	_t.check("%s: dust falls from its top edge" % told, falling.size() == 1 and absf(falling[0].global_position.y - 3.0) < 0.1
		and falling[0].global_position.z > 0.0)
	var ahead := true
	var soon := 0.0
	var most := 0.0
	for i in 4 * hz:
		_knock._physics_process(1.0 / hz)
		var off := view.global_transform * Vector3.ZERO - home.origin
		ahead = ahead and (off.z <= 0.001 or i > 0.1 * hz)
		most = maxf(most, off.length())
		if i < int(0.1 * hz):
			soon = maxf(soon, -off.z)
	_t.check("%s gives a hand's breadth within 0.1 s" % told, soon > 0.08 and most < 0.2, "%.3f of %.3f m" % [soon, most])
	_t.check("%s goes the way it was pushed first" % told, ahead)
	_t.check("%s comes back to where it stood" % told, view.global_transform.is_equal_approx(home) and _knock.moving() == 0)
	_t.check("%s: its body never moved" % told, body.global_transform == stood)


# Of a park's own pieces the heavy ones carry the mark, and not those with hit points, the torn ones or the floors.
func _pieces() -> void:
	var pieces := Destructibles.new()
	root.add_child(pieces)
	var rows := [{"id": "drum", "tier": 2, "at": [0, 1, 0], "size": [2, 2, 2]},
		{"id": "hurt", "tier": 2, "at": [20, 1, 0], "size": [2, 2, 2], "hp": 30.0},
		{"id": "torn", "tier": 1, "at": [40, 1, 0], "size": [4, 4, 1], "torn": true, "tint": "#ff7a2f"},
		{"id": "floor", "tier": 1, "at": [60, 1, 0], "size": [4, 0.3, 4], "drop_mps": 8.0}]
	pieces.build({"destructible_rows": rows}, {"seed": 1})
	pieces.finish_build()
	var drum := Heavy.of(pieces.body_of("drum"))
	_t.check("a piece too heavy for the ball is marked", not drum.is_empty() and drum["later"] and drum["stuff"] == "metal", str(drum))
	_t.check("with its picture", not drum.is_empty() and (drum["drawn"] as Array).size() == 1)
	for id: String in ["hurt", "torn", "floor"]:
		_t.check("the %s one is not" % id, Heavy.of(pieces.body_of(id)).is_empty())
	pieces.free()


func _dusts() -> Array:
	return _knock.get_children().filter(func(node: Node) -> bool: return node is GPUParticles3D)


func _hit(x: float, speed: float) -> void:
	_events.bumped.emit(Vector3(x, 1.0, 0.0), Vector3.BACK, speed)


# Three metres high, its face looks along +Z.
func _post(stuff: String, x: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Post%d" % int(x)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 3.0, 2.0)
	shape.shape = box
	body.add_child(shape)
	var view := Node3D.new()
	view.rotation.y = 0.7
	view.scale = Vector3(1.0, 1.2, 1.0)
	body.add_child(view)
	body.position = Vector3(x, 1.5, -1.0)
	Heavy.mark(body, stuff, 3.0, Heavy.views(body))
	root.add_child(body)
	return body
