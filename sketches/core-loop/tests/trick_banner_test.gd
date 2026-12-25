# A trick banner says what the player did, the name small under it. It never comes while a machine is
# attacking, ordinary crews included; one comes after a fight and the others go to the logbook; one that has
# waited a minute of play is left there too.
# smoke: fixed-fps=60
extends SceneTree

const ContinuedRun := preload("res://tests/support/continued_run.gd")
const TrickLines := preload("res://src/core/trick_lines.gd")
const CombatEntries := preload("res://src/combat/codex_entries.gd")
const BossEntries := preload("res://src/boss/codex_entries.gd")
const WorldEntries := preload("res://src/world/codex_world.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("trick_banner_test")
var _run
var _game
var _attacker: Node3D


func _initialize() -> void:
	if _t.refused:
		return
	_go.call_deferred()


func _go() -> void:
	_every_line()
	_run = ContinuedRun.new(self, "trick_banner")
	await _run.start(1, 0)
	_game = _run.game
	await _wait_s(1.0)
	var tree = _game.player.tree
	while tree.pending():
		tree.pick(String(tree.offered(tree.class_id, tree.next_depth())[0]["id"]))
	_game.ctx.calm = true
	for site in _game.world.activities.sites:
		if site.brute != null and is_instance_valid(site.brute):
			site.brute.queue_free()
	_game.world.activities.clear()
	await _calm_screen()
	await _calm()
	await _one_fight()
	await _attacked_while_up()
	await _too_late()
	_run.close()
	quit(_t.verdict())


func _screen() -> String:
	var busy = _game.ctx.screen_busy
	return "holder '%s', waiting %s, settled %s, attack calm %s, banner queue %d '%s'" % [busy.showing(), busy.waiting(), busy.settled(), busy.attack_calm(), _banner().queued(), _banner().words()]


func _every_line() -> void:
	var long := []
	for id in TrickLines.LINES:
		var line: String = TrickLines.LINES[id]
		if line.split(" ", false).size() > 8:
			long.append(line)
	_t.check("every trick line is at most eight words", long.is_empty(), str(long))
	var missing := []
	for list: Array in [CombatEntries.ENTRIES, BossEntries.ENTRIES, BossEntries.WAKING, BossEntries.MIND, WorldEntries.ENTRIES]:
		for entry: Dictionary in list:
			if TrickLines.of(String(entry["id"])) == "":
				missing.append(entry["id"])
	_t.check("every trick a machine, a boss or the ground can teach has its line", missing.is_empty(), str(missing))


func _banner():
	return _game.presentation.banner


func _wait_s(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


# Steps the game with no machine about but the test's own attacker.
func _quiet_s(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		for enemy in get_nodes_in_group("enemy"):
			enemy.queue_free()
		_game.ctx.screen_busy.fight_over()
		await physics_frame


# Waits out the first lines of a run.
func _calm_screen() -> void:
	var busy = _game.ctx.screen_busy
	var quiet := 0.0
	for i in 60:
		await _quiet_s(1.0)
		quiet = quiet + 1.0 if busy.showing() == "" and busy.settled() and busy.attack_calm() else 0.0
		if quiet >= 2.0:
			break
	_t.check("planted control: the screen is quiet", quiet >= 2.0, "holder '%s'" % busy.showing())


# Stands for a crew that is attacking the ball.
func _attack(on: bool) -> void:
	if on:
		_attacker = Node3D.new()
		_game.add_child(_attacker)
		_attacker.add_to_group(AttackBudget.ATTACKING)
	else:
		_attacker.free()


# Seconds until a banner shows the line, or -1.
func _shown_after(line: String, seconds: float) -> float:
	var tick := 1.0 / Engine.physics_ticks_per_second
	for i in roundi(seconds / tick):
		if _banner().showing() and _banner().words().begins_with(line):
			return i * tick
		await _quiet_s(tick)
	return -1.0


func _earn(id: String) -> void:
	_game.ctx.screen_busy.step(ScreenBusy.GIFT_REST_S)
	_game.events.synergy_discovered.emit(id, "enemy", true)


func _calm() -> void:
	_earn("counter_ram")
	var at := await _shown_after(TrickLines.of("counter_ram"), 8.0)
	_t.check("in a calm park the trick is said at once", at >= 0.0 and at < 1.0, "%.2f s; %s" % [at, _screen()])
	var words: String = _banner().words()
	_t.check("the line is what the player did, the name under it", words == "%s / Counter-ram" % TrickLines.of("counter_ram"), words)
	var card: Rect2 = _banner().card_rect()
	var ball: Vector2 = root.get_camera_3d().unproject_position(_game.player.shown_position())
	_t.check("it does not lie on the ball", card.has_area() and not card.has_point(ball), "card %s, ball %s" % [card, ball])
	await _quiet_s(20.0)


func _one_fight() -> void:
	_attack(true)
	await _wait_s(0.2)
	_earn("chain")
	_earn("crush_chain")
	var during := await _shown_after(TrickLines.of("chain"), 10.0)
	_t.check("nothing comes while a machine attacks", during < 0.0 and not _banner().showing(), "%.2f s, '%s'" % [during, _banner().last_title])
	_attack(false)
	var after := await _shown_after(TrickLines.of("chain"), 12.0)
	_t.check("after three quiet seconds one trick comes", after >= 2.9 and after < 5.0, "%.2f s; %s" % [after, _screen()])
	await _quiet_s(5.0)
	var second := await _shown_after(TrickLines.of("crush_chain"), 30.0)
	_t.check("the second trick of the same fight goes to the logbook", second < 0.0, "%.2f s" % second)


func _attacked_while_up() -> void:
	_earn("parting_shot")
	var at := await _shown_after(TrickLines.of("parting_shot"), 8.0)
	_t.check("planted control: the trick is up", at >= 0.0, "%.2f s; %s" % [at, _screen()])
	_attack(true)
	await _wait_s(0.3)
	_t.check("an attack takes it down", not _banner().showing(), _banner().last_title)
	_attack(false)
	var again := await _shown_after(TrickLines.of("parting_shot"), 12.0)
	_t.check("barely read, it comes again after the fight", again >= 2.9, "%.2f s" % again)
	await _quiet_s(20.0)


func _too_late() -> void:
	_attack(true)
	await _wait_s(0.2)
	_earn("shield_vault")
	await _quiet_s(61.0)
	_attack(false)
	var at := await _shown_after(TrickLines.of("shield_vault"), 15.0)
	_t.check("after a minute the trick is left to the logbook", at < 0.0, "%.2f s" % at)
