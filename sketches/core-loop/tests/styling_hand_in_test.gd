extends SceneTree

const Game := preload("res://src/game.gd")
const Parts := preload("res://src/build/parts.gd")
const FlourishPlayer := preload("res://src/presentation/flourish_player.gd")
const Groups := preload("res://src/core/groups.gd")
const T := preload("res://tests/support/t.gd")

const BOLD := "res://assets/fonts/NotoSans-Bold.ttf"
const MONO := "res://assets/fonts/NotoSansMono-Bold.ttf"
const TOP_END := 0.14
const TOASTS := Vector2(0.15, 0.29)
const PROMPTS_TOP := 0.62

var _t := T.new("styling_hand_in_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	await process_frame
	await process_frame
	_damage_numbers()
	_launch_take()
	_flourish()
	_title_intro()
	_banner()
	_machine_words()
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


func _font_path(control: Control) -> String:
	if not control.has_theme_font_override("font"):
		return "<no font override>"
	return control.get_theme_font("font").resource_path


func _damage_numbers() -> void:
	var numbers = _game.hud.damage_numbers
	var mono: Font = load(MONO)
	for size in [22, 30, 60]:
		_t.eq("a damage number of size %d is measured in the mono face" % size, numbers._text_width({"value": 123.0}, size),
			mono.get_string_size("123", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)


func _launch_take() -> void:
	var take = _game.launch_take
	var word: Label = take._word
	_t.eq("the launch word wears the bold face", _font_path(word), BOLD)
	_t.eq("the launch word keeps its size", word.get_theme_font_size("font_size"), 96)
	take._dress_word("impact_driver")
	var glyph: TextureRect = take._glyph
	var icon: String = "cat_" + Parts.def("impact_driver").icon_category
	_t.check("the taken part's glyph shows", glyph.visible)
	_t.eq("the taken part's glyph is its family's icon file", glyph.texture.resource_path if glyph.texture != null else "", "res://assets/icons/%s.svg" % icon)
	_t.eq("an icon from a file is drawn untinted", glyph.modulate, Color(1.0, 1.0, 1.0, 1.0))
	take._dress_word("")
	_t.check("a wordless take hides the glyph", not glyph.visible)


func _flourish() -> void:
	var flourish = _game.presentation.flourish
	var label: Label = flourish._label("PIN", 30, Color.WHITE)
	_t.eq("a flourish word wears the bold face", _font_path(label), BOLD)
	_t.eq("a flourish word keeps its size", label.get_theme_font_size("font_size"), 30)
	label.free()
	var screen: Vector2 = flourish._screen()
	var box := Control.new()
	box.custom_minimum_size = Vector2(100.0, 40.0)
	flourish._seat(box, Vector2(10.0, -1000.0))
	_t.near("a flourish piece seated high stops under the toasts band", box.position.y, screen.y * TOASTS.y + 2.0, 0.001)
	flourish._seat(box, Vector2(10.0, 100000.0))
	_t.near("a flourish piece seated low stops above the prompts band", box.position.y,
		screen.y * PROMPTS_TOP - 8.0 * flourish._scale() - 2.0 - 40.0, 0.001)
	box.free()
	var avoid := Control.new()
	avoid.size = Vector2(10.0, 4.0)
	avoid.position = Vector2(screen.x * 0.9, screen.y * PROMPTS_TOP - 5.0)
	avoid.add_to_group(Groups.FLOURISH_AVOID)
	root.add_child(avoid)
	_t.near("a box to avoid just above the prompts band narrows the column", flourish._avoid_right(),
		avoid.position.x - FlourishPlayer.AVOID_GAP * flourish._scale(), 0.001)
	avoid.position.y = screen.y * PROMPTS_TOP + 1.0
	_t.eq("a box inside the prompts band leaves the column alone", flourish._avoid_right(), INF)
	avoid.free()


func _title_intro() -> void:
	var intro = _game.presentation.title_stage.intro
	var label: Label = intro._label("PIN", 30, Color.WHITE)
	_t.eq("a title intro word wears the bold face", _font_path(label), BOLD)
	label.free()


func _banner() -> void:
	var banner = _game.presentation.banner
	var screen: Vector2 = banner._screen()
	_t.near("the banner rests at the top of the toasts band", banner.rest_position().y, screen.y * TOASTS.x, 0.001)


func _machine_words() -> void:
	var fx = _game.presentation.machine_fx
	var cam: Camera3D = fx.get_viewport().get_camera_3d()
	if not _t.check("a camera draws the run", cam != null):
		return
	var view: Vector2 = fx.get_viewport().get_visible_rect().size
	var label := Label3D.new()
	label.font_size = 64
	label.pixel_size = 0.01
	var slot := {"node": label}
	var probe := cam.project_position(view * 0.5, 20.0)
	var px_per_m := cam.unproject_position(probe + cam.global_basis.y).distance_to(cam.unproject_position(probe))
	var half := label.font_size * label.pixel_size * px_per_m * 0.5
	var poking := cam.project_position(Vector2(view.x * 0.5, view.y * TOP_END + half - 2.0), 20.0)
	var pushed: Vector3 = fx._below_top(slot, poking, 1.0)
	_t.near("a machine word that pokes into the top band is pushed down to its edge", cam.unproject_position(pushed).y - half, view.y * TOP_END, 0.5)
	var clear := cam.project_position(Vector2(view.x * 0.5, view.y * TOP_END + half + 2.0), 20.0)
	_t.check("a machine word clear of the top band stays put", fx._below_top(slot, clear, 1.0).is_equal_approx(clear))
	label.free()
