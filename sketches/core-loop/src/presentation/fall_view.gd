extends Node

# Shows what the park's FallWatch says: the wind that rises round a lost ball, the dark it goes back in, and the thump
# and dust with which it lands. The dark lies over the world, the HUD and whoever speaks, and under every menu.

const Palette := preload("res://src/core/palette.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const WeatherAudio := preload("res://src/presentation/weather_audio.gd")
const FallWatch := preload("res://src/core/fall_watch.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# Over the speech bubble's layer. The full screens have this one too, but a higher place among their siblings, which puts
# them on top. No card that stops time opens while the picture is dark (flow.gd choice_blocked).
const LAYER := 5
const WIND := "high_wind_bed"
const WIND_BUS := "Ambient"
const WIND_DB := 2.0
const WIND_PITCH := [0.8, 1.35]
const SILENT_DB := -60.0
const QUIET := 0.01
const THUMP := "drop_thud"
const THUMP_DB := 5.0
const THUMP_PITCH := 0.75
const DUST := "slam_dust"
const DUST_MOTES := 16
# A ball that has not touched the ground by then lands with its own sound alone.
const LANDS_S := 2.0

var fall: FallWatch
var _player
var _audio
var _ground: Node
var _dark: ColorRect
var _wind: AudioStreamPlayer
var _lands_s := 0.0


# `ground` is where the dust is laid.
func setup(watch: FallWatch, player, audio, ground: Node) -> void:
	name = "FallView"
	fall = watch
	_player = player
	_audio = audio
	_ground = ground
	var layer := CanvasLayer.new()
	layer.name = "FallDark"
	layer.layer = LAYER
	add_child(layer)
	_dark = ColorRect.new()
	_dark.color = Palette.CHARCOAL
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark.visible = false
	layer.add_child(_dark)
	fall.back.connect(func(shown: bool): _lands_s = LANDS_S if shown else 0.0)
	fall.forgotten.connect(func(): _lands_s = 0.0)


# The wind is made off the main thread, once. A stage that begins asks for it.
func prepare() -> void:
	_audio.prepare_weather(WIND)


func _process(_delta: float) -> void:
	_dark.color.a = fall.dark
	_dark.visible = fall.dark > 0.0
	_tend_wind()


func _physics_process(delta: float) -> void:
	if _lands_s <= 0.0:
		return
	_lands_s -= delta
	if _player.state.grounded:
		_lands_s = 0.0
		var at: Vector3 = _player.shown_position() - _player.state.contact_normal * Tuning.RADIUS
		_audio.play_at("landed", at, THUMP_DB, THUMP_PITCH, "SFX", THUMP)
		FxLibrary.burst(_ground, DUST, at, DUST_MOTES)


func _tend_wind() -> void:
	if fall.wind <= QUIET:
		if _wind != null and _wind.playing:
			_wind.stop()
		return
	if _wind == null:
		if not _audio.live_output or not WeatherAudio.is_cached(WIND):
			return
		_wind = AudioStreamPlayer.new()
		_wind.name = "Wind"
		_wind.stream = WeatherAudio.cached_bed(WIND)
		_wind.bus = WIND_BUS
		add_child(_wind)
	_wind.volume_db = maxf(WIND_DB + linear_to_db(fall.wind), SILENT_DB)
	_wind.pitch_scale = lerpf(WIND_PITCH[0], WIND_PITCH[1], fall.wind)
	if not _wind.playing:
		_wind.play()
		_audio.note_cue("fall", WIND, _wind.volume_db, WIND_BUS)
