extends SceneTree

const Game := preload("res://src/game.gd")
const Profile := preload("res://src/core/profile.gd")
const Radio := preload("res://src/core/radio.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const T := preload("res://tests/support/t.gd")

# A found song goes on air by itself, on its own station, and the dial goes back after it. The save keeps the station
# the player chose, so a game closed during such a song does not start on the song's station for good. What the player
# turns to during the song is their choice and is saved. A save that already names a station loads as it is.

var _t := T.new("radio_saved_station_test")
var _game
var _deck


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	for i in 3:
		await process_frame
	_deck = _game.radio_deck

	_start({})
	var song := _find()
	_t.eq("a new profile's first find is on air on its own station", _now(), [_home(song), song])
	_t.eq("and what the find saved starts live", _read(_on_disk()), [Radio.LIVE, Radio.LIVE])

	_start({"station": Radio.MIXTAPE, "last_on": Radio.MIXTAPE})
	song = _find()
	_t.eq("a find takes the air from the station the player chose", _now(), [_home(song), song])
	_t.eq("and the next start is on the chosen one", _next_start(), [Radio.MIXTAPE, Radio.MIXTAPE])
	_song_ends()
	_t.eq("as is the dial after the song", [_deck.radio.station, _next_start()], [Radio.MIXTAPE, [Radio.MIXTAPE, Radio.MIXTAPE]])

	_start({})
	var first := _find()
	song = _find([_home(first)])
	_t.eq("a second find follows the first", _now(), [_home(song), song])
	_t.eq("two in a row: the next start is live", _next_start(), [Radio.LIVE, Radio.LIVE])
	_song_ends()
	_t.eq("as is the dial after them", [_deck.radio.station, _next_start()], [Radio.LIVE, [Radio.LIVE, Radio.LIVE]])

	_start({})
	song = _find()
	_deck.turn(1)
	var turned: String = _deck.radio.station
	_t.check("fixture: the dial was turned during the song", turned not in [Radio.LIVE, Radio.OFF, _home(song)], turned)
	_t.eq("a station turned to during the song is saved", _next_start(), [turned, turned])
	_deck.turn(-1)
	_t.eq("also when it is the song's own", _next_start(), [_home(song), _home(song)])

	_start({})
	song = _find()
	_deck.toggle_off()
	_t.eq("the radio turned off during the song is saved off", _next_start(), [Radio.OFF, Radio.LIVE])
	var later := Radio.new()
	later.from_dict(_on_disk())
	_t.eq("and turned on after the next start it is live", later.toggle_off(), Radio.LIVE)
	_deck.toggle_off()
	_t.eq("turned on again at once it is on the song's station", _deck.radio.station, _home(song))
	_t.eq("which the player did not choose", _next_start(), [Radio.LIVE, Radio.LIVE])
	song = _find([_home(song)])
	_song_ends()
	_t.eq("nor does another find make it theirs", _next_start(), [Radio.LIVE, Radio.LIVE])

	var station: String = _home(song)
	for row in [[station, station], [Radio.OFF, station], [Radio.LIVE, Radio.LIVE], [Radio.OFF, Radio.LIVE]]:
		_start({"station": row[0], "last_on": row[1]})
		_t.eq("an older save with %s, last on %s, loads as it is" % row, [_deck.radio.station, _next_start()], [row[0], row])
	_start({"station": Radio.OFF, "last_on": station})
	_deck.toggle_off()
	_t.eq("and turns on where it was", [_deck.radio.station, _next_start()], [station, [station, station]])
	quit(_t.verdict())


func _start(saved: Dictionary) -> void:
	_deck.radio = Radio.new()
	_deck.radio.from_dict(saved)


# Finds a song on a station that is neither on the dial nor in `without`.
func _find(without := []) -> String:
	for take in RadioTakes.takes():
		var id := String(take["id"])
		if not _game.ctx.profile.has_tune(id) and _home(id) not in without + [_deck.radio.station]:
			_t.check("fixture: %s is found" % id, _deck.find(id))
			return id
	_t.check("fixture: a song is left to find", false)
	return ""


func _song_ends() -> void:
	var context := {"found": _game.ctx.profile.tune_ids()}
	_deck.radio.decide(context)
	_t.check("fixture: the song ends", _deck.radio.tick(Radio.AIRTIME * 2.0, context))


func _home(id: String) -> String:
	return RadioTakes.station_of(id)


func _now() -> Array:
	return [_deck.radio.station, _deck.radio.track]


# The dial as the next start reads it, after a save now.
func _next_start() -> Array:
	var profile = _game.ctx.profile
	profile.set_radio(_deck.radio.to_dict())
	_t.check("fixture: the dial is saved", profile.save())
	return _read(_on_disk())


func _read(saved: Dictionary) -> Array:
	var next := Radio.new()
	next.from_dict(saved)
	return [next.station, next.to_dict()["last_on"]]


func _on_disk() -> Dictionary:
	var profile := Profile.new(_game.ctx.profile.path)
	_t.check("fixture: the save is there and holds the dial", profile.load_profile() and profile.radio().has("station"))
	return profile.radio()
