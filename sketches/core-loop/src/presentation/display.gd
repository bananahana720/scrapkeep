extends RefCounted

const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Comfort := preload("res://src/core/comfort.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const CliFlags := preload("res://src/core/cli_flags.gd")
const AppShell := preload("res://src/core/app_shell.gd")

var frame_smoothing := true
var wide_picture := true
var _game


func _init(game) -> void:
	_game = game


func apply_saved_display(args: Array = []) -> void:
	var launch: Array = args if not args.is_empty() else Array(CliFlags.args())
	var saved = _game.settings_store()
	if not launch.any(func(arg): return String(arg).begins_with("--preset=") and GraphicsPreset.PRESETS.has(String(arg).trim_prefix("--preset="))):
		set_quality(saved.quality())
	if launches_fullscreen(saved.fullscreen(), Array(CliFlags.args(true))):
		set_fullscreen(true)
	set_reduced_motion(saved.reduced_motion())
	set_reduce_flashes(saved.reduce_flashes())
	set_frame_smoothing(saved.frame_smoothing())
	set_wide_picture(saved.wide_picture())


func set_quality(level: int) -> void:
	var preset := "low" if level == 1 else "high"
	if GraphicsPreset.current != preset:
		GraphicsPreset.apply(preset)


static func set_motion_statics(on: bool) -> void:
	Comfort.reduced_motion = on
	preload("res://src/presentation/spillway_scenery.gd").set_water_calm(on)


func set_reduced_motion(on: bool) -> void:
	set_motion_statics(on)
	if is_instance_valid(WorldFx.current):
		WorldFx.current.set_quality(WorldFx.current.low, on)
	if _game.presentation != null and _game.presentation.get("juice") != null:
		_game.presentation.juice.set_reduced_motion(on)


func set_reduce_flashes(on: bool) -> void:
	FlashGuard.on = on
	if _game.is_inside_tree():
		for p in _game.get_tree().get_nodes_in_group(FxLibrary.HEAT_GROUP):
			FxLibrary.set_heat(p)


func set_frame_smoothing(on: bool) -> void:
	frame_smoothing = on
	var smooth: bool = on and not _game.test_mode and not AppShell.headless()
	for raw in CliFlags.values_of("--smoothing=", true):
		if raw == "0" or raw == "1":
			smooth = raw == "1"
	_smooth(smooth)


func set_wide_picture(on: bool) -> void:
	wide_picture = on
	if not _game.is_inside_tree():
		return
	var window: Window = _game.get_tree().root
	if not window.size_changed.is_connected(_fit_picture):
		window.size_changed.connect(_fit_picture)
	_fit_picture()


func _fit_picture() -> void:
	var window: Window = _game.get_tree().root
	var fill := wide_fills(wide_picture, not _game.test_mode and not AppShell.headless(), Array(CliFlags.args(true)), window.size)
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND if fill else Window.CONTENT_SCALE_ASPECT_KEEP


static func wide_fills(wish: bool, played_window: bool, args: Array, size: Vector2i) -> bool:
	var fill := wish and played_window
	for arg in args:
		if arg == "--wide=0" or arg == "--wide=1":
			fill = arg == "--wide=1"
	return fill and size.y > 0 and size.x * 9 > size.y * 16


func _smooth(on: bool) -> void:
	if not _game.is_inside_tree() or _game.get_tree().physics_interpolation == on:
		return
	_game.get_tree().physics_interpolation = on
	Engine.physics_jitter_fix = 0.0 if on else float(ProjectSettings.get_setting("physics/common/physics_jitter_fix", 0.5))
	_game.reset_physics_interpolation()


func set_fullscreen(on: bool) -> void:
	if AppShell.headless():
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)


# quirk: Godot consumes --windowed before user args reach GDScript, so --fullscreen=0 overrides the saved setting.
func launches_fullscreen(wanted: bool, args: Array) -> bool:
	if "--fullscreen=0" in args or "--fullscreen=1" in args:
		return args.rfind("--fullscreen=1") > args.rfind("--fullscreen=0")
	if _game.test_mode or CliFlags.has_flag("--self-play", true):
		return false
	return wanted


func toggle_interpolation() -> bool:
	_smooth(not interpolating())
	return interpolating()


func interpolating() -> bool:
	return _game.get_tree().physics_interpolation
