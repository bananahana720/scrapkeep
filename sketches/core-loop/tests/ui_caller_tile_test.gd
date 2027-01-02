extends SceneTree

const T := preload("res://tests/support/t.gd")
const Lore := preload("res://src/core/lore_rows.gd")
const Tile := preload("res://src/ui/caller_tile.gd")
const Palette := preload("res://src/core/palette.gd")
const Icons := preload("res://src/ui/icons.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

# The caller's plate beside the speech bubble (caller_tile.gd): one glance says who is on the
# line.
#   W1  every named caller has a look, and the four kinds of hands are told apart by shape:
#       Moss is the hatch, a site crew a keeper's plate, Brindle a Fleet plate, the Mind the works.
#   W2  no two named callers share a colour and a mark.
#   M1  each machine that talks (fleet_) has an outline of its own: an mch_ file no other caller or
#       other sign uses, and no two of those pictures alike.
#   P1  a pilot's plate wears the pilot's own colour and emblem.
#   P2  a pilot answers to their name ("sable") as well as their class id; Sable's plate wears her
#       screen colour, not mint (class_def.gd SABLE_SCREEN).
#   U1  a caller nobody drew stays down, so the bubble keeps the name in its words.
#   V1  the plate babbles for as long as the voice lasts and no longer.
#   S1  keeper and hatch share the rounded plate, the works' is a lozenge, and Brindle's is the Fleet's
#       scrap_frame hand plate.
#   C1  clear takes it down.

# Two pictures this far on top of each other (shared area over joined area) read as one.
const ALIKE := 0.6
const MASK_SIDE := 64

var _t := T.new("ui_caller_tile_test")


class Pilot:
	var id := ""
	var display_name := ""
	var color := Color.WHITE

	func _init(pilot_id: String, pilot_name: String, pilot_color: Color) -> void:
		id = pilot_id
		display_name = pilot_name
		color = pilot_color


func _initialize() -> void:
	var tile = Tile.new()
	root.add_child(tile)
	tile.pilots = [Pilot.new("tarn", "Tarn", Palette.RUST), Pilot.new("pylon_engineer", "Sable", Palette.ARC)]

	var cast := Tile.new()
	cast.pilots = ClassDef.all()
	var missing: Array = Lore.SPEAKERS.keys().filter(func(id): return cast.look_of(id).is_empty())
	_t.eq("Every radio voice has a visible caller", missing, [])
	cast.free()
	var hands := {}
	var seen := {}
	var twins := ""
	for id in Tile.CALLERS:
		var look: Dictionary = tile.look_of(id)
		hands[id] = String(look.get("hands", ""))
		var key := "%s/%s" % [look.get("icon", ""), Color(look.get("color", Color.BLACK)).to_html()]
		if seen.has(key):
			twins = "%s and %s" % [seen[key], id]
		seen[key] = id
	_t.check("W1 whose hands a caller is shows in the plate's shape", hands.get("moss") == "hatch" and hands.get("pump_crew") == "keeper"
			and hands.get("brindle") == "fleet" and hands.get("mind") == "works" and not hands.values().has(""), str(hands))
	_t.check("W2 no two named callers share a colour and a mark", twins == "", twins)

	var wearers := {}
	for id: String in Tile.CALLERS:
		var icon := String(tile.look_of(id).get("icon", ""))
		wearers[icon] = int(wearers.get(icon, 0)) + 1
	var borrowed: Array[String] = []
	var masks := {}
	for id: String in Tile.CALLERS:
		if not id.begins_with("fleet_"):
			continue
		var icon := String(tile.look_of(id).get("icon", ""))
		if not (icon.begins_with("mch_") and Icons.from_file(icon) and wearers[icon] == 1 and not Icons.IDS.has(icon)
				and not Icons.IDS.values().has(icon) and not Icons.EXTRA.has(icon) and not Icons.EXTRA.values().has(icon)):
			borrowed.append("%s wears %s" % [id, icon])
		masks[id] = _mask(icon)
	var worst := 0.0
	var closest := ""
	var machines: Array = masks.keys()
	for i in machines.size():
		for j in range(i + 1, machines.size()):
			var first: PackedByteArray = masks[machines[i]]
			var second: PackedByteArray = masks[machines[j]]
			var overlap := _overlap(first, second)
			if overlap > worst:
				worst = overlap
				closest = "%s and %s %.2f" % [machines[i], machines[j], overlap]
	@warning_ignore("return_value_discarded")
	_t.check("M1 every machine that talks has its own drawn sign", machines.size() == 6 and borrowed.is_empty(), "%d machines %s" % [machines.size(), borrowed])
	@warning_ignore("return_value_discarded")
	_t.check("M1 no two machines' pictures are alike", worst < ALIKE, "closest %s" % closest)

	var tarn: Dictionary = tile.look_of("tarn")
	_t.check("P1 a pilot's plate wears the pilot's colour and emblem", tarn.get("hands") == "keeper" and tarn.get("color") == Palette.RUST
			and tarn.get("icon") == Icons.class_icon_id("tarn"), str(tarn))

	var sable: Dictionary = tile.look_of("sable")
	_t.check("P2 a pilot answers to their name as well as their class", sable == tile.look_of("pylon_engineer") and sable.get("color") == ClassDef.SABLE_SCREEN
			and sable.get("icon") == Icons.class_icon_id("pylon_engineer"), str(sable))

	var up: bool = tile.present("nobody_drew_this", "Nobody", 2.0)
	_t.check("U1 a caller nobody drew stays down", not up and not tile.visible and tile.speaker == "", "up %s" % up)

	up = tile.present("brindle", "Brindle", 1.0)
	var at_once: bool = tile.talking()
	tile._process(0.5)
	var midway: bool = tile.talking()
	tile._process(0.6)
	_t.check("V1 the plate babbles while the voice lasts and no longer", up and tile.visible and at_once and midway and not tile.talking()
			and tile.hands() == "fleet", "at once %s, midway %s, after %s" % [at_once, midway, tile.talking()])

	var outlines := {}
	for whose in ["keeper", "hatch", "works"]:
		outlines[whose] = tile._plate(whose).size()
	var fleet: Array = tile._framed.map(func(box): return box.hand)
	_t.check("S1 keeper and hatch share the rounded plate, the works' lozenge is its own, and Brindle's is the Fleet's hand",
		outlines["keeper"] == outlines["hatch"] and outlines["works"] != outlines["keeper"] and fleet == [UiTokens.Hand.FLEET, UiTokens.Hand.FLEET],
		"%s fleet %s" % [outlines, fleet])

	tile.clear()
	_t.check("C1 clear takes it down", not tile.visible and tile.hands() == "" and not tile.talking(), "")
	var code: int = _t.verdict()
	tile.free()
	quit(code)


# Which pixels of a sign are drawn.
func _mask(icon: String) -> PackedByteArray:
	var image: Image = Icons.texture(icon).get_image()
	image.resize(MASK_SIDE, MASK_SIDE)
	var mask := PackedByteArray()
	for y in MASK_SIDE:
		for x in MASK_SIDE:
			@warning_ignore("return_value_discarded")
			mask.append(1 if image.get_pixel(x, y).a > 0.5 else 0)
	return mask


func _overlap(first: PackedByteArray, second: PackedByteArray) -> float:
	var shared := 0
	var joined := 0
	for i in first.size():
		shared += first[i] & second[i]
		joined += first[i] | second[i]
	return float(shared) / maxi(joined, 1)
