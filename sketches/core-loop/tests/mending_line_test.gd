extends SceneTree

# Health that comes back says why, in one line, until its player has read it three times: it comes back while the ball rolls
# fast and nothing hits it, and a piece knocked off a big machine gives some. A badly hurt ball that is too slow for that is
# told so, by readings of its own that small blows do not use up.

const T := preload("res://tests/support/t.gd")
const Continued := preload("res://tests/support/continued_run.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const ROLL := "Rolling fast brings health back"
const SLOW := "Roll faster to bring health back"
const PIECE := "Broken piece: health back"

var _t := T.new("mending_line_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "mending_line_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(1)
	var game = _c.game
	game.ctx.calm = true
	game.player.reset_to(game.ctx.terrain.drop_point(0.0, 14.0, 1.0))
	ClearScreen.hold_ball(game)
	await _c.ticks(3)
	_t.eq("little hurt and too slow: nothing is said", await _mending(0.6, SpeedTier.CRUISE - 1), [])
	_t.eq("badly hurt and too slow, right after a blow: nothing yet", await _mending(0.5, SpeedTier.CRUISE - 1, 1.0), [])
	_t.eq("a scratch is worth no line", await _mending(0.95, SpeedTier.CRUISE), [])
	_t.eq("right after a blow nothing is said", await _mending(0.5, SpeedTier.CRUISE, 1.0), [])
	var busy = game.ctx.screen_busy
	busy.claim("probe", busy.Rank.EVENT)
	_t.eq("what is up already stays alone", await _mending(0.5, SpeedTier.CRUISE, 60.0, false), [])
	busy.done("probe")
	_t.eq("and the line comes once that has gone", await _rolling(SpeedTier.CRUISE, 60.0), [ROLL])
	await _rolling(SpeedTier.CRUISE - 1, 60.0)
	game.hud.pickup_lines.lines.clear()
	_t.eq("slower and faster again after one blow is one line", await _rolling(SpeedTier.CRUISE, 60.0), [])
	game.hud.profile.glyph_uses.erase("mend_roll")
	# The health that has come back until the HUD looks must not hide the first small blow.
	for i in 3:
		_t.eq("rolling fast, time %d: it says what brings health back" % (i + 1), await _mending(0.9, SpeedTier.CRUISE), [ROLL])
	_t.eq("after three times the player knows", await _mending(0.5, SpeedTier.CRUISE), [])
	for i in 3:
		_t.eq("badly hurt and too slow, time %d: it says what is missing" % (i + 1), await _mending(0.45, SpeedTier.CRUISE - 1), [SLOW])
		game.hud.pickup_lines.lines.clear()
		_t.eq("once after a blow", await _rolling(SpeedTier.CRUISE - 1, 60.0), [])
	_t.eq("that too is known after three times", await _mending(0.3, SpeedTier.CRUISE - 1), [])
	for i in 4:
		_clear()
		game.run.hp = game.run.max_hp * 0.5
		game.run.mend_piece(game.player.shown_position())
		_t.eq("a broken piece, time %d" % (i + 1), _lines(), [PIECE] if i < 3 else [])
	_clear()
	game.hud.profile.glyph_uses.erase("mend_piece")
	game.run.heal(5.0)
	_t.eq("health from elsewhere names no piece", _lines(), [])
	_clear()
	game.events.fight_phase_changed.emit("probe", 1, 3)
	game.run.mend_piece(game.player.shown_position())
	_t.check("a named fight goes on", busy.fighting())
	_t.eq("in it a broken piece says so too", _lines(), [PIECE])
	_c.close()
	quit(_t.verdict())


func _lines() -> Array:
	return Array(_c.game.hud.pickup_lines.drawn_words()).filter(func(line) -> bool: return line in [ROLL, SLOW, PIECE])


func _clear() -> void:
	ClearScreen.now(_c.game)
	_c.game.hud.pickup_lines.lines.clear()


# What the HUD says while the ball rolls at `tier`, with this share of its health and this long unhurt.
func _mending(share: float, tier: int, unhurt := 60.0, clear := true) -> Array:
	var game = _c.game
	game.player.state.tier = SpeedTier.CRUISE - 1
	game.run.since_damage = 0.0
	await _c.frames(12)
	if clear:
		_clear()
	game.run.hp = game.run.max_hp * share
	return await _rolling(tier, unhurt)


func _rolling(tier: int, unhurt: float) -> Array:
	var game = _c.game
	for i in 12:
		game.player.state.tier = tier
		game.run.since_damage = unhurt
		await _c.frames(1)
	return _lines()
