# smoke: fixed-fps=90 timeout=900s (six parks, one won fight each at three clocks)
extends SceneTree
# guards: src/ui/edge_markers.gd _beside_names _step_mast _gate_ahead markers glided
# guards: src/world/goal_mast.gd _arch_pole

# After a won fight the goal line asks for a gate, and the amber goal lamp has to say where one is. In every park,
# from the moment the line asks and wherever the ball lies round the fight's place, looking at the gates or away
# from them: one gate has the lamp and keeps it. In the picture the lamp hangs over that gate's arch, on the yard
# mast or on the screen; outside the picture an arrow with the arch on its lamp points to it. The mast is bolted
# onto the arch, above every rolling ball. On the way in one amber mark stays up, and its lamp covers no name.
# PLANT --plant-top    -> [the lamp hangs over the arch]
# PLANT --plant-dark   -> [on the way in one amber mark is always up]
# PLANT --plant-turn   -> [its arrow carries the arch]
# PLANT --plant-call   -> [no arrow calls the ball away]
# PLANT --plant-low    -> [the mast stands on the arch, above every rolling ball]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")

const RATES := [60, 90, 120]
const PARKS := [1, 2, 3, 4, 5, 6]
# Seconds the line may ask before the lamp is there.
const LATE_S := 0.3
const RINGS := [15.0, 40.0]
const SPOTS := 4
# How far beside the middle of the arch the lamp may hang, in metres and in pixels.
const OVER_M := 1.5
const OVER_PX := 45.0
const BY_NAME_PX := 30.0
const SLIDES_S := 0.3
# Never by the name of the next gate.
const BY_NAME_MOST_PX := 160.0
# The way in to the gate, where its name is up: metres before the arch, and how high the ball flies there.
const NEAR_M := [40.0, 32.0, 26.0, 20.0, 15.0, 11.0, 8.0]
const HIGH_M := [1.05, 12.0, 30.0]
const NEAR_S := 0.4
const TURN_DEG := 25.0
# How far before the arch a ride to another gate begins, and its speed.
const RIDE_M := 24.0
const RIDE_MPS := 22.0
# Long enough for the lamp to slide from one side of the picture to where it belongs after the ball was moved.
const SETTLE_S := 1.0
const HALF_ARCH := 4.0
# Higher than a rolling ball reaches, with air.
const CLEAR_M := 6.0

var _t := T.new("gate_lamp_test")
var _game
var _source := Intent.Scripted.new()


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	root.size = Vector2i(1920, 1080)
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.force_warden = true
	await _ticks(3)
	for stage: int in PARKS:
		for hz: int in RATES:
			Engine.physics_ticks_per_second = hz
			await _park(stage, hz)
	Engine.physics_ticks_per_second = 60
	quit(_t.verdict())


func _park(stage: int, hz: int) -> void:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 1200:
		if _game.run.stage == stage and _game.ctx.terrain.is_ready(stage) and is_instance_valid(_game.flow.warden):
			break
		await physics_frame
	await _ticks(20)
	var label := "%s %d Hz" % [_game.ctx.terrain.map().title, hz]
	var warden = _game.flow.warden
	if not _t.check("%s: a Warden stands" % label, is_instance_valid(warden)):
		return
	var home: Vector3 = warden.global_position
	_put(home + Vector3(RINGS[0], 0.0, 0.0), home)
	await _ticks(20)
	warden.give_out()
	for i in 3 * hz:
		if not _game.flow.sealed:
			break
		await physics_frame
	if not _t.eq("%s: the fight is won" % label, _game.flow.state_name(), "gates"):
		return
	# As soon as the line asks.
	var asked := -1
	var there := -1
	for i in 5 * hz:
		await physics_frame
		if _game.flow.state_name() != "gates":
			break
		if asked < 0 and _marks().objective_id == "roll_gate":
			asked = i
		if asked >= 0 and _lamp_shown():
			there = i
			break
	_t.check("%s: the lamp is there when the line asks" % label, asked >= 0 and there >= 0 and float(there - asked) / hz <= LATE_S,
		"after %.2f s" % (float(there - asked) / hz) if there >= 0 else "never")
	for i in 4 * hz:
		if _game.build.gates.visible:
			break
		await physics_frame
	if hz != 90:
		await _past_the_marked(label, _game.build.gates.offers.duplicate(), hz)
		return
	var offers: Array = _game.build.gates.offers.duplicate()
	_foot(label, offers)
	await _way_in(label, _nearest(offers, _game.world.goal_mast.lamp_at()), offers, hz)
	var first := Vector3.INF
	var missing: Array[String] = []
	var astray: Array[String] = []
	var hops: Array[String] = []
	var seen := {"mast": 0, "lamp": 0, "arrow": 0}
	var middle: Vector3 = offers[offers.size() >> 1]["at"]
	for ring: float in RINGS:
		for k in SPOTS:
			var way := Vector3(cos(TAU * k / SPOTS), 0.0, sin(TAU * k / SPOTS))
			var spot := home + way * ring
			for look: Vector3 in [middle, spot * 2.0 - middle]:
				_put(spot, look)
				await _ticks(roundi(SETTLE_S * hz))
				if _game.flow.state_name() != "gates":
					break
				await process_frame
				var place := "%.0f m, %.0f deg, looking %s" % [ring, rad_to_deg(TAU * k / SPOTS), "there" if look == middle else "away"]
				var mark := _read(offers)
				if mark.is_empty():
					missing.append(place)
					continue
				seen[mark.by] += 1
				if mark.wrong != "":
					astray.append("%s: %s" % [place, mark.wrong])
				if first == Vector3.INF:
					first = mark.gate
				elif not first.is_equal_approx(mark.gate):
					hops.append(place)
	_t.check("%s: from everywhere round the fight something shows where a gate is" % label, missing.is_empty(), str(missing))
	_t.check("%s: the lamp hangs over the arch, or its arrow carries the arch" % label, astray.is_empty(), str(astray))
	_t.check("%s: the lamp keeps its gate" % label, first.is_finite() and hops.is_empty(), str(hops))
	print("%s: %s" % [label, seen])
	# In the Dam the slide has carried the ball out by now: its other two clocks ride there.
	if _game.flow.state_name() == "gates":
		await _past_the_marked(label, offers, hz)


func _marks():
	return _game.hud.edge_markers


func _camera() -> Camera3D:
	return _game.camera.cam


func _lamp_shown() -> bool:
	return _game.world.goal_mast.seen(_camera(), 0.0) or _marks().shown().any(func(mark): return mark.has("lamp") or (mark.has("dir") and not mark.has("head")))


# Where the lamp on the screen hangs now.
func _lamp_px() -> Vector2:
	for mark in _marks().shown():
		if mark.has("lamp"):
			return mark.lamp
	return Vector2.INF


# On the way in one amber mark stays up all the time, and its lamp covers no name on an arch.
func _way_in(label: String, gate: Vector3, offers: Array, hz: int) -> void:
	var dark: Array[String] = []
	var covers: Array[String] = []
	var named := 0
	for offer in offers:
		if not (offer.at as Vector3).is_equal_approx(gate):
			continue
		var facing: Vector3 = offer.facing
		var side := facing.cross(Vector3.UP).normalized()
		for metres: float in NEAR_M:
			for high: float in HIGH_M:
				for aside: float in [0.0, 0.6]:
					var spot: Vector3 = gate - (facing + side * aside).normalized() * metres
					var ground: float = _game.ctx.terrain.height(spot.x, spot.z)
					spot.y = maxf(ground, gate.y) + high
					for i in roundi(NEAR_S * hz):
						_hold(spot, gate)
						await physics_frame
					if _game.flow.state_name() != "gates":
						continue
					await process_frame
					# The arches change which names they show; then the lamp slides aside, for this long at the most.
					var still := 0
					var was := _lamp_px()
					for i in roundi(SLIDES_S * hz):
						if still >= 3:
							break
						_hold(spot, gate)
						await physics_frame
						await process_frame
						still = still + 1 if _lamp_px() == was else 0
						was = _lamp_px()
					var place := "%.0f m before it, %.0f m high, %.1f aside" % [metres, high, aside]
					if not _lamp_shown() or T.plant_active("--plant-dark"):
						dark.append(place)
					var names: Array[Rect2] = _game.build.gates.keep_clear_rects()
					named += names.size()
					for mark in _marks().shown():
						if mark.has("lamp") and mark.strength > 0.0:
							var box := Rect2(mark.lamp, Vector2.ZERO).grow_individual(26.0 * mark.scale, 40.0 * mark.scale, 26.0 * mark.scale, 40.0 * mark.scale)
							for name_rect in names:
								if box.grow(-1.0).intersects(name_rect):
									covers.append("%s: lamp %s on name %s" % [place, box, name_rect])
	_t.check("%s: names stand on the arches on the way in" % label, named > 0)
	_t.check("%s: on the way in one amber mark is always up" % label, dark.is_empty(), str(dark))
	_t.check("%s: the lamp covers no name on an arch" % label, covers.is_empty(), "%d places: %s" % [covers.size(), covers.slice(0, 3)])


func _hold(at: Vector3, look: Vector3) -> void:
	_game.player.reset_to(at, Vector3.ZERO)
	_game.player.body().global_position = at
	_game.camera.snap(((look - at) * Vector3(1.0, 0.0, 1.0)).normalized())


# Which gate the goal mark names now, by what, and what is wrong with it. Empty: nothing names one.
func _read(offers: Array) -> Dictionary:
	var cam := _camera()
	var mast = _game.world.goal_mast
	var held := _nearest(offers, mast.lamp_at()) if mast.visible else Vector3.INF
	for mark in _marks().shown():
		if mark.has("dir") and not mark.has("head"):
			var gate: Vector3 = mark.of[0] if mark.has("of") else held
			var wrong := "" if mark.get("glyph", "") == "obj_gate" else "the arrow's lamp has no arch"
			return {"by": "arrow", "gate": gate, "wrong": wrong if wrong != "" else _arrow_fault(cam, gate, held, mark.dir)}
		if mark.has("lamp") and mark.strength > 0.9:
			var gate: Vector3 = mark.of[0] if mark.has("of") else held
			var best := INF
			for offer in offers:
				if gate.is_finite() and not gate.is_equal_approx(offer.at):
					continue
				var top := cam.unproject_position(offer.at + Vector3.UP * 9.0)
				var foot: Vector2 = mark.lamp + Vector2(0.0, 32.0 * mark.scale)
				if T.plant_active("--plant-top"):
					foot.y = 0.0
				# An arch above the free part of the picture has its lamp at the top of that part, in line with it.
				if top.y < foot.y and not T.plant_active("--plant-top"):
					top.y = maxf(top.y, _marks().view_rect(root.get_visible_rect().size).position.y + 64.0 * mark.scale)
				# An arch whose middle still shows at the very side of the picture has its lamp at the side of the free part.
				if root.get_visible_rect().has_point(cam.unproject_position(offer.at + Vector3.UP * EdgeMarkers.ARCH_MIDDLE_M)):
					var free: Rect2 = _marks().view_rect(root.get_visible_rect().size)
					top.x = clampf(top.x, free.position.x, free.end.x)
				if foot.distance_to(top) < best:
					best = foot.distance_to(top)
					gate = offer.at
			# Where a name stands in its place the lamp hangs right by the names.
			var box := Rect2(mark.lamp, Vector2.ZERO).grow_individual(26.0 * mark.scale, 40.0 * mark.scale, 26.0 * mark.scale, 40.0 * mark.scale)
			if best > OVER_PX and not T.plant_active("--plant-top") and _game.build.gates.keep_clear_rects().any(func(sign_rect: Rect2): return sign_rect.grow(BY_NAME_PX).intersects(box)) \
					and absf(mark.lamp.x - cam.unproject_position(gate + Vector3.UP * 9.0).x) <= BY_NAME_MOST_PX:
				best = 0.0
			return {"by": "lamp", "gate": gate, "wrong": "" if best <= OVER_PX else "the lamp at %s hangs %.0f px from its arch at %s, names %s" % [mark.lamp, best, cam.unproject_position(gate + Vector3.UP * 9.0), _game.build.gates.keep_clear_rects()]}
	if mast.visible and mast.seen(cam, 1.0):
		var off := Vector2(mast.lamp_at().x - held.x, mast.lamp_at().z - held.z).length()
		return {"by": "mast", "gate": held, "wrong": "" if off <= OVER_M else "the mast's lamp hangs %.1f m beside the arch" % off}
	return {}


# An arrow points to where its gate would come into the picture, the shorter way round.
func _arrow_fault(cam: Camera3D, gate: Vector3, held: Vector3, dir: Vector2) -> String:
	if T.plant_active("--plant-turn"):
		dir = -dir
	if not gate.is_equal_approx(held):
		return "the arrow leads to %s, the mast stands on %s" % [gate, held]
	var seen := cam.global_transform.affine_inverse() * gate
	if cam.is_position_behind(gate):
		if dir.y < -0.05:
			return "the gate lies behind and the arrow points up"
	else:
		var off := rad_to_deg(absf(dir.angle_to(cam.unproject_position(gate) - root.get_visible_rect().size * 0.5)))
		if off > TURN_DEG:
			return "the arrow points %.0f deg past its gate" % off
	return "the gate lies on the other side" if absf(seen.x) > absf(seen.z) * 0.2 and dir.x * seen.x < 0.0 else ""


# A player who takes another gate than the marked one is not called away from it on the last metres.
func _past_the_marked(label: String, offers: Array, hz: int) -> void:
	var marked: Vector3 = _nearest(offers, _game.world.goal_mast.lamp_at())
	var called: Array[String] = []
	var rides := 0
	for offer in offers:
		if (offer.at as Vector3).is_equal_approx(marked) or _game.flow.state_name() != "gates":
			continue
		var facing: Vector3 = offer.facing
		var spot: Vector3 = offer.at - facing * RIDE_M
		spot.y = maxf(_game.ctx.terrain.height(spot.x, spot.z), offer.at.y) + 1.05
		for i in roundi(SETTLE_S * hz):
			_hold(spot, offer.at)
			await physics_frame
		_game.player.reset_to(spot, facing * RIDE_MPS)
		_game.player.body().global_position = spot
		rides += 1
		for i in 2 * hz:
			await physics_frame
			await process_frame
			var left: float = (offer.at - _game.player.shown_position()).dot(facing)
			if left <= 0.0 or _game.flow.state_name() != "gates":
				break
			if T.plant_active("--plant-call") or _marks().shown().any(func(mark): return mark.has("dir") and not mark.has("head")):
				called.append("%.0f m before the gate at %s" % [left, (offer.at as Vector3).round()])
	_t.check("%s: no arrow calls the ball away from the gate it takes" % label, rides > 0 and called.is_empty(),
		"%d rides, %d ticks: %s" % [rides, called.size(), called.slice(0, 3)])


func _nearest(offers: Array, to: Vector3) -> Vector3:
	var best := Vector3.INF
	for offer in offers:
		if Vector2(offer.at.x - to.x, offer.at.z - to.z).length() < Vector2(best.x - to.x, best.z - to.z).length():
			best = offer.at
	return best


# Nothing of the mast is drawn where a ball rolls: all of it is up on the arch.
func _foot(label: String, offers: Array) -> void:
	var mast = _game.world.goal_mast
	var low := INF
	for part: Node in mast.find_children("*", "MeshInstance3D", true, false):
		if part.is_visible_in_tree() and part.name != "Flare":
			low = minf(low, (part.global_transform * part.get_aabb()).position.y)
	if T.plant_active("--plant-low"):
		low -= CLEAR_M
	var gate := _nearest(offers, mast.lamp_at())
	_t.check("%s: the mast stands on the arch, above every rolling ball" % label, mast.visible and is_finite(low) and low - gate.y >= CLEAR_M,
		"its lowest part is %.1f m above the gate's floor" % (low - gate.y) if mast.visible else "no mast stands")
	_t.check("%s: the mast stands on the post, not beside it" % label, mast.visible and Vector2(mast.global_position.x - gate.x, mast.global_position.z - gate.z).length() <= HALF_ARCH + 0.6)


func _put(at: Vector3, look: Vector3) -> void:
	_hold(_game.ctx.terrain.drop_point(at.x, at.z, 1.05), look)


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
