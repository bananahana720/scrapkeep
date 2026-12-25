extends SceneTree

# The sign at an enemy outpost says what to do, and close by what that wins. No bare prize and no "+240": that reads as a shop.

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
	var sign = site.stakes
	sign.near = false
	_t.eq("from afar it says what to do and no more", Array(sign.shown_lines()), ["Ram the outpost"])
	sign.near = true
	var close := " ".join(sign.shown_lines())
	_t.check("close by it also says what that wins", close.contains("You win a part and %d cogs" % site.rule.pay.cogs) and not close.contains("+"), close)
	for other in _c.game.world.activities.sites:
		if other.stakes != null and other.rule.pay.has("reward_kind"):
			_t.check("the sign at %s says what to do" % other.id, String(other.stakes.parts().title) == other.rule.pay.ask)
	_t.check("the words from afar reach farther than the rest", sign.detail_range < sign.reach)
	_t.check("the sign still keeps out of a fight", sign.route_preview and sign.sells())
	# The park's name has gone by the time a ball gets there.
	for i in Engine.physics_ticks_per_second * 12:
		if not _c.game.hud.launch_card.showing():
			break
		await _c.ticks(1)
	await _c.roll_to(site.global_position + Vector3(0.0, 1.0, 12.0), 12)
	var said := []
	_c.game.events.verb_failed.connect(func(verb, why, _at): said.append([verb, why]))
	_c.game.player.source.hold = {"interact_pressed": true}
	await _c.ticks(1)
	_c.game.player.source.hold = {}
	await _c.ticks(3)
	await _c.frames(2)
	_t.check("the use key there is answered with what to do", ["interact", "ask"] in said and _c.game.hud.toast_on_screen() == "Ram the outpost", "%s, %s" % [said, _c.game.hud.toast_on_screen()])
	site.camp_broken = true
	site.started = true
	var foe = _c.game.combat.spawn_enemy("chaser", site.global_position + Vector3.UP)
	site.pack.append(foe)
	_c.game.world.activities.step_camp_watch(site, site.global_position)
	await _c.ticks(3)
	_t.check("with the post down it sends the ball at the crew", " ".join(sign.shown_lines()).contains("crew") or site.done, "%s, done %s" % [sign.shown_lines(), site.done])
	_c.close()
	quit(_t.verdict())
