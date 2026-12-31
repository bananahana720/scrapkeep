extends RefCounted


# One family everywhere. Figures come from its even-width set, so a changing number stands still.
const BOLD_PATH := "res://assets/fonts/BarlowSemiCondensed-Bold.ttf"
# Letters the family lacks, then the pips and shapes neither has.
const SPARE_PATH := "res://assets/fonts/NotoSans-Bold.ttf"
const MARKS_PATH := "res://assets/fonts/NotoSansMono-Bold.ttf"
const HANDWRITING_PATH := "res://assets/fonts/Kalam-Regular.ttf"
const FIGURES := "figures"
const HAND_FACES := [
	{"words": BOLD_PATH, "numbers": FIGURES},
	{"words": BOLD_PATH, "numbers": FIGURES},
	{"words": BOLD_PATH, "numbers": FIGURES},
	{"words": BOLD_PATH, "numbers": FIGURES},
]

static var _faces := {}


static func bold() -> Font:
	return _face(BOLD_PATH)


static func mono() -> Font:
	return _face(FIGURES)


# What somebody wrote with a pencil. Never for a sign or a menu.
static func handwriting() -> Font:
	return _face(HANDWRITING_PATH)


static func face(hand: int, numbers := false) -> Font:
	return _face(HAND_FACES[hand]["numbers" if numbers else "words"])


# A face that belongs to one maker (makers.gd), by its file. Letters it lacks come from the spare one.
static func face_at(path: String) -> Font:
	if not _faces.has(path):
		var out := FontVariation.new()
		out.base_font = _load(path)
		out.fallbacks = [_face(SPARE_PATH), _face(MARKS_PATH)]
		_faces[path] = out
	return _faces[path]


static func reset_for_tests() -> void:
	_faces.clear()


static func _face(path: String) -> Font:
	if not _faces.has(path):
		_faces[path] = _family(path == FIGURES) if path in [BOLD_PATH, FIGURES] else _load(path)
	return _faces[path]


static func vendored() -> bool:
	for path in [BOLD_PATH, SPARE_PATH, MARKS_PATH, HANDWRITING_PATH]:
		if _face(path) == ThemeDB.fallback_font:
			return false
	return true


static func _family(figures: bool) -> Font:
	var base := _load(BOLD_PATH)
	if base == ThemeDB.fallback_font:
		return base
	var out := FontVariation.new()
	out.base_font = base
	out.fallbacks = [_face(SPARE_PATH), _face(MARKS_PATH)]
	if figures:
		out.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
	return out


static func _load(path: String) -> Font:
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Font:
			return res
	return ThemeDB.fallback_font


static func width(text: String, font_size: int, numbers := false) -> float:
	var font := mono() if numbers else bold()
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
