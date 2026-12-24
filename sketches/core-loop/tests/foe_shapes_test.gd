extends SceneTree

const FoeShapes := preload("res://src/ui/foe_shapes.gd")
const Roster := preload("res://src/combat/roster.gd")
const T := preload("res://tests/support/t.gd")

# One picture for everything that can hurt the ball (ui/foe_shapes.gd): an id for every blow, a
# picture for every id, each filling its place without leaving the ring round it.
# PLANT --plant-stranger -> [every machine of the roster has its own picture]

var _t := T.new("foe_shapes_test")


func _initialize() -> void:
	_pictures()
	quit(_t.verdict())


# How far the farthest drawn point lies from the middle, and the longest side, both in shares of its size.
func _spread(picture: Texture2D) -> Vector2:
	var image := picture.get_image()
	if image == null:
		return Vector2.INF
	image.decompress()
	image.resize(64, 64, Image.INTERPOLATE_BILINEAR)
	var used := Rect2i()
	var far := 0.0
	for y in 64:
		for x in 64:
			if image.get_pixel(x, y).a > 0.5:
				used = used.expand(Vector2i(x, y)) if used.has_area() else Rect2i(x, y, 1, 1)
				far = maxf(far, Vector2(x - 31.5, y - 31.5).length() / 64.0)
	return Vector2(far, maxf(used.size.x, used.size.y) / 64.0)


func _pictures() -> void:
	var out := []
	var slight := []
	for table: Dictionary in [FoeShapes.PICTURES, FoeShapes.SMALL]:
		for id: String in table:
			var spread := _spread(table[id])
			if spread.x > FoeShapes.REACH:
				out.append("%s %.2f" % [id, spread.x])
			if spread.y < 0.8:
				slight.append("%s %.2f" % [id, spread.y])
	_t.check("no picture reaches into the red of its ring", out.is_empty(), str(out))
	_t.check("every picture fills its place", slight.is_empty(), str(slight))
	_t.check("beside the ball a machine is drawn without its fine lines", FoeShapes.texture("chaser", 52.0) == FoeShapes.SMALL["chaser"] and FoeShapes.texture("chaser", 200.0) == FoeShapes.PICTURES["chaser"])
	_t.eq("an id nobody knows gets the neutral shape", FoeShapes.id_of("no_such_thing"), FoeShapes.NEUTRAL)
	_t.check("the neutral shape is a picture", FoeShapes.texture("no_such_thing") == FoeShapes.texture(FoeShapes.NEUTRAL) and FoeShapes.texture("") != null)
	var bare := []
	var kinds := Roster.ROWS.keys()
	if "--plant-stranger" in OS.get_cmdline_user_args():
		kinds.append("a_new_machine")
	for id: String in kinds:
		if FoeShapes.id_of(id) == FoeShapes.NEUTRAL:
			bare.append(id)
	_t.check("every machine of the roster has its own picture", bare.is_empty(), str(bare))
	var lost := []
	for source: String in FoeShapes.HAZARDS:
		if not FoeShapes.PICTURES.has(FoeShapes.id_of(source)):
			lost.append(source)
	_t.check("every hazard points at a picture", lost.is_empty(), str(lost))
	_t.eq("a boss's attack shows the boss", FoeShapes.id_of("brindle_slam"), "brindle")
	var warden := Node3D.new()
	warden.set_meta("head", "dam")
	_t.eq("a Warden's blow shows the head it carries", FoeShapes.id_of("warden_slam", warden), "dam")
	warden.free()
	var piece: TextureRect = FoeShapes.picture("chaser", 200.0)
	_t.check("a page gets a piece of the size it asks for", piece.custom_minimum_size == Vector2(200.0, 200.0) and piece.texture == FoeShapes.texture("chaser"))
	piece.free()
