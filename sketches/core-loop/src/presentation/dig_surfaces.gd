extends RefCounted

# The Dig's finishes, apart from its scenery: an enemy camp of the Dig also stands in a park of world 1, and reading
# the whole scenery script for this table would stop the ride there for half a second.
const BASALT_CLIFF_SHADER := preload("res://assets/park/basalt_cliff.gdshader")
const NB3_W2_PBR := {
	"moab_stone": {"prefix": "nb3_w2_basalt_strata", "tile": 17.0, "normal": 0.85, "rough": 0.92, "metal": 0.0, "tint": Color(1.16, 1.12, 1.06), "world": true},
	"copper_stone": {"prefix": "nb3_w2_basalt_strata", "tile": 17.0, "normal": 0.92, "rough": 0.86, "metal": 0.04, "tint": Color(1.14, 1.12, 1.08), "world": true},
	"basalt_stone": {"prefix": "nb3_w2_basalt_strata", "tile": 16.0, "normal": 0.96, "rough": 0.90, "metal": 0.02, "tint": Color(1.10, 1.12, 1.16), "world": true},
	"basalt_columns": {"prefix": "w2_basalt_columns", "tile": 2.4, "normal": 1.05, "rough": 0.90, "metal": 0.02, "tint": Color(0.92, 0.96, 1.04), "world": false},
	"basalt_hex": {"prefix": "w2_basalt_hex", "tile": 2.6, "normal": 0.96, "rough": 0.88, "metal": 0.02, "tint": Color(0.92, 0.96, 1.04), "world": false},
	"timber_strut": {"prefix": "nb3_w2_timber_shoring", "tile": 2.4, "normal": 0.92, "rough": 0.86, "metal": 0.16, "tint": Color(0.90, 1.06, 1.40), "world": false, "grain": "plank"},
	"timber_post": {"prefix": "w2_timber_post", "tile": 3.0, "normal": 0.96, "rough": 0.84, "metal": 0.04, "tint": Color(0.95, 1.12, 1.50), "world": false, "grain": "vertical"},
	"timber_beam": {"prefix": "w2_timber_beam", "tile": 3.0, "normal": 0.96, "rough": 0.84, "metal": 0.04, "tint": Color(0.95, 1.12, 1.50), "world": false, "grain": "horizontal"},
	"quarry_iron": {"prefix": "nb3_w2_quarry_iron", "tile": 2.2, "normal": 0.90, "rough": 0.84, "metal": 0.42, "tint": Color(1.06, 1.05, 1.04), "world": false},
}

static var _basalt_cliff: ShaderMaterial = null


static func reset_for_tests() -> void:
	_basalt_cliff = null


static func _reset() -> void:
	reset_for_tests()


static func basalt_cliff_material() -> ShaderMaterial:
	if _basalt_cliff == null:
		_basalt_cliff = ShaderMaterial.new()
		_basalt_cliff.shader = BASALT_CLIFF_SHADER
		# Plates of it burst out of a wall.
		_basalt_cliff.set_shader_parameter("lens_fade", Vector2(-1.0, 0.0))
	return _basalt_cliff
