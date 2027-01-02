extends SceneTree

const Game := preload("res://src/game.gd")
const Parts := preload("res://src/build/parts.gd")
const Player := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const Harness := preload("res://tools/support/boss_harness.gd")
var t := preload("res://tests/support/t.gd").new("activities_route_incentives_test")


class Fixture extends "res://src/world/activities.gd":
	func spawn(kind: String) -> Site:
		var site := _build(kind, Vector2.ZERO, {"id": kind, "pay": {"scrap": 1}})
		sites.append(site)
		return site

	func complete(site: Site, at: Vector3) -> void:
		_finish(site, at)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	Harness.start_run(game)
	await process_frame
	var acts := Fixture.new()
	game.add_child(acts)
	acts.ctx = game.ctx
	var run = game.run
	var paid := []
	game.events.part_gained.connect(func(key: String, source: String): paid.append([key, source]))
	run.add_part("hot_rivets", "test")
	var rewards := {}
	for id in ["enemy_camp", "hold_the_relay", "hauler_bounty", "surge_run", "ambush_altar"]:
		var maker: String = game.build.maker_target()
		var price: int = run.cogs
		var curses: int = run.curse_stacks()
		paid.clear()
		var at := Vector3(100, 10, 100)
		var site := acts.spawn(id)
		t.eq(id + " scrap fixed", site.rule.pay.scrap, 180)
		site.stakes.near = true
		t.check(id + " preview", "%d cogs" % site.rule.pay.cogs in str(site.stakes.shown_lines()))
		acts.complete(site, at)
		game.player.reset_to(at)
		acts.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
		acts.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
		t.eq(id + " one pickup", paid.count([site.pickup_part, site.rule.pay.source]), 1)
		game.player.reset_to(Vector3.ZERO)
		var part: String = site.pickup_part
		rewards[id] = run.cogs - price
		t.eq(id + " displayed cogs paid", rewards[id], site.rule.pay.get("cogs"))
		match id:
			"enemy_camp":
				t.eq("starter", Parts.rarity_of(part), "common")
			"hold_the_relay":
				t.check("targets a held maker", maker != "" and Parts.maker_of(part) == maker, part)
			"hauler_bounty":
				t.check("impact weapon", Parts.bucket_of(part) == "weapon" and Parts.is_high_impact(part), part)
			"surge_run":
				t.check("movement or heat", Parts.bucket_of(part) == "movement" or "heat" in Parts.tags_of(part), part)
			"ambush_altar":
				t.check("rare or better", Parts.rarity_of(part) in ["rare", "relic"])
				t.eq("one curse for collecting", run.curse_stacks(), curses + 1)
		acts.clear()
	t.check("camp pays more than bounty", rewards.enemy_camp > rewards.hauler_bounty)
	for fast in [false, true]:
		var site := acts.spawn("surge_run")
		var model := preload("res://src/world/surge_run.gd").new({"ring": Vector2.ZERO, "route": PackedVector2Array([Vector2.ZERO, Vector2(200, 0)])}, 20.0)
		model.front = model.gate_distances[-1] - (50.0 if fast else 5.0)
		site.course = {"model": model}
		var before: int = run.cogs
		var at := Vector3(100, 10, 100)
		acts.complete(site, at)
		game.player.reset_to(at)
		acts.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
		t.eq("surge lead bonus", run.cogs - before, 260 if fast else 160)
		game.player.reset_to(Vector3.ZERO)
		acts.clear()
	_late_prize(acts, game.run, game.player, paid, "", "rare")
	# Nothing else of this one's rarity can be had: what comes is of a rarity that the altar pays.
	_late_prize(acts, game.run, game.player, paid, "spare_frame", "")
	var overtime := preload("res://src/world/overtime.gd").new()
	var gains := []
	for rings in 4:
		overtime.rings = rings
		gains.append(overtime.next_reward())
	t.eq("increment at each bell", gains, ["+PANEL", "+RARE", "+RARE +CORE", ""])
	overtime.free()
	game.free()
	quit(t.verdict())


# The altar's prize lies there, and the ball fills up on it before it is picked up with its curse.
func _late_prize(acts: Fixture, run: RunState, ball: Player, paid: Array, first: String, rarity: String) -> void:
	if first == "":
		first = str(Parts.offer_pool(run.class_id(), [rarity]).filter(func(id: String) -> bool: return Parts.stacked_out(id, [id]))[0])
	var site := acts.spawn("ambush_altar")
	var at := Vector3(100, 10, 100)
	acts.complete(site, at)
	site.pickup_part = first
	site.pickup_parts = [first]
	run.parts.append(first)
	ball.reset_to(Vector3.ZERO)
	acts.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
	paid.clear()
	var wallet: int = run.cogs
	ball.reset_to(at)
	acts.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
	var got: Array = paid[0] if not paid.is_empty() else ["", ""]
	var gave: bool = Parts.stacked_out(first, run.parts) and got[0] not in ["", first] and (rarity == "" or Parts.rarity_of(str(got[0])) == rarity)
	var _gave := t.check("a prize that became one too many gives way to another", gave, "%s, paid %s" % [first, paid])
	var pay: Dictionary = site.rule["pay"]
	var due: int = pay["cogs"]
	var _paid := t.eq("and pays no cogs for a part too many", run.cogs - wallet, due)
	acts.clear()
