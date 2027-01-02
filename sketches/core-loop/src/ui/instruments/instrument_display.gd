extends Control

# The display while the ball rides: instruments somebody made and bolted on. It reads what the gauge and the row of
# tools already know, feeds the light of the place to every part and hands both to what is drawn.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const BothLook := preload("res://src/ui/instruments/both_look.gd")
const Needle := preload("res://src/ui/instruments/needle.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const ToolMeaning := preload("res://src/ui/instruments/tool_meaning.gd")
const AbilityBar := preload("res://src/ui/ability_bar.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const ClassKit := preload("res://src/ui/class_kit.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const BallGauge := preload("res://src/ui/ball_gauge.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")

# The flag is heard once, a moment after the blow that sprang it, so that the blow does not cover it.
const LOW_SAYS_S := 0.35
# How long the light takes to follow the ball into a shadow.
const LIGHT_S := 0.35
const SHADE_TICKS := 9
const ASK_TICKS := 3
# What hangs on springs moves every frame. The tools are looked at when one of them changes, when something is on its
# way, and else this often. The light is looked at when the picture turns.
const LOOK_S := 0.2
const LIGHT_LOOK_S := 0.06
const TURNED := 0.9995
const SUN_FAR := 90.0
const G := 9.8
# At Camp the gauge comes up, gets new glass, fills and goes: when the glass is changed, how long that takes, and when
# the gauge leaves.
const CAMP_WAIT_S := 1.2
const CAMP_GLASS_S := 1.4
const CAMP_GO_S := 5.0
const CAMP_WORTH := 0.05
# Metres a second: a ride at full tilt, and the change of speed in one frame that is felt as a knock.
const FAST := 40.0
const KNOCK := 7.0

# A tool has just been bolted on.
signal bolted(slot: String)

var reading := Reading.new()
var _game
var _gauge: BallGauge
var _bar: AbilityBar
var _look := BothLook.new()
var _reach := 1.0
var _reach_to := 1.0
var _tick := 0
var _meaning := ToolMeaning.new()
var _slam_mark := false
var _since := 0.0
# Seconds off the ground. A hop over a bump, shorter than the row waits for the slam, changes nothing.
var _aloft_s := 0.0
# The part of a look that is shown a frame later is still to come.
var _rest_due := false
# Seconds at Camp with the gauge up, below 0 elsewhere.
var _camp_s := -1.0
var _low_said := false
var _low_s := 0.0
var _camp_up := Needle.new(1.6, 0.75)
var _lit_since := 0.0
var _lit_from := Vector3.ZERO
var _tools_were := 0
var _was_v := Vector3.ZERO
var _push := 0.0
# Microseconds of script a frame while the stopwatch runs.
var _timing := false
var _full: Array[int] = []
var _light: Array[int] = []
var _drew: Array[int] = []
var _drawing_since := 0


func setup(game_ref, gauge: BallGauge, bar: AbilityBar) -> void:
	_game = game_ref
	_gauge = gauge
	_bar = bar
	name = "InstrumentDisplay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_game.events.run_started.connect(func(_id: String) -> void: reading.reset())
	reading.dims = true
	_look.seat(_weapon_ring)
	add_child(_look)
	_look.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# Takes the last tool off, so that one can watch it being bolted on.
func refit() -> String:
	return reading.refit()


# The corners that signs keep clear of.
func corners() -> Array[Rect2]:
	return _look.rects()


# What the tools cover on the screen.
func tools_rect() -> Rect2:
	return _look.tools_rect() if visible else Rect2()


# The keys that stand under tools now, on the ball or on the dash.
func drawn_words() -> PackedStringArray:
	var out := PackedStringArray()
	for tool in reading.tools:
		if tool.key >= 0.02 and (tool.fit >= Reading.SEATED or tool == reading.focus):
			out.append_array(Keycap.words(tool.plate))
	return out


func key_drift() -> float:
	return _look.key_drift()


func _weapon_ring() -> Node3D:
	var hero = _game.presentation.get("hero_assets") if _game.presentation != null else null
	return hero.weapon_ring_of(_game.player) if hero != null else null


# Starts the stopwatch; the next call stops it. A frame that looks at everything, a frame that only swings, and the
# drawing, in milliseconds: the middle, and the fastest tenth, which is what is left when nobody else wants the PC.
func stopwatch() -> String:
	_timing = not _timing
	if _timing:
		for part: Array in [_full, _light, _drew]:
			part.clear()
		return "stopwatch on"
	return "script ms: full %s, light %s, drawing %s" % [_spread(_full), _spread(_light), _spread(_drew)]


static func _spread(times: Array[int]) -> String:
	if times.is_empty():
		return "- - 0"
	times.sort()
	return "%.4f %.4f %d" % [times[times.size() / 2] / 1000.0, times[times.size() / 10] / 1000.0, times.size()]


# What a frame asks to have redrawn is drawn from the same queue, in turn, so two marks around it time the drawing.
func _process(delta: float) -> void:
	if not _timing:
		_show(delta)
		return
	_draw_begins.call_deferred()
	var from := Time.get_ticks_usec()
	var rest := _rest_due
	_show(delta)
	(_full if _since == 0.0 or rest else _light).append(Time.get_ticks_usec() - from)
	_draw_ends.call_deferred()


func _draw_begins() -> void:
	_drawing_since = Time.get_ticks_usec()


func _draw_ends() -> void:
	_drew.append(Time.get_ticks_usec() - _drawing_since)


func _show(delta: float) -> void:
	if _game.screens != null and _game.screens.walking():
		_show_camp(delta)
		return
	_camp_s = -1.0
	visible = _gauge.visible and _gauge.fraction >= 0.0
	if not visible:
		_look.take_off()
		return
	reading.reduced = UiTokens.reduced_motion
	_look.fade(_bar.modulate.a, _bar.set_piece)
	reading.plates = _gauge.plates_on() if _gauge.armour >= 0.0 else 0
	reading.beds = _gauge.beds()
	reading.set_health(_gauge.filled(), _gauge.cap, _gauge.lost(), _gauge.gift_glow())
	_say_low(delta)
	_feel_the_ride(delta)
	reading.swing(delta)
	_since += delta
	_look_at_light(delta)
	if _rest_due and delta > 0.0:
		_rest_due = false
		_look.show_rest(reading, delta)
		_look.swing(reading, delta)
		return
	if delta > 0.0 and _since < LOOK_S and not reading.lively and not _tools_changed():
		_look.swing(reading, delta)
		return
	look_at_tools(_since)
	_look.show_reading(reading, delta)
	_rest_due = delta > 0.0
	if not _rest_due:
		_look.show_rest(reading, delta)
	_look.swing(reading, delta)
	_gauge.goal = get_global_transform_with_canvas() * _look.rects()[0].get_center()
	_since = 0.0


# Whoever comes to Camp with broken glass sees it changed, once, and the hull filled for the next ride.
func _show_camp(delta: float) -> void:
	if _camp_s < 0.0:
		if reading.crack < CAMP_WORTH:
			visible = false
			_look.take_off()
			return
		_camp_s = 0.0
		_camp_up.jump(0.0)
	_camp_s += delta
	var stays := _camp_s < CAMP_GO_S
	reading.reduced = UiTokens.reduced_motion
	reading.wake = 1.0
	if reading.reduced:
		_camp_up.jump(1.0 if stays else 0.0)
	else:
		_camp_up.step(1.0 if stays else 0.0, delta)
	visible = stays or _camp_up.at > 0.01
	if not visible:
		return
	var glass := (_camp_s - CAMP_WAIT_S) / CAMP_GLASS_S
	if glass > 0.0 and glass < 1.0 + delta / CAMP_GLASS_S:
		if reading.mend(glass if not reading.reduced else floorf(glass + 0.5)) and _game.presentation != null and _game.presentation.audio != null:
			_game.presentation.audio.play("ability_ready", 2.0, 0.9, "UI", "anchor_clunk")
	if glass >= 1.0:
		reading.set_health(1.0, 1.0, Vector2.ZERO, 0.0)
	reading.swing(delta)
	_look_at_light(delta)
	_look.alone(reading, _camp_up.at)


# A cheap look at what a player would see change at once.
func _tools_changed() -> bool:
	if _bar.stirring():
		return true
	var now := int(_bar.slam_written()) + 8 * int(_aloft_s < AbilityBar.SLAM_WRITE_S) + 2 * int(_slam_mark) + 4 * int(_game.player.kit.hooked) \
		+ 16 * int(_game.hud.first_steps.key_at_thing()) + 32 * int(_game.hud.first_steps.asking())
	for entry: Dictionary in _bar.slots:
		now = now * 31 + hash(entry["state"]) + int(entry["charges"]) + 7 * int(entry.get("selected", false))
	var changed := now != _tools_were
	_tools_were = now
	return changed


func _look_at_light(delta: float) -> void:
	_lit_since += delta
	var cam := get_viewport().get_camera_3d()
	if cam == null or delta > 0.0 and _lit_since < LIGHT_LOOK_S:
		return
	var way := cam.global_basis.z
	if delta > 0.0 and way.dot(_lit_from) > TURNED and absf(_reach_to - _reach) < 0.01 and _lit_since < 1.0:
		return
	_reach += (_reach_to - _reach) * (1.0 - exp(-_lit_since / LIGHT_S))
	_lit_from = way
	_lit_since = 0.0
	_feed_light()


func look_at_tools(delta: float) -> void:
	var kit = _game.player.kit
	var moves_by := ClassKit.slot_verb(AbilityState.MOVEMENT, _game.run.class_def)
	_meaning.step(_bar.slam_written() and AbilitySlots.slam_key(_game) != "", _aloft_s < AbilityBar.SLAM_WRITE_S, moves_by)
	var asked := _meaning.asked(_game.player, _slam_mark)
	reading.set_tools(ToolMeaning.with_asked(_bar.slots, asked, _game), AbilityBar.usable, _bar.charge_sections)
	reading.ask(asked)
	for tool in reading.tools:
		tool.picture = _meaning.picture(tool.entry, kit.hooked)
		tool.plate = _meaning.key(tool.entry, tool.picture)
		if tool.picture in [ToolMeaning.BRAKE, ToolMeaning.REEL] or tool.slot == asked:
			var works: bool = tool.slot == asked or _meaning.works(tool.picture, _game.player)
			tool.state = Reading.READY if works else Reading.EMPTY
			tool.fill = 1.0 if works else 0.0
		# The row knows this tool's key only while it slams; the brake and the reel have theirs from here.
		var own := tool.slot == AbilityState.SMASH and tool.plate != ""
		tool.key = _bar.key_presence(tool.slot) if own or not _bar.key_hidden(tool.entry) else 0.0
		if not own and tool.is_news() and not _bar.key_hidden(tool.entry):
			tool.key = 1.0
		tool.held = _bar.set_piece and tool.slot != AbilityState.ULTIMATE
		tool.no = _bar.flash_color(tool.slot).a
		tool.pulse = _bar.pulse_left(tool.entry["id"]) / AbilityBar.PULSE_SECONDS
		tool.given = FlashGuard.info(_bar.refund_flash_left(tool.slot) / AbilityBar.GIVEN_S)
		# One key at a time: the one the world waits for.
		if asked != "":
			tool.key = 1.0 if tool.slot == asked and not _game.hud.first_steps.key_at_thing() else 0.0
		# What stands at the thing is not said twice, also in a frame where this display has not heard of the asking yet.
		if tool.slot == AbilityState.SMASH and _game.hud.first_steps.asking() and _game.hud.first_steps.key_at_thing():
			tool.key = 0.0
		# Nor beside the sign for a shell about to go off: it stands where a tool's key would.
		if _cooling():
			tool.key = 0.0
		# No key under dark glass: a press would do nothing.
		if not tool.is_lit():
			tool.key = 0.0
	reading.step_tools(delta, not _game.ctx.screen_busy.settling())
	if _bar.set_piece:
		reading.hush()
	if reading.clunked != "":
		bolted.emit(reading.clunked)
		if _game.presentation != null and _game.presentation.audio != null:
			_game.presentation.audio.play("ability_ready", 2.0, 0.9, "UI", "anchor_clunk")


func _say_low(delta: float) -> void:
	_low_s = _low_s + delta if reading.low else 0.0
	if not reading.low:
		_low_said = false
	elif not _low_said and _low_s >= LOW_SAYS_S:
		_low_said = true
		if _game.presentation != null and _game.presentation.audio != null:
			@warning_ignore("unsafe_method_access")
			_game.presentation.audio.play("hull_low", 0.0, 1.0, "UI", "hull_low")


func _cooling() -> bool:
	var keys: KeyGlyphs = _game.hud.key_glyphs
	return keys != null and keys.cooling()


# Is the ball in the sun? One ray, ten times a second.
func _physics_process(delta: float) -> void:
	_aloft_s = 0.0 if _game.player.state.grounded else _aloft_s + delta
	_tick += 1
	if _tick % ASK_TICKS == 0:
		var steps = _game.hud.first_steps
		_slam_mark = steps != null and steps.slam_asked()
	if _tick % SHADE_TICKS != 0 or not visible:
		return
	var sun := GraphicsPreset.sun_of(get_viewport())
	if sun == null:
		return
	var at: Vector3 = _game.player.shown_position()
	var way := sun.global_basis.z
	var ray := PhysicsRayQueryParameters3D.create(at + way * 1.6 + Vector3.UP * 0.4, at + way * SUN_FAR)
	ray.exclude = [_game.player.body().get_rid()]
	_reach_to = 0.0 if _game.player.get_world_3d().direct_space_state.intersect_ray(ray) else 1.0


# The ball's own speed, its push to the side, and the knock when it is stopped short.
func _feel_the_ride(delta: float) -> void:
	var v: Vector3 = _game.player.state.velocity
	var cam := get_viewport().get_camera_3d()
	if delta <= 0.0 or cam == null:
		return
	var jump := v - _was_v
	_was_v = v
	_push = lerpf(_push, jump.dot(cam.global_basis.x) / delta / G, 1.0 - exp(-delta * 10.0))
	reading.ride(clampf(v.length() / FAST, 0.0, 1.0), _push, clampf((jump.length() - KNOCK) / KNOCK, 0.0, 1.0))


func _feed_light() -> void:
	var sun := GraphicsPreset.sun_of(get_viewport())
	var cam := get_viewport().get_camera_3d()
	if sun == null or cam == null:
		return
	var env := cam.get_world_3d().environment
	var into := cam.global_basis.inverse()
	Kit.set_view(into * Vector3.UP, (into * sun.global_basis.z) * minf(1.0, 0.75 + 0.25 * _reach))
	var side := cam.global_basis.x.dot(sun.global_basis.z)
	var power := clampf(sun.light_energy / 1.6, 0.0, 1.0)
	var warm := sun.light_color.srgb_to_linear()
	var sky := env.ambient_light_color.srgb_to_linear().lerp(Color.WHITE, 0.4) if env != null else Color.WHITE
	var glow := clampf((env.ambient_light_energy if env != null else 1.0), 0.12, 1.0)
	Kit.set_light(warm * power * 0.85, side, _reach, sky * maxf(glow, 0.45) * lerpf(1.05, 0.75, _reach))
