extends SceneTree

# Red means danger only. What hurts nobody wears worn paint: rust, ochre, blue-grey, or cream where it is to be hit.
# This reads the paint tables of such things. `--plant` puts the old reds back into the readings and must go red.

const Meanings := preload("res://src/core/colour_meanings.gd")
const Palette := preload("res://src/core/palette.gd")
const Scenery := preload("res://src/presentation/spillway_scenery.gd")
const WindupRows := preload("res://src/presentation/windup_rows.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")
const T := preload("res://tests/support/t.gd")

# Every colour these scripts name is on something that hurts nobody.
const HARMLESS := ["res://src/world/stay_sail.gd", "res://src/world/salvage_hardware.gd", "res://src/world/overtime.gd"]
const PLANTED := {"sail": Color("a8341f"), "tank": Color("e97432"), "shell": Color("a9422d")}

var _t := T.new("harmless_paint_test")
var _seen := 0


func _initialize() -> void:
	for red: Color in [Palette.HAZARD, Color("e85615"), Color("c4452f")]:
		_t.check("%s is taken for danger" % red.to_html(false), Meanings.reads_as_danger(red), "")
	for worn: Color in [Palette.RUST, Palette.SLATE, Palette.AMBER, Palette.COPPER]:
		_t.check("%s is not taken for danger" % worn.to_html(false), not Meanings.reads_as_danger(worn), "")
	for path: String in HARMLESS:
		var named: Dictionary = (load(path) as GDScript).get_script_constant_map()
		for key: String in named:
			if named[key] is Color:
				_paint("%s %s" % [path.get_file(), key], named[key])
	for i in WornPaint.PAINTS.size():
		_paint("machine paint %d" % i, WornPaint.PAINTS[i])
	for kind: String in WindupRows.ROWS:
		var shell: Dictionary = WindupRows.ROWS[kind].get("death", {}).get("shell", {})
		if shell.has("paint"):
			_paint("wreck of a %s" % kind, shell.paint)
	for slot: String in Scenery.W1_PBR_SETS:
		_paint("surface set %s" % slot, _surface(Scenery.W1_PBR_SETS[slot]))
	if "--plant" in OS.get_cmdline_user_args():
		for thing: String in PLANTED:
			_paint("planted " + thing, PLANTED[thing])
	_t.check("the tables were read", _seen > 50, "%d paints" % _seen)
	quit(_t.verdict())


func _paint(what: String, colour: Color) -> void:
	_seen += 1
	_t.check("%s keeps clear of danger red" % what, not Meanings.reads_as_danger(colour), colour.to_html(false))


# What a set shows from afar: the mean of its scan under its tint.
func _surface(row: Dictionary) -> Color:
	var tint: Color = row.tint
	var scan := Scenery.w1_pbr_texture(row.tex, "albedo", row.get("dir", Scenery.W1_PBR_DIR)) if row.tex != "" else null
	if scan == null:
		return tint.clamp()
	var image := scan.get_image()
	if image.is_compressed():
		image.decompress()
	image.resize(1, 1, Image.INTERPOLATE_LANCZOS)
	return (image.get_pixel(0, 0).srgb_to_linear() * tint.srgb_to_linear()).linear_to_srgb().clamp()
