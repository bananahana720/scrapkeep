extends RefCounted

const SourceScan := preload("res://tests/support/source_scan.gd")

const OWNER := "res://src/presentation/display.gd"
const DISPLAY_WRITE := "\\bphysics_interpolation\\s*=(?!=)|\\bwindow_set_mode\\s*\\(|\\bcontent_scale_aspect\\s*=(?!=)|\\bEngine\\s*\\.\\s*physics_jitter_fix\\s*=(?!=)|\\bset_physics_interpolation_enabled\\s*\\(|\\bset_content_scale_aspect\\s*\\(|\\bset_physics_jitter_fix\\s*\\(|\\bset(?:_deferred)?\\s*\\(\\s*&?[\"'](?:physics_interpolation|content_scale_aspect|physics_jitter_fix)[\"']"
const WRITES := [
	"_game.get_tree().physics_interpolation = on",
	"\tget_tree().physics_interpolation=true",
	"DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)",
	"window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND",
	"Engine.physics_jitter_fix = 0.0",
	"get_tree().set_physics_interpolation_enabled(on)",
	"window.set_content_scale_aspect(Window.CONTENT_SCALE_ASPECT_EXPAND)",
	"Engine.set_physics_jitter_fix(0.0)",
	"get_tree().set(\"physics_interpolation\", on)",
	"window.set_deferred(\"content_scale_aspect\", aspect)",
	"Engine.set(&\"physics_jitter_fix\", 0.0)",
	"window.set('content_scale_aspect', aspect)",
]
const READS := [
	"if _game.get_tree().physics_interpolation == on:",
	"var on := get_tree().physics_interpolation",
	"if window.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_KEEP:",
	"var jitter := Engine.physics_jitter_fix",
	"var mode := DisplayServer.window_get_mode()",
	"reset_physics_interpolation()",
	"get_tree().is_physics_interpolation_enabled()",
	"window.get_content_scale_aspect()",
	"Engine.get_physics_jitter_fix()",
	"get_tree().get(\"physics_interpolation\")",
]


func run(t) -> void:
	t.eq("the only script under src that writes display window, aspect or interpolation state is the owner",
		SourceScan.matching(t, ["res://src"], DISPLAY_WRITE), [OWNER])
	var caught: Array[String] = []
	for line in WRITES:
		if not SourceScan.search(t, line, DISPLAY_WRITE).is_empty():
			caught.append(line)
	t.eq("the pattern catches every way a script writes display state", caught, WRITES)
	var missed: Array[String] = []
	for line in READS:
		if not SourceScan.search(t, line, DISPLAY_WRITE).is_empty():
			missed.append(line)
	t.eq("the pattern passes reads and equality checks", missed, [])
