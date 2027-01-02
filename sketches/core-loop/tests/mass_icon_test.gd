extends SceneTree
# guards: src/ui/class_kit.gd slot_verb _shared

const Icons := preload("res://src/ui/icons.gd")

# The cog means money and nothing else: in the UI files that once drew it for mass
# too, res_scrap stands only where cogs are meant and res_mass stands where mass is meant.

# file: the lines that may name res_scrap (cogs) and the lines that must name res_mass.
const FILES := {
	"res://src/ui/hud.gd": {
		"cog": [],
		"mass": [],
	},
	# Armour is the plates bolted round the health dial, there or gone, and no picture.
	"res://src/ui/ball_gauge.gd": {
		"cog": [],
		"mass": ["const PLATES := "],
	},
	"res://src/ui/growth_sheet.gd": {
		"cog": ['draw_texture_rect(Icons.texture("res_scrap"), Rect2(rect.get_center()'],
		"mass": ['"scrap": {"at": Vector2(90.0, 84.0), "icon": "res_mass"'],
	},
	"res://src/ui/callouts.gd": {
		"cog": [],
		"mass": ['"callout_scrap": {"before": ["res_mass"]'],
	},
}

var _failures := 0


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _initialize() -> void:
	for path in FILES:
		var text := FileAccess.get_file_as_string(path)
		var allowed: Array = FILES[path]["cog"]
		var stray: Array[String] = []
		for line in text.split("\n"):
			if line.contains("res_scrap") and not allowed.any(func(want): return line.contains(want)):
				stray.append(line.strip_edges())
		var missing: Array = (allowed + FILES[path]["mass"]).filter(func(want): return not text.contains(want))
		_report("cog only for cogs: " + path.get_file(), text != "" and stray.is_empty() and missing.is_empty(),
			"res_scrap outside a cog context %s; expected lines missing %s" % [stray, missing])

	var mass := Icons.glyph_of("res_mass")
	_report("mass has its own glyph", mass != Icons.glyph_of("res_scrap") and mass != Icons.glyph_of("res_heft")
			and Icons.texture("res_mass").get_width() > 0 and Icons.from_file("res_mass"),
		"res_mass %s, res_scrap %s, res_heft %s, SVG loaded %s" % [mass, Icons.glyph_of("res_scrap"), Icons.glyph_of("res_heft"), Icons.from_file("res_mass")])

	print("mass_icon_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	quit(0 if _failures == 0 else 1)
