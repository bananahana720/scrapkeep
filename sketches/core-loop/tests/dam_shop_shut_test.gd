# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# A rack of wares stands at the run-up to the Dam's gates and one at the bend. While the Warden there fights they are down in
# the ground: nothing of them is seen, named, for sale or in the way, and a buy cannot happen by rolling through their place.
# What is kept of the run knows them at their place all the same. After the win they come up where they stood, once a prize is
# taken, the ball is far from the prizes or their time is over, and never before the wreck is gone. No rack begins to move
# through a ball beside it; one that wants to go down is closed until the ball is off. They come up at once for a ball that has left the fight, without a flicker at the border, and the next life finds
# them up. The park's row says how far from the Warden this reaches, and without a word it takes in both.
# Plants, each must turn this red: --plant-stays-up, --plant-stays-down, --plant-sinks-in-save.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("dam_shop_shut_test")
var game
var racks


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.run.set_max_hp(99999.0)
	game.run.heal(99999.0)
	racks = game.build.racks
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		# With the run's gift on it, and with paid wares.
		await _one_fight("%d Hz, gift" % hz if hz == 60 else "%d Hz, wares" % hz)
		await _leaves("%d Hz, leaving" % hz)
		if game.run.start_pick_pending():
			game.run.start_pick["taken"] = "cogs"
	await _prizes_first()
	await _near()
	await _dies()
	await _row_says()
	game.free()
	quit(t.verdict())


func _rack(spot := "ring_line"):
	var here: Array = racks.racks.filter(func(rack) -> bool: return rack.spot == spot)
	return here[0] if here.size() == 1 else null


func _wait(seconds: float, at: Vector3) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		game.player.reset_to(at, Vector3.ZERO)
		await physics_frame


# The highest point that is drawn, over the ground at the rack's place.
func _stands(rack) -> float:
	var high := -INF
	for piece: MeshInstance3D in rack.find_children("*", "MeshInstance3D", true, false):
		if piece.is_visible_in_tree():
			high = maxf(high, (piece.global_transform * piece.get_aabb()).end.y)
	return high - game.ctx.terrain.height(rack.seat.x, rack.seat.z)


func _open_hooks(rack) -> int:
	return rack.hooks.filter(func(hook) -> bool: return hook.open).size()


func _kept_at() -> Array:
	var kept: Array = racks.as_it_stands()["racks"].filter(func(row: Dictionary) -> bool: return row["spot"] == "ring_line")
	return [] if kept.is_empty() else [kept[0]["at"]]


# When the rack begins to move, when it stands, and the reasons it names on the way.
func _rise(rack, seconds: float, at: Vector3) -> Dictionary:
	var out := {"starts": INF, "stands": INF, "reasons": []}
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		game.player.reset_to(at, Vector3.ZERO)
		await physics_frame
		if not is_instance_valid(rack):
			t.check("the ball is still in the park where the rack stands", false, str(at))
			return out
		var now := float(i + 1) / Engine.physics_ticks_per_second
		if rack.down < 1.0:
			out.starts = minf(out.starts, now)
		if rack.down == 0.0:
			out.stands = minf(out.stands, now)
		elif rack.rises_for != "" and rack.rises_for not in out.reasons:
			out.reasons.append(rack.rises_for)
	return out


# This far from the Warden's home, straight before the gates.
func _off(metres: float) -> Vector3:
	return game.ctx.terrain.drop_point(game.flow.warden.home.x, game.flow.warden.home.z - metres, 1.05)


# A new Warden asleep, and both racks hung.
func _begin(retry := false) -> void:
	game.flow.enter_stage(1, Vector3.ZERO, retry)
	await physics_frame
	await physics_frame
	await _wait(0.5, game.ctx.terrain.drop_point(165.0, 470.0, 1.05))
	await _wait(1.0, _off(100.0))


func _fight() -> void:
	game.ctx.spawner.strike(game.flow.warden, "bolt", 1.0)
	await _wait(1.3, _off(100.0))


func _downs() -> Array:
	return [_rack().down, _rack("ring_bend").down]


func _leaves(when: String) -> void:
	await _begin()
	await _fight()
	t.eq(when + ": the rack at the bend is down too", _downs(), [1.0, 1.0])
	for metres in [160.0, 130.0, 160.0]:
		await _wait(racks.LEFT_S - 0.3 if metres > racks.LEFT_M else 0.3, _off(metres))
	t.eq(when + ": too short outside, twice, moves nothing", _downs(), [1.0, 1.0])
	await _wait(0.3, _off(130.0))
	var bend = _rack("ring_bend")
	var rise := await _rise(bend, racks.LEFT_S + 1.5, _off(160.0))
	t.check(when + ": who stays outside finds them up", absf(rise.starts - racks.LEFT_S) < 0.06 and absf(rise.stands - racks.LEFT_S - racks.SINK_S) < 0.06 and _rack().down == 0.0, str(rise))
	t.eq(when + ": they come up because the ball has left", rise.reasons, [racks.AWAY])
	t.check(when + ": and the fight is still on", game.flow.big_fight_on())
	var moved := false
	for i in 6:
		await _wait(0.4, _off(130.0 if i % 2 == 0 else 160.0))
		moved = moved or _downs() != [0.0, 0.0]
	t.check(when + ": dawdling at the border moves nothing", not moved)
	await _wait(1.2, _off(100.0))
	t.eq(when + ": back in the fight they go down", _downs(), [1.0, 1.0])
	await _wait(racks.LEFT_S + 0.5, _off(130.0))
	t.eq(when + ": and stay down between the borders", _downs(), [1.0, 1.0])
	await _wait(1.0, _off(160.0))
	var far := _off(160.0)
	game.flow.unseal()
	game.ctx.events.reward_chosen.emit("")
	rise = await _rise(bend, 5.0, far)
	t.eq(when + ": a win from far off is a win", rise.reasons, [racks.WIN])
	t.check(when + ": and waits for the wreck like any other", absf(rise.starts - racks.WRECK_S) < 0.06, str(rise))


# A place at least so far from every prize and off the rack, on the rack's side: past the arches the way out takes the ball.
func _from_prizes(metres: float) -> Vector3:
	var offers: Array = game.build.gates.offers
	var middle := Vector3.ZERO
	for offer: Dictionary in offers:
		middle += offer["at"] / offers.size()
	var rack = _rack()
	var way: Vector3 = (Vector3(rack.seat.x, 0.0, rack.seat.z) - Vector3(middle.x, 0.0, middle.z)).normalized()
	for step in 200:
		var at: Vector3 = game.ctx.terrain.drop_point(middle.x + way.x * step, middle.z + way.z * step, 1.05)
		if rack.off(at) > racks.BALL_M and offers.all(func(offer: Dictionary) -> bool: return at.distance_to(offer["at"]) > metres):
			return at
	t.check("there is a place %d m from the prizes" % metres, false)
	return _off(100.0)


func _prizes_first() -> void:
	for how: String in ["time", "taken", "far"]:
		await _begin()
		await _fight()
		game.flow.unseal()
		# Until the wreck is gone and the prizes stand, by their place: from 40 m off the shop would come before they are looked at.
		await _wait(5.0, game.ctx.terrain.drop_point(8.0, 541.0, 1.05))
		var gates = game.build.gates
		t.check("prizes, %s: they stand" % how, gates.visible and gates.is_open())
		if not gates.is_open():
			continue
		var rack = _rack()
		var by := _from_prizes(20.0)
		var rise := await _rise(rack, 6.0, by)
		if not is_instance_valid(rack):
			continue
		var near: bool = gates.offers.any(func(offer: Dictionary) -> bool: return by.distance_to(offer["at"]) < racks.PRIZE_M)
		t.check("prizes, %s: while the ball is by them no shop comes" % how, rise.starts == INF and near, str([rise, by]))
		match how:
			"taken":
				game.ctx.events.reward_chosen.emit("")
				rise = await _rise(rack, 2.5, by)
				t.check("one is taken: it comes a second later", absf(rise.starts - racks.TAKEN_S) < 0.06 and rise.reasons == [racks.WIN], str(rise))
			"far":
				rise = await _rise(rack, 1.5, _from_prizes(racks.PRIZE_M + 2.0))
				t.check("the ball is far from all of them: it comes", rise.starts < 0.06 and rise.reasons == [racks.WIN], str(rise))
			"time":
				rise = await _rise(rack, 8.5, by)
				t.check("nobody has taken one: still no shop", rise.starts == INF, str(rise))
				# Taken so late that the second would end after the 20 s.
				game.ctx.events.reward_chosen.emit("")
				rise = await _rise(rack, 2.5, by)
				t.check("it comes 20 s after the win and no later", absf(rise.starts + 19.5 - racks.PRIZE_S) < 0.1, str(rise))


# The ball stands under the beam, or before a post, as the fight begins and as the rack wants to come back.
func _near() -> void:
	for aside: float in [0.0, 8.0]:
		var what := "the ball %d m aside" % aside
		await _begin()
		var rack = _rack()
		var under: Vector3 = rack.seat + rack.global_basis.x * aside
		under = game.ctx.terrain.drop_point(under.x, under.z, 1.05)
		var off: Vector3 = rack.seat - rack.global_basis.z * (racks.BALL_M + 1.0)
		off = game.ctx.terrain.drop_point(off.x, off.z, 1.05)
		await _wait(0.5, under)
		game.ctx.spawner.strike(game.flow.warden, "bolt", 1.0)
		await _wait(1.5, under)
		t.check(what + ": the fight begins, nothing comes down through it", game.flow.big_fight_on() and rack.down == 0.0, "%.2f" % rack.down)
		t.check(what + ": but the rack is closed, dark and nameless", _open_hooks(rack) == 0 and racks.ahead().is_empty() and rack.hooks.all(func(hook) -> bool: return hook.lit <= 0))
		await _wait(racks.SINK_S + 0.1, off)
		t.eq(what + ": it goes down once the ball is off", rack.down, 1.0)
		game.flow.unseal()
		# Once with a prize taken, once until the prizes' time is over.
		if aside == 0.0:
			game.ctx.events.reward_chosen.emit("")
		var rise := await _rise(rack, (racks.WRECK_S if aside == 0.0 else racks.PRIZE_S) + 2.0, under)
		t.check(what + ": after the win nothing comes up through it", rise.starts == INF, str(rise))
		rise = await _rise(rack, 1.5, off)
		t.check(what + ": it is not forgotten and comes up once the ball is off", rise.starts < 0.06 and rise.stands < 1.0 and rise.reasons == [racks.WIN], str(rise))


func _dies() -> void:
	await _begin()
	await _fight()
	t.eq("before the death both are down", _downs(), [1.0, 1.0])
	game.ctx.events.player_died.emit()
	await physics_frame
	t.check("the life is over", not game.flow.in_play())
	await _begin(true)
	t.eq("the next life finds both up", _downs(), [0.0, 0.0])
	t.check("and open", _open_hooks(_rack()) > 0 and _stands(_rack()) > 5.0)


func _row_says() -> void:
	var row: Dictionary = game.ctx.terrain.map().park["landmark"]["warden"]
	var said = row.get("shuts_racks_m")
	for metres in [100.0, 210.0]:
		row["shuts_racks_m"] = metres
		await _begin()
		await _fight()
		t.eq("the park's row says %d m" % metres, _downs(), [1.0, 1.0 if metres > 200.0 else 0.0])
	row.erase("shuts_racks_m")
	await _begin()
	await _fight()
	t.eq("the park's row says nothing: both are down", _downs(), [1.0, 1.0])
	if said != null:
		row["shuts_racks_m"] = said


func _one_fight(when: String) -> void:
	await _begin()
	var w = game.flow.warden
	var before := _off(100.0)
	var rack = _rack()
	t.check(when + ": before the fight the rack at the run-up is up and open", rack != null and _stands(rack) > 5.0 and _open_hooks(rack) > 0 and not game.flow.engaged())
	if rack == null:
		return
	var seat: Vector3 = rack.global_position
	var kept := _kept_at()
	var parts: int = game.run.parts.size()
	var cogs: int = game.run.cogs
	game.ctx.spawner.strike(w, "bolt", 1.0)
	await _wait(1.3, before)
	t.check(when + ": the fight is on", game.flow.engaged() and game.flow.big_fight_on())
	rack = _rack()
	var up: float = 9.0 if T.plant_active("--plant-stays-up") else _stands(rack)
	t.check(when + ": in the fight nothing of it is seen", up < 0.0, "%.1f m" % up)
	t.eq(when + ": nothing hangs open", _open_hooks(rack), 0)
	var spot := Vector2(seat.x, seat.z)
	t.eq(when + ": and nothing is offered there", racks.wares().filter(func(ware: Dictionary) -> bool:
		return ware["id"] != "" and Vector2(ware["at"].x, ware["at"].z).distance_to(spot) < 15.0), [])
	var named := false
	for x: float in [-6.0, 0.0, 6.0]:
		for i in 8:
			var at: Vector3 = rack.seat + rack.global_basis * Vector3(x, 2.4, 4.0 - i)
			racks.step(at, -rack.global_basis.z * 20.0, 1.0 / Engine.physics_ticks_per_second)
			named = named or not racks.ahead().is_empty()
	t.check(when + ": no name stands in its place", not named)
	t.eq(when + ": rolling through its place buys nothing", [game.run.parts.size(), game.run.cogs], [parts, cogs])
	var now := [Vector3.ZERO] if T.plant_active("--plant-sinks-in-save") else _kept_at()
	t.eq(when + ": the run keeps it at its place", now, kept)
	game.flow.unseal()
	game.ctx.events.reward_chosen.emit("")
	var rise := await _rise(rack, 5.0, before)
	t.check(when + ": with a prize taken at once it waits until the wreck is gone, then takes its time", absf(rise.starts - racks.WRECK_S) < 0.06 and absf(rise.stands - racks.WRECK_S - racks.SINK_S) < 0.06, str(rise))
	t.eq(when + ": it comes up for the win", rise.reasons, [racks.WIN])
	rack = _rack()
	var back: float = -1.0 if T.plant_active("--plant-stays-down") else _stands(rack)
	t.check(when + ": with the win it is up again and open", back > 5.0 and _open_hooks(rack) > 0, "%.1f m, %d open" % [back, _open_hooks(rack)])
	t.check(when + ": where it stood", rack.global_position.distance_to(seat) < 0.01, str([rack.global_position, seat]))
