extends SceneTree

# The film recorder's log and its sound run on one clock, whatever number of pictures a second the film is made with.

const FilmTimeline := preload("res://src/dev/film_timeline.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("film_clock_test")


func _initialize() -> void:
	for rate in [24, 30, 60]:
		for speed in [1.0, 0.25]:
			t.eq("%d pictures a second, the game at %.2f of its speed" % [rate, speed],
				FilmTimeline.picture_rate(speed / rate, speed), float(rate))
		# The sound of a film: one picture's worth of samples with every picture.
		var pictures: int = rate * 40
		var sound_s: float = pictures * (48000.0 / rate) / 48000.0
		t.check("%d pictures a second: 40 s of sound are 40 s in the log" % rate,
			absf(FilmTimeline.film_time(pictures, float(rate)) - sound_s) < 0.001, "%.3f s" % FilmTimeline.film_time(pictures, float(rate)))
	t.eq("a game that stands still gives no rate", FilmTimeline.picture_rate(0.0, 0.0), 60.0)
	quit(t.verdict())
