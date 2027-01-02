extends Node

const HighdraftFx := preload("res://src/presentation/highdraft_fx.gd")
const DriverCache := preload("res://src/core/driver_cache.gd")
const Patience := preload("res://src/core/patience.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const WorkerRest := preload("res://src/core/worker_rest.gd")
const Palette := preload("res://src/core/palette.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const SHADER := preload("res://src/presentation/launch_take.gdshader")
const RewardGates := preload("res://src/build/reward_gates.gd")
const Icons := preload("res://src/ui/icons.gd")

enum { IDLE, WIND, COVER, HOLD, REVEAL }

const WIND_S := 0.45
const COVER_S := 0.24
const HOLD_MIN_S := 0.1
const WAIT_WORDS_S := 0.6
const HOLD_MAX_S := 1.5
const REVEAL_S := 0.34
# Between two parks: how many pictures of the new park are drawn under the cover, and how much one slow picture counts.
const FLIGHT_DRAWS := 0
const LONGEST_FLIGHT_FRAME_S := 0.1
const SPIN_RATE := 0.9
const WORD := "FWOOSH!"
const LAYER := 120

signal covered
signal finished
signal settling_changed

# Driver caches are specific to this machine. A burst of slow surface builds
# calls for a full warm pass, even when every resource was loaded from disk.
# A busy machine draws slowly too. The engine writes its pipeline file again only
# after megabytes of pipelines it did not have, however busy the machine is. The driver
# may have known them all, so a cover that waits for this reason alone goes on as soon
# as nothing is left on the worker threads (`workers_rest`).
const COLD_DRAW_US := 200000
# The file is written off the frame, so after a slow draw the cover stays for this many draws.
const DOUBT_DRAWS := 4
const QUIET_DRAWS := 4
# On a first start the driver still builds shaders on all its threads when the park is drawn, and play would stutter for
# seconds. The cover waits for that too, but on a slow computer never longer than this in real time.
const SHADERS_MAX_S := 60.0
var settling := false
var driver_busy := Callable()
# A view that never settles must not keep the player out of the game for good. Letting go
# while shaders compile turns the moving cover into one frame that stands for all of them.
var _patience := Patience.new()
var _busy_ms := 0
# Asked once a frame while the cover waits on a doubt. Tests put their own answer here.
var workers_rest := Callable()
var _doubt := false
var _rest: WorkerRest
var _shaders_s := 0.0
var _draw_started := 0
var _draw_total := 0
var _quiet := 0
var _cold := false
var _slow := false
var _held_draws := 0
var _driver_size := -1
var driver_file := DriverCache.path()
var first_start := false

var live := false
var force_live := false
var reduced_motion := false
# The park or the boss it leads to.
var bound_for := ""
var phase := IDLE
var shown_ms := 0
var _t := 0.0
var _on_cover := Callable()
var _ready_check := Callable()
var _cover_gate := Callable()
var _wind_s := WIND_S
var _last_menu_frame := 0
var _flight_clock := 0
var _hands_back := false
var _held_frames := 0
var _cover_s := COVER_S
var _wordless := false
var _pictured := false
var _layer: CanvasLayer
var _panel: ColorRect
var _word: Label
var _glyph: TextureRect
var _material: ShaderMaterial
var _preparation: Preparation
var _cockpit: Control


func _ready() -> void:
	name = "LaunchTake"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = LAYER
	_layer.visible = false
	add_child(_layer)
	_panel = ColorRect.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("base", Palette.SAND)
	_material.set_shader_parameter("streak", Palette.AMBER)
	_material.set_shader_parameter("ink", Palette.CHARCOAL)
	_panel.material = _material
	_layer.add_child(_panel)
	_word = Label.new()
	_word.text = WORD
	_word.set_anchors_preset(Control.PRESET_CENTER)
	_word.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_word.grow_vertical = Control.GROW_DIRECTION_BOTH
	_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_word.add_theme_font_size_override("font_size", 96)
	_word.add_theme_color_override("font_color", Palette.CHARCOAL)
	_word.add_theme_color_override("font_outline_color", Palette.AMBER)
	_word.add_theme_constant_override("outline_size", 18)
	var font: Font = UiFonts.bold()
	if font != null:
		_word.add_theme_font_override("font", font)
	_word.rotation = -0.12
	_word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_word)
	_glyph = TextureRect.new()
	_glyph.name = "PartGlyph"
	_glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glyph.visible = false
	_word.add_child(_glyph)
	_set_progress(0.0)
	set_process(false)


func prepare_swipe() -> void:
	# Canvas shaders compile on first draw. At zero progress this pixel
	# is transparent and the live input-blocking layer stays hidden.
	var sample := ColorRect.new()
	sample.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sample.size = Vector2.ONE
	sample.material = _material
	add_child(sample)
	RenderingServer.frame_post_draw.connect(sample.queue_free, CONNECT_ONE_SHOT)


func busy() -> bool:
	return phase != IDLE


func destination(row: Dictionary) -> void:
	var key := String(row.get("map", row.get("kind", "")))
	bound_for = key
	var path := "res://assets/arrival/%s.jpg" % key
	var picture := load(path) as Texture2D if live and key != "" and ResourceLoader.exists(path) else null
	_material.set_shader_parameter("destination", picture)
	_pictured = picture != null
	_material.set_shader_parameter("pictured", _pictured)
	_word.anchor_top = 0.76 if _pictured else 0.5
	_word.anchor_bottom = _word.anchor_top


func play(on_cover: Callable, wind := Callable(), ready_check := Callable(), cover_gate := Callable()) -> bool:
	return _begin(on_cover, wind, ready_check, cover_gate, 0.0 if HighdraftFx.preferred else WIND_S, false)


func play_over_flight(on_cover: Callable, cover_gate: Callable, ready_check := Callable(), flight_s := 0.0, taken_part := "") -> bool:
	var begun := _begin(on_cover, Callable(), ready_check, cover_gate, maxf(0.0, flight_s - COVER_S), true, taken_part)
	if begun and flight_s > 0.0:
		_cover_s = minf(COVER_S, flight_s)
	return begun


func _begin(on_cover: Callable, wind: Callable, ready_check: Callable, cover_gate: Callable, wind_s: float, wordless: bool, taken_part := "") -> bool:
	if busy():
		return false
	if not live:
		on_cover.call()
		finished.emit()
		return false
	reduced_motion = HighdraftFx.preferred
	_on_cover = on_cover
	_ready_check = ready_check
	_cover_gate = cover_gate
	_wind_s = wind_s
	_last_menu_frame = 0 if wordless else Time.get_ticks_usec()
	_flight_clock = 0
	_hands_back = wordless
	_held_frames = 0
	_cover_s = COVER_S
	# Between two parks the ball stays the player's, and so do the clicks that move it.
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE if wordless else Control.MOUSE_FILTER_STOP
	_cold = first_start
	_doubt = false
	_shaders_s = 0.0
	first_start = false
	_quiet = 0
	_slow = false
	_held_draws = 0
	_driver_size = DriverCache.size(driver_file)
	if not wordless and not force_live and ready_check.is_valid():
		_draw_total = _compiled()
		_watch_draws()
	var stamped := _dress_word(taken_part)
	# The comic word stands on the bare panel only. The name of a part just taken stands on a picture too.
	_wordless = not stamped and (wordless or _pictured)
	_material.set_shader_parameter("lines", 0.0 if reduced_motion else 1.0)
	if _cold:
		_calm_down()
	_t = 0.0
	_patience.start()
	_layer.visible = true
	_set_progress(0.0)
	phase = WIND if wind_s > 0.0 else COVER
	if wind.is_valid():
		wind.call()
	set_process(true)
	return true


# A new 2D card can compile even on a fully warm park. Watch the cumulative
# 3D surface and draw counters, excluding background specializations.
static func _compiled() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE) \
		+ RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)


func _watch_draws() -> void:
	var _before := RenderingServer.frame_pre_draw.connect(_before_draw)
	var _after := RenderingServer.frame_post_draw.connect(_after_draw)
	var _step := get_tree().physics_frame.connect(_ask_last_draw)
	var _picture := get_tree().process_frame.connect(_ask_last_draw)


# The thread that draws takes both times, as the game goes on beside it where the drawing has a thread of its own.
func _before_draw() -> void:
	RenderingServer.call_on_render_thread(_start_draw)


func _start_draw() -> void:
	_draw_started = Time.get_ticks_usec()


# The signal after a draw reaches the game late there, when the next one has begun. So the thread is asked as soon as the
# game goes on after the draw, before any work of the next step or picture, which would count as drawing otherwise.
func _after_draw() -> void:
	if RenderingServer.is_on_render_thread():
		observe_draw(_compiled(), Time.get_ticks_usec() - _draw_started)


func _ask_last_draw() -> void:
	if not RenderingServer.is_on_render_thread():
		RenderingServer.call_on_render_thread(_end_draw)


func _end_draw() -> void:
	if _draw_started > 0:
		observe_draw.call_deferred(_compiled(), Time.get_ticks_usec() - _draw_started)
		_draw_started = 0


func observe_draw(count: int, elapsed_us: int) -> void:
	if count != _draw_total:
		_quiet = 0
		if elapsed_us >= COLD_DRAW_US:
			_slow = true
	else:
		_quiet += 1
	_draw_total = count
	if phase == HOLD:
		_held_draws += 1
	if _slow and not _cold:
		_cold = _driver_built()
		_doubt = _cold
	if phase == HOLD and _cold and not settling:
		_calm_down()
		settling = true
		settling_changed.emit()


# A driver without such a file tells nothing, and then a slow draw has to do.
func _driver_built() -> bool:
	var size := DriverCache.size(driver_file)
	return size != _driver_size or size < 0


# The long wait of a first start shows the picture alone: a word or rays that stand there for half a minute are in its way.
func _calm_down() -> void:
	_wordless = true
	_material.set_shader_parameter("lines", 0.0)


# Hold the same moving camera over the first park until the renderer settles.
func carry_cockpit(shot: Control) -> void:
	if shot != null:
		_cockpit = shot
		_cockpit.reparent(_layer, false)
		_cockpit.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
		_wordless = true
	if _cold:
		_start_preparation()


func show_preparation(done: int, total: int) -> void:
	if not settling or _t < 0.4:
		return
	_start_preparation()
	_preparation.done = maxi(_preparation.done, done)
	_preparation.total = total
	_preparation.queue_redraw()


# A cover that waits for a park says what for. `share` goes from 0 to 1.
func show_wait(words: String, share: float) -> void:
	if phase != COVER or _t < WAIT_WORDS_S or _cold:
		return
	_start_preparation()
	_preparation.message = words
	_preparation.share = share
	_preparation.queue_redraw()


func _start_preparation() -> void:
	if _preparation == null:
		_preparation = Preparation.new()
		_preparation.name = "FirstStartProgress"
		_preparation.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_layer.add_child(_preparation)
		_preparation.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _stop_monitoring() -> void:
	if _cockpit != null:
		_cockpit.hide()
		_cockpit.queue_free()
		_cockpit = null
	if _preparation != null:
		_preparation.queue_free()
		_preparation = null
	if RenderingServer.frame_pre_draw.is_connected(_before_draw):
		RenderingServer.frame_pre_draw.disconnect(_before_draw)
		RenderingServer.frame_post_draw.disconnect(_after_draw)
		get_tree().physics_frame.disconnect(_ask_last_draw)
		get_tree().process_frame.disconnect(_ask_last_draw)
	_rest = null
	if settling:
		settling = false
		settling_changed.emit()


func _workers_rest() -> bool:
	if workers_rest.is_valid():
		return workers_rest.call()
	if _rest == null:
		_rest = WorkerRest.new()
	return _rest.rests()


# Only on a first start. A cover in doubt belongs to a later one, and that is not made longer.
func _builds_shaders(delta: float) -> bool:
	if _doubt or _shaders_s >= SHADERS_MAX_S or _patience.is_over() or _workers_rest():
		return false
	_shaders_s += delta
	return true


# The driver knew everything after all: the rest of the park is built in play, as on any other start.
func _calm_again() -> void:
	_cold = false
	_doubt = false
	_slow = false
	_driver_size = DriverCache.size(driver_file)
	settling = false
	settling_changed.emit()


func stamp_taken(part_id: String) -> void:
	if phase == IDLE:
		return
	_wordless = not _dress_word(part_id)


func _dress_word(taken_part: String) -> bool:
	var look := RewardGates.taken_look(taken_part) if taken_part != "" else {}
	_word.text = String(look["name"]) if not look.is_empty() else WORD
	var color: Color = look["color"] if not look.is_empty() else Palette.CHARCOAL
	_word.add_theme_color_override("font_color", color)
	_word.add_theme_color_override("font_outline_color", Palette.CHARCOAL if not look.is_empty() else Palette.AMBER)
	var icon := String(look.get("icon", ""))
	_glyph.visible = icon != ""
	if icon != "":
		var side := 96.0
		_glyph.texture = Icons.texture(icon)
		_glyph.modulate = Icons.tint(icon, color)
		_glyph.size = Vector2(side, side)
		var extent := _word.get_minimum_size()
		_glyph.position = Vector2(-side - 16.0, (extent.y - side) * 0.5)
	return not look.is_empty()


func _process(delta: float) -> void:
	if _last_menu_frame == 0:
		if phase == HOLD or phase == REVEAL:
			# The new park stands. A slow picture must not make the way back to the ball longer.
			var at := Time.get_ticks_usec()
			var passed := (at - _flight_clock) / 1000000.0 if _flight_clock != 0 else 0.0
			_flight_clock = at
			advance(minf(passed, LONGEST_FLIGHT_FRAME_S))
		else:
			advance(minf(delta, 1.0 / 30.0))
		return
	# A menu swipe follows the clock even during a slow first draw. Flights
	# still track the moving ball and their simulation gate.
	var now := Time.get_ticks_usec()
	var elapsed := now - _last_menu_frame
	_last_menu_frame = now
	advance(elapsed / 1000000.0)


func advance(delta: float) -> void:
	if phase == IDLE:
		return
	_t += delta
	var busy_now := driver_busy.is_valid() and bool(driver_busy.call())
	if busy_now:
		_busy_ms = SimClock.display_msec()
	_patience.pass_time(delta, busy_now)
	var vp_size := _layer.get_viewport().get_visible_rect().size if _layer.is_inside_tree() else Vector2(16.0, 9.0)
	_material.set_shader_parameter("aspect", vp_size.x / maxf(1.0, vp_size.y))
	if not reduced_motion:
		_material.set_shader_parameter("spin", _t * SPIN_RATE)
		if _preparation != null:
			_preparation.angle += delta * TAU
			_preparation.queue_redraw()
	match phase:
		WIND:
			if _t >= _wind_s:
				_next(COVER)
		COVER:
			# Submit the covered menu before the stage callback builds its scene.
			# A flight still cuts on the original simulation tick.
			var was_covered := progress() >= 1.0
			_set_progress(minf(1.0, _t / _cover_s))
			if not was_covered and _last_menu_frame != 0 and not force_live:
				return
			if _t >= _cover_s and (not _cover_gate.is_valid() or bool(_cover_gate.call())):
				_next(HOLD)
				_cover()
		HOLD:
			_set_progress(1.0)
			var drawn: bool = not _ready_check.is_valid() or bool(_ready_check.call())
			if settling and _doubt and _workers_rest():
				_calm_again()
			if settling:
				if not drawn:
					_quiet = 0
				if _quiet < QUIET_DRAWS and not _patience.is_over():
					return
				if _builds_shaders(delta):
					return
			elif _slow and _held_draws <= DOUBT_DRAWS:
				return
			_held_frames += 1
			if (_rested() and drawn) or _t >= HOLD_MAX_S:
				if settling:
					print("SCRAPKEEP_COVER_LEFT ms=%d driver_busy_ms=%d shaders_waited_ms=%d gave_up=%s: %s" % [SimClock.display_msec(), _busy_ms, roundi(_shaders_s * 1000.0), _patience.is_over(), _patience])
				_stop_monitoring()
				_next(REVEAL)
		REVEAL:
			_set_progress(1.0 + minf(1.0, _t / REVEAL_S))
			if _t >= REVEAL_S:
				_end()


# A change between two parks gives the ball back once the new park was drawn. Only a name on the picture needs time to be read.
func _rested() -> bool:
	if _hands_back and not _word.visible:
		return _held_frames > FLIGHT_DRAWS
	return _t >= HOLD_MIN_S


# The ball is the player's and they see it: from the first step of the opening picture between two parks.
func holds_ball() -> bool:
	return busy() and not (_hands_back and phase == REVEAL)


func _next(next: int) -> void:
	phase = next
	_t = 0.0
	_patience.start()


func _cover() -> void:
	var call := _on_cover
	_on_cover = Callable()
	if call.is_valid():
		call.call()
	shown_ms = Time.get_ticks_msec()
	covered.emit()


func _end() -> void:
	phase = IDLE
	_ready_check = Callable()
	_cover_gate = Callable()
	_dress_word("")
	destination({})
	_layer.visible = false
	_set_progress(0.0)
	set_process(false)
	finished.emit()


func _set_progress(value: float) -> void:
	_material.set_shader_parameter("progress", value)
	var stamp := clampf((value - 0.7) / 0.3, 0.0, 1.0) * clampf((1.25 - value) / 0.15, 0.0, 1.0)
	_word.visible = stamp > 0.0 and not _wordless
	_word.modulate.a = stamp
	_word.scale = Vector2.ONE * (1.0 if reduced_motion else lerpf(1.35, 1.0, stamp))
	_word.pivot_offset = _word.size * 0.5


# Where the picture on the panel leads, by its file's name. Empty on the bare panel.
func leads_to() -> String:
	var picture: Texture2D = _material.get_shader_parameter("destination")
	return picture.resource_path.get_file().get_basename() if picture != null else ""


# What stands on the panel besides the picture.
func dressing() -> Dictionary:
	return {"word": _word.visible, "rays": float(_material.get_shader_parameter("lines")) > 0.0}


func covering() -> bool:
	return phase == HOLD


func progress() -> float:
	return float(_material.get_shader_parameter("progress"))


class Preparation extends Control:
	var done := -1
	var total := 1
	var angle := 0.0
	var message := "First start on this computer. Getting the yard ready."
	var share := -1.0

	func _draw() -> void:
		var face := UiFonts.bold()
		var count := "%d / %d" % [done, total] if done >= 0 else ""
		var width := face.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x + 172.0
		var origin := Vector2((size.x - width) * 0.5, size.y - 70.0)
		draw_rect(Rect2(origin, Vector2(width, 48)), Palette.CHARCOAL)
		var hub := origin + Vector2(26, 22)
		draw_arc(hub, 13, 0, TAU, 28, Palette.SAND, 2, true)
		for spoke in 3:
			draw_line(hub, hub + Vector2.from_angle(angle + TAU * spoke / 3.0) * 12, Palette.AMBER, 3, true)
		draw_string(face, origin + Vector2(52, 29), message, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Palette.SAND)
		draw_string(face, origin + Vector2(width - 112, 29), count, HORIZONTAL_ALIGNMENT_RIGHT, 96, 19, Palette.AMBER)
		draw_rect(Rect2(origin + Vector2(0, 44), Vector2(width * (share if share >= 0.0 else float(maxi(0, done)) / total), 4)), Palette.AMBER)
