extends SceneTree

const StoneMarks := preload("res://src/presentation/stone_marks.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Augments := preload("res://src/movement/augments.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const T := preload("res://tests/support/t.gd")

# Stone the ball runs into (stone_marks.gd): in the same call it sounds, throws chips in its own colour and keeps a
# crack on its face. Wood and floors do not. Stone that can break shows the deeper crack, which goes when it breaks.

var _t := T.new("stone_marks_test")
var _marks: StoneMarks
var _events := GameEvents.new()
var _pieces := Pieces.new()
var _said := Said.new()


class Pieces extends Node:
	var at := Vector3.INF

	func stuff_near(where: Vector3, reach: float) -> String:
		return "rock" if where.distance_to(at) <= reach else ""

	func colour_near(_where: Vector3, _reach: float) -> Color:
		return Color.TAN


class Said:
	var sounds := []
	var chips := []

	func play_at(kind: String, _at: Vector3, db := 0.0, _pitch := 1.0, _bus := "SFX", sound := "") -> void:
		sounds.append([kind, db, sound])

	func impact_spray(_at: Vector3, way: Vector3, power: float, finish := {}) -> void:
		chips.append([way, power, finish["color"]])


class Ball:
	var at := Vector3.ZERO

	func shown_position() -> Vector3:
		return at


class Ctx:
	var events
	var destructibles
	var player := Ball.new()


func _initialize() -> void:
	await process_frame
	var ctx := Ctx.new()
	ctx.events = _events
	ctx.destructibles = _pieces
	root.add_child(_pieces)
	_marks = StoneMarks.new()
	root.add_child(_marks)
	_marks.setup(ctx, _said, _said)
	# Three posts whose faces look along +Z, 40 m apart.
	_post("anchor_hoodoo", 0.0)
	_post("anchor_timber", 40.0)
	_post("anchor_cairn", 80.0)
	await physics_frame
	await physics_frame

	_t.eq("nothing is cracked at first", _marks.marks().size(), 0)
	var made := _pictures()
	_hit(Vector3(0.0, 1.0, 0.0), 14.0)
	var first: Array = _marks.marks()
	_t.eq("a stone post keeps one crack", first.size(), 1)
	_t.eq("one sound", _said.sounds.size(), 1)
	_t.eq("one burst of chips", _said.chips.size(), 1)
	_t.eq("in the stone's colour", _said.chips[0][2], StoneMarks.STONES["anchor_hoodoo"])
	_t.check("the chips fly back off the wall", (_said.chips[0][0] as Vector3).dot(Vector3.BACK) > 0.99)
	var mark: Decal = first[0]
	_t.eq("the crack has that colour too", mark.modulate, StoneMarks.STONES["anchor_hoodoo"])
	_t.check("it looks out of the wall", mark.global_basis.y.normalized().dot(Vector3.BACK) > 0.99)
	_t.check("and holds the place that was hit", mark.global_transform.affine_inverse().basis.get_scale().is_equal_approx(Vector3.ONE)
		and _covers(mark, Vector3(0.0, 1.0, 0.0)))
	_t.check("the crack is a small one", "_crack_" in mark.texture_albedo.resource_path)

	# The ball still touches the wall. Then it rolls away.
	ctx.player.at = Vector3(0.0, 1.0, 1.05)
	await process_frame
	_t.check("the crack is not drawn on the ball that made it", not _covers(mark, Vector3(0.0, 1.0, 0.3)))
	_t.check("it is drawn on stone that stands behind the solid face", _covers(mark, Vector3(0.0, 1.0, -0.8)))
	_t.check("and not on what stands farther behind", not _covers(mark, Vector3(0.0, 1.0, -2.5)))
	ctx.player.at = Vector3(0.0, 1.0, 9.0)
	await process_frame
	await process_frame
	_t.check("and on what stands out of it, once the ball is away", _covers(mark, Vector3(0.0, 1.0, 0.6)) and _covers(mark, Vector3(0.0, 1.0, -0.8)))

	var small := mark.size.x
	_hit(Vector3(0.4, 1.0, 0.0), 14.0)
	_t.eq("a second hit there makes no second crack", _marks.marks().size(), 1)
	_t.check("but a longer one", mark.size.x > small * 1.2)
	for k in 9:
		_hit(Vector3(0.4, 1.0, 0.0), 30.0)
	_t.check("that does not grow for ever", mark.size.x <= float(mark.get_meta("wide")) * StoneMarks.GROWN_MAX + 0.01)

	_marks.clear()
	_said.sounds.clear()
	_said.chips.clear()
	_hit(Vector3(80.0, 1.0, 0.0), 10.0)
	_hit(Vector3(82.5, 1.0, 0.0), 28.0)
	var two: Array = _marks.marks()
	_t.check("a harder hit leaves a longer crack", (two[1] as Decal).size.x > (two[0] as Decal).size.x * 1.2)
	_t.check("is louder", _said.sounds[1][1] > _said.sounds[0][1] + 3.0)
	_t.check("and throws more", _said.chips[1][1] > _said.chips[0][1])

	_marks.clear()
	_said.sounds.clear()
	_hit(Vector3(40.0, 1.0, 0.0), 24.0)
	# The flat top of the stone post.
	_events.bumped.emit(Vector3(0.0, 10.0, -2.0), Vector3.UP, 24.0)
	_hit(Vector3(20.0, 1.0, 0.0), 24.0)
	_t.eq("wood, a floor and bare air keep no crack", _marks.marks().size(), 0)
	_t.eq("and say nothing", _said.sounds.size(), 0)

	_pieces.at = Vector3(120.0, 1.0, 0.0)
	_hit(_pieces.at, 14.0)
	var deep: Decal = _marks.marks()[0]
	_t.check("stone that can break shows the deep crack", "_split_" in deep.texture_albedo.resource_path)
	_t.check("which is longer than any other's", deep.size.x > float(mark.get_meta("wide")) * StoneMarks.SIZE[1])
	_t.eq("in that stone's own colour", deep.modulate, Color.TAN)
	_t.eq("with a deeper sound", _said.sounds[-1][2], StoneMarks.SPLIT_SOUND)
	_hit(Vector3(0.0, 1.0, 0.0), 14.0)
	_events.world_fact.emit("piece_shattered", Vector3(121.0, 1.5, 0.0))
	_t.eq("broken, it takes its crack along, and no other", _marks.marks().size(), 1)

	_pieces.at = Vector3.INF
	_marks.clear()
	for k in StoneMarks.MARKS + 3:
		_hit(Vector3(-3.5 + 7.0 * (k % 4) / 3.0, 1.5 + 2.0 * (k / 4), 0.0), 20.0)
	_t.eq("there are never more than so many", _marks.marks().size(), StoneMarks.MARKS)
	_t.eq("no hit makes or loads anything, the first one neither", _pictures(), made)
	_events.stage_entered.emit(2, false)
	_t.eq("the next park starts without", _marks.marks().size(), 0)

	for sound: String in [EventKinds.WORLD_ROWS[StoneMarks.KIND]["sound"], StoneMarks.SPLIT_SOUND]:
		_t.check("the bank has %s" % sound, SfxBank.TRIM_DB.has(sound))
	quit(_t.verdict())


func _covers(mark: Decal, at: Vector3) -> bool:
	return AABB(-mark.size * 0.5, mark.size).has_point(mark.global_transform.affine_inverse() * at)


# Every crack there is and the picture on it, seen or not.
func _pictures() -> Dictionary:
	var out := {}
	for mark: Decal in _marks.get_children():
		out[mark.get_instance_id()] = [mark.texture_albedo.get_rid(), mark.texture_normal.get_rid(), mark.texture_orm.get_rid()]
	return out


func _hit(at: Vector3, speed: float) -> void:
	_events.bumped.emit(at, Vector3.BACK, speed)


func _post(recipe: String, x: float) -> void:
	var home := Node3D.new()
	home.set_meta("park_recipe", recipe)
	home.position = Vector3(x, 5.0, -2.0)
	root.add_child(home)
	var body := StaticBody3D.new()
	body.collision_layer = Augments.WORLD_MASK
	home.add_child(body)
	var solid := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 10.0, 4.0)
	solid.shape = box
	body.add_child(solid)
