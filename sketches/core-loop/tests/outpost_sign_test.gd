extends SceneTree

# The sign at an enemy outpost says who holds it, and close by what to do. From afar it names no prize, so it is no shop.

const T := preload("res://tests/support/t.gd")
const Continued := preload("res://tests/support/continued_run.gd")

var _t := T.new("outpost_sign_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "outpost_sign_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(1)
	var site = _c.site("enemy_camp")
	if not _t.check("the park has an outpost", site != null):
		_c.close()
		quit(_t.verdict())
		return
	var board = site.stakes
	board.near = false
	_t.eq("from afar it says who holds it and no more", Array(board.shown_lines()), ["Enemy outpost"])
	board.near = true
	var close := " ".join(board.shown_lines())
	_t.check("close by it says what to do and what that pays", close.contains("Smash it") and close.contains("%d cogs" % site.rule.pay.cogs), close)
	_t.check("the words from afar reach farther than the rest", board.detail_range < board.reach)
	_t.check("the sign still keeps out of a fight", board.route_preview and board.sells())
	site.camp_broken = true
	site.started = true
	var foe = _c.game.combat.spawn_enemy("chaser", site.global_position + Vector3.UP)
	site.pack.append(foe)
	_c.game.world.activities.step_camp_watch(site, site.global_position)
	await _c.ticks(3)
	_t.check("with the post down it sends the ball at the crew", " ".join(board.shown_lines()).contains("crew") or site.done, "%s, done %s" % [board.shown_lines(), site.done])
	_c.close()
	quit(_t.verdict())
