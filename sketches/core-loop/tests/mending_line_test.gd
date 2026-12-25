extends SceneTree

# Health that comes back says why, in one line, until its player has read it three times: it comes back while the ball rolls
# fast and nothing hits it, and a piece knocked off a big machine gives some.

const T := preload("res://tests/support/t.gd")
const Continued := preload("res://tests/support/continued_run.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const ROLL := "Rolling fast brings health back"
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
	_t.eq("at rest nothing is said, for nothing comes back", await _mending(0.5, SpeedTier.CRUISE - 1), [])
	_t.eq("a scratch is worth no line", await _mending(0.95, SpeedTier.CRUISE), [])
	_t.eq("right after a blow nothing is said", await _mending(0.5, SpeedTier.CRUISE, 1.0), [])
	for i in 3:
		_t.eq("rolling fast, time %d: it says what brings health back" % (i + 1), await _mending(0.5, SpeedTier.CRUISE), [ROLL])
	_t.eq("after three times the player knows", await _mending(0.5, SpeedTier.CRUISE), [])
	for i in 4:
		_clear()
		game.run.hp = game.run.max_hp * 0.5
		game.run.mend_piece(game.player.shown_position())
		_t.eq("a broken piece, time %d" % (i + 1), _lines(), [PIECE] if i < 3 else [])
	_clear()
	game.hud.profile.glyph_uses.erase("mend_piece")
	game.run.heal(5.0)
	_t.eq("health from elsewhere names no piece", _lines(), [])
	_c.close()
	quit(_t.verdict())


func _lines() -> Array:
	return Array(_c.game.hud.pickup_lines.drawn_words()).filter(func(line) -> bool: return line in [ROLL, PIECE])


func _clear() -> void:
	ClearScreen.now(_c.game)
	_c.game.hud.pickup_lines.lines.clear()


# What the HUD says while the ball rolls at `tier`, with this share of its health and this long unhurt.
func _mending(share: float, tier: int, unhurt := 60.0) -> Array:
	var game = _c.game
	game.player.state.tier = SpeedTier.CRUISE - 1
	game.run.since_damage = 0.0
	await _c.frames(12)
	_clear()
	game.run.hp = game.run.max_hp * share
	for i in 12:
		game.player.state.tier = tier
		game.run.since_damage = unhurt
		await _c.frames(1)
	return _lines()
