extends SceneTree

const T := preload("res://tests/support/t.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const ClassCard := preload("res://src/ui/class_card.gd")
const Icons := preload("res://src/ui/icons.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const PORTRAITS := {"pylon_engineer": "cls_sable", "runner_gunner": "cls_rivet", "demolitions_caster": "cls_kest",
	"tarn": "cls_tarn", "tally": "cls_tally", "remembered_cannon": "cls_cannon", "line_splicer": "cls_patch"}
const NEW_GLYPHS := {"cls_tarn": "cross", "cls_tally": "square", "cls_cannon": "lane", "cls_patch": "wave"}
const SIDE := 28


func _initialize() -> void:
	var t := T.new("class_portraits_test")
	t.eq("canonical registry unchanged", Icons.IDS.size(), 70)
	for id in NEW_GLYPHS:
		t.check("extra " + id, Icons.EXTRA.has(id) and not Icons.IDS.has(id), "later portrait stays outside IDS")
		t.eq("fallback " + id, Icons.glyph_of(id), NEW_GLYPHS[id])
	var hashes := {}
	var classes := ClassDef.all()
	t.eq("seven portraits", classes.size(), PORTRAITS.size())
	for def in classes:
		var id := Icons.class_icon_id(def.id)
		t.eq("mapping " + def.id, id, PORTRAITS.get(def.id, ""))
		var path := Icons.ICON_DIR + id + ".svg"
		t.check("file " + id, FileAccess.file_exists(path), path)
		var texture := Icons.texture(id)
		t.check("texture " + id, texture != null and Icons.from_file(id), "SVG loaded, no procedural fallback")
		var card := ClassCard.new(def)
		var heading := card.name_label().get_parent()
		var name_color := card.name_label().get_theme_color("font_color")
		var dim := Color(0.78, 0.78, 0.78)
		t.check("another pilot has focus " + id, UiTokens.contrast(name_color * dim, ClassCard.STOCK * dim) >= 4.5,
			"the dimmed pilot name is still legible")
		var glyph: TextureRect = heading.find_children("*", "TextureRect", false, false).front()
		t.check("card " + id, glyph.texture == texture and glyph.modulate == Color.WHITE
			and glyph.custom_minimum_size.x >= SIDE and glyph.custom_minimum_size.y >= SIDE,
			"portrait keeps its colours and minimum 28 px size")
		card.set_locked(true, "Find the cage")
		var lock = heading.get_children().filter(func(item): return item is ClassCard.LockGlyph).front()
		var room: Vector2 = heading.get_combined_minimum_size()
		t.check("locked " + id, not lock.visible and not glyph.visible and card.trace() != "",
			"an empty slot shows the owner's trace, no portrait and no lock")
		card.set_locked(false)
		t.check("free again " + id, glyph.visible and glyph.texture == texture and card.trace() == ""
			and heading.get_combined_minimum_size().y == room.y, "the portrait is back and the name kept its height")
		card.free()
		var image := Image.new()
		var error := image.load_svg_from_buffer(FileAccess.get_file_as_bytes(path), float(SIDE) / Icons.SIZE)
		if t.check("raster " + id, error == OK and image.get_width() == SIDE and image.get_height() == SIDE, "28 px SVG raster"):
			var digest := HashingContext.new()
			digest.start(HashingContext.HASH_SHA256)
			digest.update(image.get_data())
			hashes[id] = digest.finish().hex_encode()
	t.eq("seven raster hashes", hashes.size(), PORTRAITS.size())
	var ids := hashes.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			t.check("distinct %s / %s" % [ids[i], ids[j]], hashes[ids[i]] != hashes[ids[j]], "28 px pixel SHA-256 differs")
	quit(t.verdict())
