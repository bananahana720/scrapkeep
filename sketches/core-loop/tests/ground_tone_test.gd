# smoke: fixed-fps=60
extends SceneTree

# What the game itself hands on: a landing's ring has the ground's tone, shot chips are told the ground, a sky park's
# granite counts as firm, a cabinet of meters breaks as metal.

const Game := preload("res://src/game.gd")
const Kit := preload("res://src/presentation/destructible_kit.gd")
const Palette := preload("res://src/core/palette.gd")
const RollResponse := preload("res://src/presentation/roll_response.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const ShotChips := preload("res://src/combat/shot_chips.gd")
const DustRows := preload("res://src/core/dust_rows.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("ground_tone_test")


class SkyPark extends RefCounted:
	var stage := 1
	var flood
	var baked := "sandstone"

	func world() -> int:
		return 3

	func material_at(_point: Vector3) -> Dictionary:
		return {"material": baked, "surface_y": 0.0}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	t.eq("a cabinet of meters breaks as metal", Kit.sfx_id_for(1, "meter_cabinet"), "destructible_scrap")
	var sky := SkyPark.new()
	var roll := RollResponse.new()
	roll.setup({"terrain": sky})
	var state := BallState.new()
	state.grounded = true
	for place: Array in [["sandstone", true], ["sand", false], ["net", false]]:
		sky.baked = place[0]
		roll.sample_floor(Vector3.UP, state)
		t.eq("%s of a sky park is firm" % place[0], roll.firm, place[1])
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.flow.press_start()
	game.flow.choose_class(1)
	for i in 120:
		await physics_frame
	t.check("the shot chips are told the ground", (game.combat.effects.get_node("ShotChips") as ShotChips).ground_at.is_valid())
	var vfx: Object = game.presentation.vfx
	vfx.call("clear")
	game.events.landed.emit(8.0)
	# The run starts on a steel deck, which has the plain tone.
	var tone := DustRows.PLAIN.lerp(Palette.LEDGER_CREAM, 0.68)
	var seen: Array[Color] = []
	for node: Node in (vfx.get("root") as Node).get_children():
		var glyph := node as MeshInstance3D
		if glyph != null and glyph.visible:
			var tint: Variant = glyph.get_instance_shader_parameter(&"tint")
			if tint is Color:
				seen.append(tint)
	t.check("a landing's ring has the tone of the ground", seen.any(func(c: Color) -> bool: return c.is_equal_approx(tone)), "%s, want %s" % [seen, tone])
	game.free()
	quit(t.verdict())
