extends Node

const SimClock := preload("res://src/core/sim_clock.gd")
const CoverProbe := preload("res://src/dev/cover_probe.gd")

var play_frames := 0
var _playing := false
var _movie := false
var _speed := false
var _cover: CoverProbe
var _seen := 0


func _ready() -> void:
	_movie = OS.has_feature("movie")
	if _movie:
		_speed = "--film-speed" in OS.get_cmdline_user_args()
		if "--film-cover" in OS.get_cmdline_user_args():
			_cover = CoverProbe.new()
		SimClock.movie_input = true
	RenderingServer.frame_post_draw.connect(_drawn)


func _exit_tree() -> void:
	if _movie:
		SimClock.movie_input = false


func _drawn() -> void:
	var game := get_parent()
	var active: bool = game.gameplay_ready() and game.flow.in_play() and not get_tree().paused \
			and not game.menu_held() and not game.player.frozen() and not game.launch_take.busy()
	if active != _playing:
		_playing = active
		var stamp := Engine.get_process_frames() / 60.0 if _movie else Time.get_unix_time_from_system()
		print("SCRAPKEEP_FILM %.6f %s" % [stamp, "play" if active else "hold"])
	if active and _movie:
		if _speed:
			print("SCRAPKEEP_SPEED %d %.3f" % [Engine.get_process_frames(), game.player.planar_velocity().length()])
		if _cover != null:
			_seen += 1
			_cover.sample(game, _seen / 60.0)
		play_frames -= 1
		if play_frames <= 0:
			get_tree().quit()
