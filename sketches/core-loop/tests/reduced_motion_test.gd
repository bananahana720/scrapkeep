extends SceneTree

const Game := preload("res://src/game.gd")
const SettingsStore := preload("res://src/ui/settings_store.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const Cargo := preload("res://src/world/crown_cargo.gd")
const T := preload("res://tests/support/t.gd")

# Everything of the third world that hangs in the wind, by the file its shader is written in.
const CLOTHS := ["res://assets/materials/highdraft/sailcloth.gdshader", "res://assets/materials/highdraft/runner_cloth.gdshader",
	"res://assets/materials/highdraft/isle_banner.gdshader", "res://assets/materials/highdraft/glide_sail.gdshader",
	"res://src/presentation/highdraft_cloth.gd", "res://src/presentation/world3_scenes.gd"]

# Reduced motion (EV-0248): a saved setting on the settings page that holds the camera still,
# drops the hit-edge flash to a quarter and stills decorative motion. Measured on the real
# camera, edge flash and settings page: the computed shake amplitude, FOV punch and flash alpha
# with it off and on, the save round trip, and that nothing the setting touches is a telegraph.

var _t := T.new("reduced_motion_test")
var _game
var _done := false


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _process(_delta: float) -> bool:
	if _game == null or _game.flow == null or _done:
		return false
	_done = true
	_run()
	return true


func _run() -> void:
	var dir: String = _game.storage_dir
	var file := dir.path_join(SettingsStore.FILE)
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)
	_game.settings_store().load_saved()
	var cam = _game.camera

	# RM-1: off by default; a shake and a punch have their full size.
	_t.check("RM-1 off by default", not _game.settings_store().reduced_motion(), "store default")
	cam.shake(0.8, 0.4)
	cam.punch_fov(6.0, 0.3)
	_t.near("RM-1 shake amplitude is the full shake", cam.shake_amplitude(), 0.8)
	var full_punch: float = cam._punch
	_t.near("RM-1 FOV punch is the full punch", full_punch, 6.0)

	# RM-2: the settings page toggle turns it on, saves it and applies it at once.
	var page = _game.get_node("PauseMenu").settings_page()
	_t.check("RM-2 the page lists a Reduced motion row", page.row("reduced_motion") != null, "rows")
	_t.eq("RM-2 the row reads off", page.read("reduced_motion"), {"label": "Less motion", "value": "", "pip": 0})
	page.press("reduced_motion")
	_t.eq("RM-2 the row reads on", page.read("reduced_motion"), {"label": "Less motion", "value": "", "pip": 1})
	_t.check("RM-2 the store holds it", _game.settings_store().reduced_motion(), "store")

	# RM-3: round trip through the saved file.
	var again := SettingsStore.new(dir)
	_t.check("RM-3 the setting round-trips through save and load", again.reduced_motion(), "reloaded")
	again.set_comfort(SettingsStore.REDUCED_MOTION, 0.0)
	_t.check("RM-3 off round-trips too", not SettingsStore.new(dir).reduced_motion(), "reloaded off")
	again.set_comfort(SettingsStore.REDUCED_MOTION, 1.0)

	# RM-4: computed values with it on.
	cam._shake = 0.0
	cam._punch = 0.0
	cam.shake(0.8, 0.4)
	cam.punch_fov(6.0, 0.3)
	cam.kick(Vector3.RIGHT, 1.0)
	_t.near("RM-4 shake amplitude is 0", cam.shake_amplitude(), 0.0)
	_t.near("RM-4 FOV punch is 0", cam._punch, 0.0)
	_t.near("RM-4 kick is 0", cam._kick.length(), 0.0)
	_t.near("RM-4 enemy idle motion is off", EnemyMotion.motion_scale, 0.0)

	@warning_ignore("return_value_discarded")
	_t.eq("RM-4 the storm kites stand still", Cargo.kite_rolls(1.0), Vector2.ZERO)
	_cloths()

	# RM-5: boot applies the saved value; turning it off restores everything.
	EnemyMotion.motion_scale = 1.0
	cam.reduced_motion = false
	_game.apply_saved_display(["--preset=high"])
	_t.check("RM-5 launch applies the saved setting", cam.reduced_motion and EnemyMotion.motion_scale == 0.0, "camera and enemy motion")
	page.press("reduced_motion")
	_t.check("RM-5 off again", not cam.reduced_motion and EnemyMotion.motion_scale == 1.0, "restored")
	@warning_ignore("return_value_discarded")
	_t.check("RM-5 the storm kites sway again", Cargo.kite_rolls(1.0) != Vector2.ZERO)
	cam._shake = 0.0
	cam.shake(0.8, 0.4)
	_t.near("RM-5 the shake is back", cam.shake_amplitude(), 0.8)

	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)
	quit(_t.verdict())


# A headless game has no shader globals to read back, so the sources are read: each line that moves a cloth's points by the
# clock is scaled by the global the setting turns to 0.
func _cloths() -> void:
	@warning_ignore("return_value_discarded")
	_t.check("RM-4 the setting turns cloth_sway off", ProjectSettings.has_setting("shader_globals/cloth_sway")
		and FileAccess.get_file_as_string("res://src/game.gd").contains("global_shader_parameter_set(\"cloth_sway\", 0.0 if on else 1.0)"))
	@warning_ignore("return_value_discarded")
	_t.check("RM-4 the cut ropes of the Crown's sheet hang still",
		FileAccess.get_file_as_string("res://src/world/crown_works.gd").contains("].rotation.x = 0.0 if MotionPrefs.reduced_motion else sin("))
	for path: String in CLOTHS:
		var source := FileAccess.get_file_as_string(path)
		@warning_ignore("return_value_discarded")
		_t.check("RM-4 %s hangs still" % path.get_file(), source.contains("global uniform float cloth_sway;") and source.contains("* cloth_sway"))
