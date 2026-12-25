extends Node

# The start of a day in Camp, before the first light: the cup on the bench, the clock on its post, two tins that
# go into the ball, and the ball that rolls. It plays before a run and then calls whoever begins it. play() with
# `short` shows the clock and the tins alone, in two seconds: a save gets the whole one once. Any key or button ends it at once.
# While `waits` says that the run cannot begin yet, the ball stands by the fire and Camp lives on around it. Without it
# the scene has `patience_ms` until the driver has built what is new in it. After that the run begins, and nobody has seen
# anything of the scene.
# The picture stays Camp's until leave(), so that the caller can cover it first.

const WorldLook := preload("res://src/presentation/world_look.gd")
const WorldFxAnchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const PilotShell := preload("res://src/presentation/pilot_shell.gd")
const PilotLiveliness := preload("res://src/presentation/pilot_liveliness.gd")
const WorldSound := preload("res://src/presentation/world_fx/world_fx_sound.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Secrets := preload("res://src/core/secrets.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Yard := preload("res://src/world/camp_yard.gd")
const LaunchTake := preload("res://src/presentation/launch_take.gd")
const Stir := preload("res://src/presentation/camp_stir.gd")

# Over the menus and under the launch.
const LAYER := 118
const DARK_S := 0.35
const SHORT_DARK_S := 0.10
const LIGHT_S := 0.45
# The dark between the title's living picture and the first one here, once that is ready.
const SWAP_S := 0.10
# Behind the title or under the dark every shot is drawn once, so that no cut waits for the card.
const WARM_FRAMES := 2
# A key that is still down from the menu does not count.
const DEAF_S := 0.25
# Nor does any while it is still darker than this: nobody has seen a picture yet.
const STANDS_BELOW := 0.5
# A slow computer steps through the scene slower than the clock. This long after its first picture it ends all the same.
const LIMIT_MS := 14000
const SHORT_LIMIT_MS := 5000
# The longest the cup is looked at when the music brings no beat.
const CUP_S := 3.3
const CUP_ASKS_S := 0.75
const CUP_AFTER_S := 0.95
const CLOCK_S := 2.1
const SHORT_CLOCK_S := 0.95
const BALL_S := 3.5
const SHORT_BALL_S := 0.78
# Lens points of the first two shots in the metres of the stove's model, the third in the ball's: where the lens is,
# what it looks at and how wide it sees; then the one lamp that is lent to it, with colour, energy and reach.
const SHOTS := {
	"cup": {"eye": Vector3(1.12, 1.245, 0.95), "to": Vector3(0.725, 1.035, 0.15), "fov": 32.0,
		"lamp": Vector3(1.24, 1.62, 0.74), "color": Color("ffb766"), "energy": 1.5, "range": 6.0},
	"clock": {"eye": Vector3(1.26, 1.24, 1.02), "to": Vector3(1.65, 1.215, 0.0), "fov": 37.0,
		"lamp": Vector3(1.20, 1.66, 0.50), "color": Color("ffb766"), "energy": 1.7, "range": 6.0},
	"ball": {"eye": Vector3(1.15, 0.62, 2.75), "to": Vector3(0.10, 0.02, 0.0), "fov": 46.0,
		"lamp": Vector3(1.9, 0.35, -0.7), "color": Color("ff9a52"), "energy": 3.0, "range": 7.0},
}
# Where the lens ends up behind the ball: the same place as on the road.
const CHASE := {"eye": Vector3(0.0, 2.9, 7.6), "to": Vector3(0.0, 1.15, 0.0), "fov": 65.0}
const RISE := [1.75, 1.45]
const SHORT_RISE := [0.35, 0.45]
# Where the ball stands in Camp, beside the stove, and where it looks: at the gate.
const BALL_AT := Vector2(6.3, 21.4)
const BALL_TO := Vector2(1.5, -71.0)
const BALL_R := 1.0
const ROLLS_AT := 2.35
const SHORT_ROLLS_AT := 0.45
const PULL := 6.5
# How much of the way the lens goes along: the ball draws ahead of it.
const FOLLOWS := 0.62
# The stove's door is flung open this long before the end: the last picture shows its fire.
const DOOR_S := 0.55
# The ball's own shade on the ground: how wide and how dark.
const SHADE_M := 3.2
const SHADE := 0.88
# How much of its day's colours the lining of the ball keeps before the first light: the fire is the brightest thing there.
const LINING := Vector3(0.34, 0.26, 0.19)
# The two tins behind the seat, in the ball's metres, and when each lands.
const TINS := [[Vector3(-0.24, -0.44, 0.56), 84.0, 0.55], [Vector3(0.25, -0.44, 0.54), 97.0, 1.15]]
const SHORT_LANDS := [0.14, 0.34]
# Each is thrown in through the open back, past the lens: from where, how high over the straight way, how far it turns.
const FALL_S := 0.36
const THROWN_FROM := Vector3(0.50, 0.10, 1.95)
const THROWN_HIGH := 0.34
const THROWN_TURN := 0.9
# How the ball gives under a tin.
const DIP_M := 0.035
const DIP_RATE := 15.0
const DIP_REST := 5.5
# The lever comes down, stays and springs back; the card goes along.
const LEVER_DEG := 78.0
const DOWN_AT := 0.62
const SHORT_DOWN_AT := 0.18
const DOWN_S := 0.13
const HELD_S := 0.10
const BACK_S := 0.34
const CARD_DOWN := 0.045
const CARD_IN := 0.015
const CARD_HOLES := 20
# Read in under the dark, so that none is waited for when it is due.
const SOUNDS: Array[String] = ["camp_cup", "camp_clock", "camp_tin"]
# What of the lent lamp goes back to how it was. Camp sets every lamp to its nominal energy in each frame, so that is lent too.
const LENT: Array[StringName] = [&"position", &"light_color", &"light_energy", &"metadata/energy", &"omni_range", &"shadow_enabled"]

# All of it stands and nobody sees it yet: the moment for work that would jerk it.
signal readied
# The picture is black. What stood there before is hidden.
signal darkened
# Its first picture came out of the dark.
signal shown
# The run may begin.
signal ended

var _hub
var _game
var _t := 0.0
var _shot := ""
var _short := false
var _up := false
var _dark_s := 0.0
# Whether the title's picture lives on while this gets ready behind it, and what is still to be done for that.
var _behind := false
var _to_do: Array[Callable] = []
var _until_ms := 0
# When the dark began, on the clock of the scene.
var _dark_from := 0.0
var _covered := false
var _warm := 0
var _ended := false
var _then := Callable()
var _pilot: Resource
var _day := 1
var _layer: CanvasLayer
var _black: ColorRect
var _lens: Camera3D
var _lamp: OmniLight3D
var _lamp_was := {}
var _ball: Node3D
var _shell := {}
var _tins: Array[Node3D] = []
var _landed := 0
var _dips: Array[float] = []
var _blows: Array[float] = []
var _asked := false
var _pulled := false
var _punched := false
var _clock_s := 0.0
var _first_ms := 0
var _hand_rest := 0.0
var _was_shown := false
var _waits := Callable()
# How long the ball has stood waiting, whether somebody ended the scene meanwhile, and the line that says why.
var _held_s := 0.0
var _enough := false
var _line: LaunchTake.Preparation
# What goes on meanwhile. Null until the ball has to wait, and for whoever wants less motion.
var _stir: Stir
var _live
var _last_ms := 0
var _cup_rest := Transform3D.IDENTITY
var _tin_rest: Array[Transform3D] = []
var _hid: Array[Node3D] = []


func setup(hub, game) -> void:
	name = "CampMorning"
	_hub = hub
	_game = game
	hub.walk_entered.connect(func(): mark(days()))
	set_process(false)
	set_process_input(false)


# How many days have started, one for every run.
func days() -> int:
	return int(_game.ctx.profile.stat(Secrets.DOOR_RUNS)) if _game.ctx.profile != null else 0


func seen() -> bool:
	return _game.had_first_day()


# How the clock's card looks on the given day.
func mark(day: int) -> void:
	_card(day, 0.0)


func playing() -> bool:
	return _layer != null


# Whether Camp stands lit for the scene, behind the title and in the dark before its first picture too.
func up() -> bool:
	return _up


# Whether the title is out of the picture.
func covers() -> bool:
	return _covered


# Which picture stands: cup, clock or ball, none while it is dark.
func shot() -> String:
	return _shot if playing() else ""


# What goes on in Camp just now while the ball waits, "" in the rests between and while nobody waits.
func stirs() -> String:
	return _stir.act() if _stir != null else ""


# Who sits in the ball.
func pilot() -> Resource:
	return _pilot if playing() else null


# `day` counts the mornings from 1: as many holes has the card once the lever came down. `then` is called once,
# when the ball rolls or somebody presses a key. False while Camp cannot show it.
func play(day: int, pilot: Resource, then: Callable, short := false, waits := Callable(), patience_ms := 4000) -> bool:
	if playing() or not _hub.built or _hub.walking:
		return false
	_day = maxi(1, day)
	_pilot = pilot
	_then = then
	_short = short
	_shot = ""
	_t = 0.0
	_clock_s = 0.0
	_warm = 0
	_ended = false
	_asked = false
	_was_shown = false
	_waits = waits
	_until_ms = SimClock.display_msec() + patience_ms
	_held_s = 0.0
	_enough = false
	_line = null
	_covered = false
	_to_do.clear()
	_dark_from = 0.0
	# The title is a picture of its own over the world. Without it the world would be seen getting ready. While the
	# park is still on its way the world is covered, also under a title whose stage is not finished.
	var stage = _stage()
	_behind = waits.is_valid() or stage != null and stage.active
	_pulled = false
	_punched = false
	_landed = 0
	_blows.clear()
	_dips.clear()
	_layer = CanvasLayer.new()
	_layer.name = "CampMorningDark"
	_layer.layer = LAYER
	add_child(_layer)
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.modulate.a = 0.0
	_black.mouse_filter = Control.MOUSE_FILTER_STOP
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_black)
	_game.capture_mouse(true)
	set_process(true)
	set_process_input(true)
	return true


# Whether its first picture came out of the dark.
func stands() -> bool:
	return playing() and _shot != "" and _black.modulate.a <= STANDS_BELOW


# Ends it where it is. The ball is not held up by a picture.
func skip() -> void:
	if stands():
		_end()


# Gives Camp, its lamp and the player's lens back. The caller has covered the picture.
func leave() -> void:
	if not playing():
		return
	set_process(false)
	set_process_input(false)
	_layer.queue_free()
	_layer = null
	_line = null
	_game.recapture_mouse()
	if not _up:
		return
	while not _to_do.is_empty():
		_to_do.pop_front().call()
	_up = false
	_covered = false
	var beat = _game.ctx.deep_beat
	beat.struck.disconnect(_on_struck)
	beat.in_scene = false
	beat.drop()
	_hub.yard.cup.transform = _cup_rest
	_ripple(0.0)
	_hub.yard.clock.find_child("Lever", true, false).rotation.x = 0.0
	_hub.yard.clock.find_child("HandMinute", true, false).rotation.z = _hand_rest
	mark(_day)
	for k in _tin_rest.size():
		_hub.yard.tins[k].transform = _tin_rest[k]
		_hub.yard.tins[k].visible = true
	for node in _hid:
		if is_instance_valid(node):
			node.visible = true
	_hid.clear()
	_tins.clear()
	_shell = {}
	_live = null
	if _stir != null:
		_stir.leave()
		_stir = null
	for key in LENT:
		_lamp.set(key, _lamp_was[key])
	_ball.queue_free()
	_lens.queue_free()
	_hub.darken_yard()
	_game.camera.cam.current = true
	_game.cover_park(false)
	var stage = _stage()
	if stage != null:
		stage.set_camp_walk(false)
	_game.screens.show_again()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventScreenTouch):
		return
	get_viewport().set_input_as_handled()
	if event.is_pressed() and not event.is_echo() and _clock_s >= DEAF_S:
		skip()


func _process(delta: float) -> void:
	step(minf(delta, 0.05))


func step(delta: float) -> void:
	_clock_s += delta
	if _shot == "":
		if _behind:
			_step_behind()
		else:
			_step_dark()
		return
	_t += delta
	var holds := _hold(delta)
	_black.modulate.a = move_toward(_black.modulate.a, 0.0, delta / (LIGHT_S if _shot == "cup" else 0.12))
	if not _was_shown and stands():
		_was_shown = true
		shown.emit()
	var motion: bool = not MotionPrefs.reduced_motion
	_hub.lamps.flicker(_clock_s, motion)
	var door_swings := _shot == "ball" and _t >= (SHORT_BALL_S if _short else BALL_S) - DOOR_S + _held_s
	_hub.stove.step(delta, _clock_s, 0.0 if door_swings else INF if _stir == null else _stir.far_from_stove(), motion)
	if _stir != null:
		_stir.step(delta)
	match _shot:
		"cup": _step_cup(motion)
		"clock": _step_clock()
		"ball": _step_ball(delta, motion)
	var now := SimClock.display_msec()
	# The time it waits is not the scene's.
	if holds:
		_first_ms += now - _last_ms
	_last_ms = now
	# Shown only for as long as the park was not there, it does not keep the run a moment longer. Out of its rest the ball rolls off.
	var over := _waits.is_valid() and not holds and (_held_s == 0.0 or _enough) and not _must_wait()
	if over or now - _first_ms > (SHORT_LIMIT_MS if _short else LIMIT_MS):
		_end()


# Whether the ball has to stay where it is. The lens goes on to the wide picture of Camp all the same.
func _hold(delta: float) -> bool:
	var rolls_at := (SHORT_ROLLS_AT if _short else ROLLS_AT) + _held_s
	if _shot != "ball" or _t < rolls_at or _t - delta > rolls_at + delta or not _must_wait():
		if _line != null:
			_line.hide()
		return false
	_held_s += _t - rolls_at
	if _line == null:
		_line = LaunchTake.Preparation.new()
		_line.name = "WaitLine"
		_line.counted = false
		_line.total = 100
		_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_layer.add_child(_line)
		_line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if not MotionPrefs.reduced_motion:
			_stir = Stir.new(_hub, _live, _shell.get("animator"), _day)
	_line.done = int(100.0 * _game.first_park().share)
	_line.angle += delta * TAU * float(not MotionPrefs.reduced_motion)
	_line.queue_redraw()
	return true


func _must_wait() -> bool:
	return _waits.is_valid() and bool(_waits.call())


func _step_behind() -> void:
	if _ended:
		return
	# The park was quicker. Nobody has seen anything of this, and the title stays until the launch covers it.
	if _waits.is_valid() and not _must_wait():
		_end()
		return
	if not _up:
		_up = true
		_to_do = _pieces()
	if not _to_do.is_empty():
		# Two a frame when nothing but this scene holds the run up.
		for i in 1 if _waits.is_valid() else mini(2, _to_do.size()):
			_to_do.pop_front().call()
		return
	# A picture that waits for the driver stands still, so on an ordinary start none is drawn before it is done.
	if not _waits.is_valid() and _warm == 0 and not _game.driver_knows(&"ball"):
		if SimClock.display_msec() > _until_ms:
			_end()
		return
	if not _warm_up() or _waits.is_valid() and not _game.driver_knows(&"scene"):
		_dark_from = _clock_s
		return
	_black.modulate.a = clampf((_clock_s - _dark_from) / SWAP_S, 0.0, 1.0)
	if _black.modulate.a >= 1.0:
		_cover()
		_begin()


func _step_dark() -> void:
	if not _up:
		_dark_s = SHORT_DARK_S if _short else DARK_S
		_black.modulate.a = clampf(_clock_s / _dark_s, 0.0, 1.0)
		if _clock_s >= _dark_s and not _ended:
			_up = true
			_cover()
			for piece in _pieces():
				piece.call()
	elif _warm_up():
		_begin()


# The title goes. Under the dark, for what stands behind it is seen from here on.
func _cover() -> void:
	_covered = true
	var screens = _game.screens
	var seat: Control = screens.release_cockpit()
	if seat != null:
		seat.queue_free()
	screens.visible = false
	var stage = _stage()
	if stage != null:
		stage.set_camp_walk(true)
	darkened.emit()


# Small enough for one or two a frame while somebody still looks at the title.
func _pieces() -> Array[Callable]:
	var pieces: Array[Callable] = [_light_camp, _clear_camp, _lend_lamp, _stand_ball]
	for sound: String in SOUNDS:
		pieces.append(func() -> void: WorldSound.stream(sound))
	pieces.append(_stand_lens)
	return pieces


func _light_camp() -> void:
	if _waits.is_valid():
		_game.cover_park(false)
	_hub.light_yard(WorldLook.CAMP_DAWN)
	_hub.stove.rest()


func _clear_camp() -> void:
	_cup_rest = _hub.yard.cup.transform
	_tin_rest.clear()
	for tin: Node3D in _hub.yard.tins:
		_tin_rest.append(tin.transform)
	# Nobody is up yet, and no wish's post stands between the cup and the gate.
	var wishes = _hub.root.get_node("Wishes")
	for one: Node3D in _hub.crew_figures() + wishes.posts().keys().map(wishes.post_of):
		if one.visible:
			one.visible = false
			_hid.append(one)
	_card(_day - 1, 0.0)
	var hand: Node3D = _hub.yard.clock.find_child("HandMinute", true, false)
	_hand_rest = hand.rotation.z
	hand.rotation.z = deg_to_rad(6.0)


# Camp has six lamps and never a seventh: the one over the counter far off burns here instead.
func _lend_lamp() -> void:
	_lamp = _hub.lamps.of("moss")
	for key in LENT:
		_lamp_was[key] = _lamp.get(key)
	_lamp.shadow_enabled = true


func _stand_lens() -> void:
	_lens = Camera3D.new()
	_lens.name = "MorningLens"
	_lens.near = 0.04
	_lens.far = 2400.0
	_hub.root.add_child(_lens)
	_game.ctx.deep_beat.in_scene = true
	_game.ctx.deep_beat.struck.connect(_on_struck)
	_lens.current = true


# True once every shot was drawn.
func _warm_up() -> bool:
	if _warm == 0:
		_game.cover_park(false)
		readied.emit()
	var shots: Array = SHOTS.keys()
	if _warm >= shots.size() * WARM_FRAMES:
		return true
	_look(shots[_warm / WARM_FRAMES])
	_warm += 1
	return false


func _begin() -> void:
	_first_ms = SimClock.display_msec()
	_cut("clock" if _short else "cup")


func _cut(shot: String) -> void:
	_shot = shot
	_t = 0.0
	_look(shot)
	if shot == "ball":
		for tin: Node3D in _hub.yard.tins:
			tin.visible = false


func _look(shot: String) -> void:
	var row: Dictionary = SHOTS[shot]
	var from: Transform3D = _frame(shot)
	_lens.global_position = from * (row.eye as Vector3)
	_lens.look_at(from * (row.to as Vector3))
	_lens.fov = row.fov
	_lamp.global_position = from * (row.lamp as Vector3)
	_lamp.light_color = row.color
	_lamp.light_energy = row.energy
	_lamp.set_meta("energy", row.energy)
	_lamp.omni_range = row.range


func _frame(shot: String) -> Transform3D:
	if shot == "ball":
		return _ball_rest()
	var stove: Node3D = _hub.yard.places["stove"]
	return stove.global_transform * Transform3D(Basis.from_scale(Vector3.ONE * Yard.STOVE_SIZE), Vector3.ZERO)


func _ball_rest() -> Transform3D:
	var way := Vector3(BALL_TO.x - BALL_AT.x, 0.0, BALL_TO.y - BALL_AT.y)
	var at := Vector3(BALL_AT.x, _hub.land.height(BALL_AT.x, BALL_AT.y) + BALL_R, BALL_AT.y)
	return Transform3D(Basis.looking_at(way), _hub.root.global_position + at)


func _stand_ball() -> void:
	_ball = Node3D.new()
	_ball.name = "MorningBall"
	_hub.root.add_child(_ball)
	_ball.global_transform = _ball_rest()
	_ball.add_child(_shade())
	if _pilot == null:
		return
	_shell = PilotShell.seat(_ball, PilotShell.key_of(String(_pilot.id)), _pilot.color)
	if _shell.is_empty():
		return
	_dim_lining()
	if _shell.pilot != null:
		_shell.pilot.process_mode = Node.PROCESS_MODE_ALWAYS
		var live: SkeletonModifier3D = PilotLiveliness.attach(_shell.pilot, String(_pilot.id))
		if live != null:
			_live = live
			HeroAssets.bind_cockpit(live, _shell.pod)
			live.set("reduced_motion_override", 1 if MotionPrefs.reduced_motion else 0)
	for k in TINS.size():
		var tin: Node3D = (load(Yard.TINS[k]) as PackedScene).instantiate()
		tin.scale = Vector3.ONE * Yard.STOVE_SIZE
		tin.rotation.y = deg_to_rad(TINS[k][1])
		tin.visible = false
		_shell.pod.add_child(tin)
		_tins.append(tin)


# This ball wears its own copies, so that the one in the park keeps its colours.
func _dim_lining() -> void:
	var copies := {}
	for view: MeshInstance3D in _ball.find_children("*", "MeshInstance3D", true, false):
		if view.material_override != null:
			view.material_override = _dimmed(view.material_override, copies)
		elif view.mesh != null:
			for k in view.mesh.get_surface_count():
				var worn := view.get_active_material(k)
				var dim := _dimmed(worn, copies)
				if dim != worn:
					view.set_surface_override_material(k, dim)


func _dimmed(worn: Material, copies: Dictionary) -> Material:
	var paint := worn as ShaderMaterial
	if paint == null or paint.shader == null or copies.has(worn):
		return copies.get(worn, worn)
	copies[worn] = worn
	for part: String in ["lining", "lining_frame", "lining_hub"]:
		var had = paint.get_shader_parameter(part)
		if had == null:
			had = RenderingServer.shader_get_parameter_default(paint.shader.get_rid(), part)
		if had == null:
			continue
		if copies[worn] == worn:
			copies[worn] = paint.duplicate()
		var full: Vector3 = Vector3(had.r, had.g, had.b) if had is Color else had
		copies[worn].set_shader_parameter(part, full * LINING)
	return copies[worn]


# The low lamp throws the ball's shadow far to the side; this is the dark right under it, where it touches.
func _shade() -> Decal:
	var fall := Gradient.new()
	fall.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	fall.colors = PackedColorArray([Color.BLACK, Color(0.0, 0.0, 0.0, 0.62), Color(0.0, 0.0, 0.0, 0.0)])
	var disc := GradientTexture2D.new()
	disc.gradient = fall
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(0.5, 1.0)
	disc.width = 128
	disc.height = 128
	var shade := Decal.new()
	shade.name = "Shade"
	shade.size = Vector3(SHADE_M, 1.2, SHADE_M)
	shade.position.y = -BALL_R
	shade.cull_mask = _hub.land.LAND_LAYER
	shade.texture_albedo = disc
	shade.albedo_mix = SHADE
	return shade


func _step_cup(motion: bool) -> void:
	if not _asked and _t >= CUP_ASKS_S:
		_asked = true
		_game.ctx.deep_beat.fall("", Vector3.INF, 0.8)
	var shaken := 0.0
	var since := 0.0
	for k in _blows.size():
		since = _t - _blows[k]
		if motion:
			shaken += [0.7, 1.0][mini(k, 1)] * exp(-since * 5.2)
	var hop := absf(sin(since * 61.0)) * shaken
	var turn := Basis.from_euler(Vector3(0.050 * sin(since * 83.0), 0.030 * sin(since * 23.0), 0.045 * sin(since * 97.0 + 0.7)) * shaken)
	_hub.yard.cup.transform = Transform3D(turn * _cup_rest.basis, _cup_rest.origin + Vector3(0.0018 * sin(since * 71.0) * shaken, 0.0045 * hop, 0.0))
	for k in _tin_rest.size():
		var give := 0.3 * shaken * absf(sin(since * (47.0 + 9.0 * k)))
		_hub.yard.tins[k].transform = _tin_rest[k].translated(Vector3.UP * 0.0035 * give)
	_ripple(shaken, since)
	if _blows.size() >= 2 and _t >= _blows[1] + CUP_AFTER_S or _t >= CUP_S:
		_cut("clock")


func _on_struck(_blow: int, _beat: Dictionary) -> void:
	if _shot == "cup":
		_blows.append(_t)
		WorldFxAnchor.sound_once("camp_cup", _hub.root, _hub.yard.cup.global_position)


func _ripple(shaken: float, since := 0.0) -> void:
	var tea: ShaderMaterial = (_hub.yard.cup.find_child("tea", true, false) as MeshInstance3D).material_override
	tea.set_shader_parameter("shaken", shaken)
	tea.set_shader_parameter("since", since)


func _step_clock() -> void:
	var down_at := SHORT_DOWN_AT if _short else DOWN_AT
	var since := _t - down_at
	var down := smoothstep(0.0, DOWN_S, since)
	if since > DOWN_S + HELD_S:
		var back := (since - DOWN_S - HELD_S) / BACK_S
		down = exp(-back * 4.0) * cos(back * 5.5)
	if since >= DOWN_S:
		_punched = true
	if since >= 0.0 and not _pulled:
		_pulled = true
		WorldFxAnchor.sound_once("camp_clock", _hub.root, _hub.yard.clock.global_position + Vector3.UP * 0.5)
	var clock: Node3D = _hub.yard.clock
	clock.find_child("Lever", true, false).rotation.x = deg_to_rad(LEVER_DEG) * down
	clock.find_child("HandMinute", true, false).rotation.z = deg_to_rad(6.0) * (1.0 - smoothstep(-0.30, -0.24, since))
	_card(_day if _punched else _day - 1, clampf(down, 0.0, 1.0))
	if _t >= (SHORT_CLOCK_S if _short else CLOCK_S):
		_cut("ball")


func _card(holes: int, down: float) -> void:
	var card: MeshInstance3D = _hub.yard.card
	var paper: ShaderMaterial = card.material_override
	# A full card makes room for a new one.
	paper.set_shader_parameter("holes", 0 if holes <= 0 else (holes - 1) % CARD_HOLES + 1)
	paper.set_shader_parameter("sunk", (CARD_IN + down * CARD_DOWN) / Yard.CARD_SIZE.y)
	card.position = Yard.CARD_AT - Vector3.UP * (CARD_IN + down * CARD_DOWN)


func _step_ball(delta: float, motion: bool) -> void:
	var dip := 0.0
	for k in _tins.size():
		var lands: float = SHORT_LANDS[k] if _short else TINS[k][2]
		var left := clampf((lands - _t) / FALL_S, 0.0, 1.0)
		_tins[k].visible = _t >= lands - FALL_S
		_tins[k].position = TINS[k][0] + THROWN_FROM * left + Vector3.UP * THROWN_HIGH * 4.0 * left * (1.0 - left)
		_tins[k].rotation = Vector3(-0.5 * left, deg_to_rad(TINS[k][1]) + THROWN_TURN * left, 0.35 * left)
		if _t >= lands:
			if _landed == k:
				_landed += 1
				WorldFxAnchor.sound_once("camp_tin", _hub.root, _ball.global_position)
			dip += exp(-(_t - lands) * DIP_REST) * sin((_t - lands) * DIP_RATE)
	var rolls := maxf(0.0, _t - _held_s - (SHORT_ROLLS_AT if _short else ROLLS_AT))
	var gone := 0.5 * PULL * rolls * rolls
	var rest := _ball_rest()
	var at := rest.origin + -rest.basis.z * gone
	var here: Vector3 = at - _hub.root.global_position
	at.y = _hub.root.global_position.y + _hub.land.height(here.x, here.z) + BALL_R
	_ball.global_position = at - Vector3.UP * (DIP_M * dip if motion else 0.0)
	if _stir != null:
		_ball.global_basis = rest.basis * Basis(Vector3.BACK, _stir.rock)
	if not _shell.is_empty():
		_shell.core.basis = Basis(Vector3.RIGHT, -gone / BALL_R) * Basis.from_scale(_shell.core.basis.get_scale())
	_rise(rest, at - rest.origin, motion)
	if _t >= (SHORT_BALL_S if _short else BALL_S) + _held_s:
		_end()


# The lens draws back and up behind the ball, and follows it from there.
func _rise(rest: Transform3D, gone: Vector3, motion: bool) -> void:
	var span: Array = SHORT_RISE if _short else RISE
	var t := clampf((_t - span[0]) / span[1], 0.0, 1.0)
	var share := t * t * t * (t * (t * 6.0 - 15.0) + 10.0) if motion else float(t > 0.0)
	var near: Dictionary = SHOTS.ball
	var follow := gone * share * FOLLOWS
	var eye: Vector3 = (near.eye as Vector3).lerp(CHASE.eye, share)
	if _stir != null:
		eye = _stir.drift(eye)
	var to: Vector3 = (near.to as Vector3).lerp(CHASE.to, share)
	_lens.global_position = rest * eye + follow
	_lens.look_at(rest * to + follow)
	_lens.fov = lerpf(near.fov, CHASE.fov, share)


func _end() -> void:
	if _ended:
		return
	if _must_wait():
		_wait_by_the_fire()
		return
	_ended = true
	if _was_shown:
		_game.screens.ui_profile.mark_seen(_game.DAY_SEEN)
	else:
		# The computer stood still for longer than the scene may take, or its driver was not done, before anybody saw it.
		_game.owe_day()
	ended.emit()
	var then := _then
	_then = Callable()
	if then.is_valid():
		then.call()


# A key ends the telling, not the work behind it: straight to the ball beside the stove, with everything in it.
func _wait_by_the_fire() -> void:
	if _enough:
		return
	_enough = true
	if _shot != "ball":
		_cut("ball")
	_landed = _tins.size()
	_t = maxf(_t, (SHORT_ROLLS_AT if _short else ROLLS_AT) + _held_s)


func _stage():
	var presentation = _game.get("presentation")
	return presentation.get("title_stage") if presentation != null else null
