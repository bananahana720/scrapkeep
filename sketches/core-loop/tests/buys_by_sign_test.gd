# smoke: solo timeout=900s fixed-fps=60
extends SceneTree

# At the rack on the road the use key buys the piece whose sign is on the screen with that key, and nothing else: once the
# ball is past and the sign is gone, no press costs a cog. Everywhere else, and with too few cogs, the key throws the pole
# of the pilot who can. A device beside the rack has the key first, and then the sign shows none. Rolling up to the rack,
# neither the goal's lamp nor a key hint stays on a price. `--hz=60` plays at one tick rate only.
# PLANT --plant-short-key -> [the sign shows the key long enough to press it]
# PLANT --plant-blind-key -> [the key buys nothing without a sign]
# PLANT --plant-hasty-key -> [a press as the sign turns to the next piece buys nothing]
# PLANT --plant-lost-key -> [a press as the sign turns throws no pole]
# PLANT --plant-loose-press -> [the press that bought it is answered]
# PLANT --plant-greedy-rack -> [too few cogs: the key throws the pole]
# PLANT --plant-deaf-rack -> [the sign shows no key beside a device]
# PLANT --plant-stubborn-lamp -> [the lamp makes way for a price]
const Intent := preload("res://src/movement/intent.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const Interactables := preload("res://src/world/interactables.gd")
const Device := preload("res://src/world/device.gd")
const ContinuedRun := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")

const SABLE := 0
const PARK := 2
const RATES := [60, 90, 120]
const SPEEDS := [8.0, 16.0, 26.0]
const PURSE := 5000
# Longer than the lamp takes to go out, and than a key hint takes to change sides.
const MAKES_WAY_S := 0.35
# A person sees the key and presses it in this time.
const PRESS_S := 0.5
# hook_racks.gd TURN_S.
const TURN_S := 0.2

var t := T.new("buys_by_sign_test")
var _run: ContinuedRun
var _game
var _source := Intent.Scripted.new()
var _rack
var _way := Vector3.ZERO
# What was bought while no sign showed it with the key.
var _unsigned := []
# Whether the use key was still taken right after each purchase, in the same tick.
var _answered := []


func _initialize() -> void:
	if not t.refused:
		_play.call_deferred()


func _play() -> void:
	var usual := Engine.physics_ticks_per_second
	for hz: int in RATES:
		if Array(OS.get_cmdline_user_args()).any(func(arg: String) -> bool: return arg.begins_with("--hz=") and arg != "--hz=%d" % hz):
			continue
		Engine.physics_ticks_per_second = hz
		seed(1)
		_run = ContinuedRun.new(self, "buys_by_sign_%d" % hz)
		await _run.start(PARK, SABLE)
		_game = _run.game
		_game.ctx.calm = true
		_game.player.source = _source
		# The tall mast over the goal stands in for the lamp wherever it can be seen, and here the lamp is asked for.
		var mast = _game.world.goal_mast
		_game.world.goal_mast = null
		mast.hide()
		_rack = await _run.selling()
		_game.build.racks.bought.connect(_on_bought)
		if t.check("%d Hz: paid pieces hang on the road" % hz, _rack != null):
			_way = -_rack.global_basis.z
			for speed: float in SPEEDS:
				await _passes("%d Hz, %d m/s" % [hz, speed], speed)
			await _turns("%d Hz" % hz)
			await _device("%d Hz" % hz)
			await _pole("%d Hz" % hz)
			await _keeps("%d Hz" % hz)
			await _buys("%d Hz" % hz)
		_game.world.goal_mast = mast
		_run.close()
	Engine.physics_ticks_per_second = usual
	quit(t.verdict())


func _hook():
	return _rack.hooks[1]


# Puts the ball this far before the middle piece, on the way to it, with the lens behind it.
func _sets_out(before: float, speed: float) -> void:
	var from: Vector3 = _hook().global_position - _way * before
	_game.camera.snap(_way)
	_game.player.reset_to(_game.ctx.terrain.drop_point(from.x, from.z, 1.05), _way * speed)
	await _run.ticks(2)


func _along() -> float:
	return (_game.player.ball_position() - _hook().global_position).dot(_way)


func _presses() -> void:
	_source.press["mount_pressed"] = true


func _signed() -> bool:
	return _game.hud.rack_name.rect().has_area()


func _keyed() -> bool:
	return _signed() and _game.hud.rack_name.plate.keycap != ""


func _on_bought(row: Dictionary) -> void:
	if T.plant_active("--plant-loose-press"):
		var racks = _game.build.racks
		_game.player.interact_claim = func(_face: bool) -> bool: return racks.can_buy() or racks.turning()
	_answered.append(_game.player.use_taken())
	if not _keyed() or not _game.hud.rack_name.offers(row):
		_unsigned.append(row["id"])


# Past the piece at an even speed, and a press on every tick once its sign is gone.
func _passes(label: String, speed: float) -> void:
	_game.run.cogs = PURSE
	_unsigned.clear()
	await _sets_out(28.0, speed)
	var keyed := 0.0
	var clock := Engine.get_physics_frames()
	var pressed := 0
	var lamp_far := 0
	var lamp_on := 0.0
	var hint_on := 0.0
	var worst := {"lamp": 0.0, "hint": 0.0}
	for i in _ticks(60.0 / speed):
		_game.player.set_velocity_now(_way * speed + Vector3.UP * minf(0.0, _game.player.body().linear_velocity.y), "test")
		if _along() > 0.0 and not _signed():
			_presses()
			pressed += 1
			if T.plant_active("--plant-blind-key") and _along() < 9.0:
				_game.build.racks.sign_offers = Callable()
		if T.plant_active("--plant-stubborn-lamp"):
			_game.hud.edge_markers.price_rects.clear()
			_game.hud.edge_markers.set_process(false)
		await physics_frame
		await process_frame
		# One turn of this loop can be more than one tick.
		var step := float(Engine.get_physics_frames() - clock) / Engine.physics_ticks_per_second
		clock = Engine.get_physics_frames()
		if _keyed() and not (T.plant_active("--plant-short-key") and _along() < -9.0):
			keyed += step
		lamp_on = lamp_on + step if _on_a_price(_lamps()) else 0.0
		hint_on = hint_on + step if _on_a_price(_game.hud.key_glyphs.last_rects(), true) else 0.0
		worst.lamp = maxf(worst.lamp, lamp_on)
		worst.hint = maxf(worst.hint, hint_on)
		lamp_far += int(not _lamps().is_empty())
		if _along() > 16.0:
			break
	_game.build.racks.sign_offers = _game.hud.rack_name.offers
	_game.hud.edge_markers.set_process(true)
	t.check(label + ": the sign shows the key long enough to press it", keyed >= PRESS_S, "%.2f s" % keyed)
	t.check(label + ": the key buys nothing without a sign", pressed > 0 and _game.run.cogs == PURSE and _rack.purchases == 0 and _unsigned.is_empty(), "%d presses, %d cogs" % [pressed, _game.run.cogs])
	t.check(label + ": the lamp makes way for a price", lamp_far > 0 and worst.lamp <= MAKES_WAY_S, "%.2f s on it, drawn in %d frames" % [worst.lamp, lamp_far])
	t.check(label + ": a key hint makes way for the sign", worst.hint <= MAKES_WAY_S, "%.2f s on it" % worst.hint)


func _lamps() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for mark in _game.hud.edge_markers.shown():
		if mark.has("lamp"):
			var size: Vector2 = EdgeMarkers.LAMP_SIZE * mark.scale
			out.append(Rect2(mark.lamp - size * 0.5, size))
	return out


func _on_a_price(marks: Array[Rect2], sign_only := false) -> bool:
	var prices: Array[Rect2] = []
	if not sign_only:
		prices = _game.build.racks.price_rects(_game.camera.cam, _game.player.shown_position())
	if _game.hud.rack_name.rect().has_area():
		prices.append(_game.hud.rack_name.rect())
	return marks.any(func(mark: Rect2) -> bool: return prices.any(func(price: Rect2) -> bool: return price.intersects(mark)))


# The key goes from one piece to the next: a press at that moment was meant for the first.
func _turns(label: String) -> void:
	_game.run.cogs = PURSE
	var side: Vector3 = _rack.hooks[0].global_position - _hook().global_position
	await _stands(7.0, side * 0.6)
	var racks = _game.build.racks
	var first: String = racks.on_the_key().get("id", "")
	var from: Vector3 = _hook().global_position - _way * 7.0 - side * 0.6
	_game.player.reset_to(_game.ctx.terrain.drop_point(from.x, from.z, 1.05), Vector3.ZERO)
	await _run.ticks(3)
	for i in _ticks(TURN_S - 0.1):
		if T.plant_active("--plant-hasty-key"):
			racks.step(_game.player.ball_position(), Vector3.ZERO, 1.0)
		_presses()
		await physics_frame
	t.check(label + ": a press as the sign turns to the next piece buys nothing", first != "" and _rack.purchases == 0 and _game.run.cogs == PURSE, "%d cogs" % _game.run.cogs)
	await _stands(7.0, side * -0.6)
	t.check(label + ": and then the key is there for the next piece", _keyed() and not racks.on_the_key().get("id", "") in ["", first])


func _stands(before: float, aside := Vector3.ZERO) -> void:
	for i in _ticks(0.6):
		if i % 4 == 0:
			var from: Vector3 = _hook().global_position - _way * before + aside
			_game.player.reset_to(_game.ctx.terrain.drop_point(from.x, from.z, 1.05), Vector3.ZERO)
			_game.camera.snap(_way)
		await physics_frame
		await process_frame


func _device(label: String) -> void:
	_game.run.cogs = PURSE
	await _stands(7.0)
	t.check(label + ": the sign shows the key", _keyed())
	var probe := Device.new()
	var interact = _game.world.interact
	interact.add_child(probe)
	probe.global_position = _game.player.ball_position()
	probe.setup(_game.ctx, interact, {"id": "beside_the_rack"})
	interact.register(probe)
	var armed := []
	var hears := func(_family: String, id: String, _at: Vector3) -> void: armed.append(id)
	_game.events.interact_armed.connect(hears)
	if T.plant_active("--plant-deaf-rack"):
		process_frame.connect(_deafen)
	await _stands(7.0)
	t.check(label + ": the sign shows no key beside a device", _signed() and not _keyed())
	_presses()
	await _run.ticks(3)
	t.check(label + ": the device has the key", armed == ["beside_the_rack"] and _game.run.cogs == PURSE and _rack.purchases == 0, str(armed))
	if process_frame.is_connected(_deafen):
		process_frame.disconnect(_deafen)
	_game.events.interact_armed.disconnect(hears)
	interact.unregister(probe)
	probe.free()


func _deafen() -> void:
	_game.build.racks.key_busy = false


func _pole(label: String) -> void:
	var turns := ["turn_s_standing"]
	_game.player.tree.restore_turns(turns)
	_game.run.craft_turns.assign(turns)
	var poles = _game.combat.poles
	_game.run.cogs = 1
	await _stands(7.0)
	if T.plant_active("--plant-greedy-rack"):
		_game.player.interact_claim = func(_face: bool) -> bool: return true
	var before: int = poles.thrown
	t.check(label + ": with too few cogs the sign shows no key", _signed() and not _keyed())
	_presses()
	await _run.ticks(3)
	t.check(label + ": too few cogs: the key throws the pole", poles.thrown == before + 1 and _game.run.cogs == 1, "%d thrown" % (poles.thrown - before))
	_game.run.cogs = PURSE
	await _stands(-6.0)
	before = poles.thrown
	t.check(label + ": past the rack there is no sign", not _signed())
	_presses()
	await _run.ticks(3)
	t.check(label + ": past the rack the key throws the pole", poles.thrown == before + 1 and _game.run.cogs == PURSE, "%d thrown, %d cogs" % [poles.thrown - before, _game.run.cogs])


# With the pole in hand: as the sign turns to the next piece, the press goes to nobody.
func _keeps(label: String) -> void:
	var side: Vector3 = _rack.hooks[0].global_position - _hook().global_position
	await _stands(7.0, side)
	var racks = _game.build.racks
	var poles = _game.combat.poles
	var claim: Callable = _game.player.interact_claim
	if T.plant_active("--plant-lost-key"):
		_game.player.interact_claim = func(face: bool) -> bool: return not racks.turning() and claim.call(face)
	var before: int = poles.thrown
	var from: Vector3 = _hook().global_position - _way * 7.0 - side
	_game.player.reset_to(_game.ctx.terrain.drop_point(from.x, from.z, 1.05), Vector3.ZERO)
	await _run.ticks(3)
	var ready: bool = _game.player.pole_ready() and racks.turning()
	for i in _ticks(TURN_S - 0.1):
		_presses()
		await physics_frame
	_game.player.interact_claim = claim
	t.check(label + ": a press as the sign turns throws no pole", ready and poles.thrown == before and _game.run.cogs == PURSE, "ready %s, %d thrown, %d cogs" % [ready, poles.thrown - before, _game.run.cogs])


# With the pole in hand too, the piece on the sign goes first.
func _buys(label: String) -> void:
	_game.run.cogs = PURSE
	_answered.clear()
	await _stands(7.0)
	var before: int = _game.combat.poles.thrown
	var price: int = _rack.price(_hook().row)
	t.check(label + ": before the rack the sign shows the key again", _keyed())
	_presses()
	await _run.ticks(3)
	t.check(label + ": and the key buys the piece", _game.run.cogs == PURSE - price and _rack.purchases == 1 and _unsigned.is_empty() and _game.combat.poles.thrown == before, "%d cogs" % _game.run.cogs)
	t.check(label + ": the press that bought it is answered", _answered == [true], str(_answered))


func _ticks(seconds: float) -> int:
	return roundi(seconds * Engine.physics_ticks_per_second)
