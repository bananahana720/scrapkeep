# PLANT --plant-fickle -> [60 Hz: from 0 degrees the key changes its place once at most]: every frame is a new attack
# PLANT --plant-restless -> [in a crowd a hidden key costs at most every second frame]: every frame asks for another key
# PLANT --plant-over-spike -> [60 Hz, 0 other machines: the big key is off every red spike], [an ordinary key is off the red spike], [the hook's key is off the red spike]: the keys do not hear of the spikes
# PLANT --plant-unseen -> [(1280, 720) the escape key is off the machine]: the machines are in no group
extends SceneTree

const Glyphs := preload("res://src/ui/glyphs.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const FirstSteps := preload("res://src/ui/first_steps.gd")
const Bindings := preload("res://src/core/bindings.gd")
const StopRing := preload("res://src/ui/stop_ring.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const T := preload("res://tests/support/t.gd")

# A key beside the ball never lies across a machine: it goes to the free side, or is not there. The
# key against a closing hit is always there. A new move's key keeps its hours.


class Machine:
	extends Node3D
	var radius := 1.4
	var half_height := 1.6


class Controls:
	signal prompt_shown(verb: String)
	var cam: Camera3D
	var ball := Vector3.ZERO
	var used := {}
	# The keys ask once where the ball is each time they are laid out.
	var asked := 0
	var intent := {"move": Vector2.ZERO}
	var kit := {"hooked": false, "slamming": false}
	var warden = null

	func in_play() -> bool:
		return true

	func in_stage() -> bool:
		return true

	func engaged() -> bool:
		return false

	func uses(use: String) -> int:
		return used.get(use, 0)

	func add_use(use: String) -> int:
		used[use] = uses(use) + 1
		return used[use]

	func slam_key_busy() -> bool:
		return true

	func is_frozen() -> bool:
		return false

	func planar_velocity() -> Vector3:
		return Vector3.ZERO

	func waits(_what: String) -> bool:
		return false

	func showing() -> String:
		return ""

	func shown_position() -> Vector3:
		asked += 1
		return ball


class Warning:
	var urgent := ""


class Mark:
	var box := Rect2()

	func rect() -> Rect2:
		return box


# The red spikes round the ball, at these places. Deaf: the keys do not hear of them.
class Spikes:
	var boxes: Array[Rect2] = []
	var deaf := false

	func rooms() -> Array[Rect2]:
		return [] as Array[Rect2] if deaf else boxes


class Display:
	var stop_ring := Spikes.new()
	var stop_warning := Warning.new()
	var danger_mark := Mark.new()
	var hurt_mark := Mark.new()
	var first_steps
	var key_glyphs
	var prompt_rects := {}
	var gauges: Array[Rect2] = []

	func gauge_rects() -> Array[Rect2]:
		return gauges

	func boss_bar_up() -> bool:
		return false


class Crowd:
	var spatial_hash := self
	var count := 0

	func size() -> int:
		return count


# The words of the finds at the gates.
class Gates:
	var words: Array[Rect2] = []

	func keep_clear_rects() -> Array[Rect2]:
		return words


class Build:
	var gates := Gates.new()


class Play:
	var build := Build.new()
	var combat = null
	var camera := Controls.new()
	var hud := Display.new()
	var flow := camera
	var player := camera
	var events := camera
	var opening := camera
	var ctx := {"screen_busy": camera}


var _t := T.new("key_room_test")
var _game := Play.new()
var _view_port := SubViewport.new()
var _keys: KeyGlyphs
var _steps: FirstSteps
var _machines: Array[Machine] = []
var _blind := false
var _fickle := false
var _restless := false


func _initialize() -> void:
	_blind = "--plant-unseen" in OS.get_cmdline_user_args()
	_fickle = "--plant-fickle" in OS.get_cmdline_user_args()
	_restless = "--plant-restless" in OS.get_cmdline_user_args()
	_run.call_deferred()


func _run() -> void:
	Bindings.register_actions()
	# The player has moved the boost to another key: that one is shown.
	var own := InputEventKey.new()
	own.physical_keycode = KEY_G
	Bindings.apply_binding("cl_boost", [own])
	root.add_child(_view_port)
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_view_port.add_child(cam)
	_game.camera.cam = cam
	_keys = KeyGlyphs.new()
	_steps = FirstSteps.new()
	_game.hud.first_steps = _steps
	_game.hud.key_glyphs = _keys
	for piece in [_keys, _steps]:
		piece.game = _game
		piece.profile = _game.camera
		_view_port.add_child(piece)
		# After it is in the tree: entering it switches both on.
		piece.set_process(false)
		piece.set_physics_process(false)
	for size in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(2560, 1440)]:
		_view_port.size = size
		_game.player.ball = cam.project_position(Vector2(size) * Vector2(0.5, 0.58), 9.0)
		_escape(size)
		_new_move(size)
		_steer_keys(size)
		_hot_shell(size)
	_view_port.size = Vector2i(1600, 900)
	_game.hud.stop_ring.deaf = T.plant_active("--plant-over-spike")
	_finds()
	_gauges()
	_ordinary_and_spike()
	_no_other_place()
	for hz in [60, 90, 120]:
		_edge(hz)
		_spike_round(hz)
		for start in 4:
			_one_attack(hz, TAU * start / 4.0)
	_hours()
	await _crowd()
	_view_port.free()
	quit(_t.verdict())


# Machines at these places of the screen, given in ball widths from the ball.
func _place(spots: Array) -> void:
	for machine in _machines:
		machine.free()
	_machines.clear()
	var cam := _game.camera.cam
	var ball := cam.unproject_position(_game.player.ball)
	var wide := ball.distance_to(cam.unproject_position(_game.player.ball + Vector3.RIGHT)) * 2.0
	for spot: Vector2 in spots:
		var machine := Machine.new()
		_view_port.add_child(machine)
		machine.global_position = cam.project_position(ball + spot * wide, 12.0)
		if not _blind:
			machine.add_to_group("enemy")
		_machines.append(machine)


func _view(ready := {}) -> Dictionary:
	return {"ready": ready, "line": "", "charging": false, "mounted": false, "airborne": false, "winching": false,
		"points": {"boost": _game.player.ball, "interact": _game.player.ball}}


func _covers() -> Array[Rect2]:
	var cam := _game.camera.cam
	var out: Array[Rect2] = []
	for machine in _machines:
		var low := cam.unproject_position(machine.global_position + Vector3(-machine.radius, -machine.half_height, 0.0))
		var high := cam.unproject_position(machine.global_position + Vector3(machine.radius, machine.half_height, 0.0))
		out.append(Rect2(low, Vector2.ZERO).expand(high))
	return out


func _clear(rects: Array[Rect2]) -> bool:
	return not rects.is_empty() and not rects.any(func(rect: Rect2): return _covers().any(func(cover: Rect2): return rect.intersects(cover)))


func _escape(size: Vector2i) -> void:
	_game.hud.stop_warning.urgent = "boost"
	_keys.new_run()
	_place([])
	_keys.step(0.016, _view({"boost": true}))
	var usual := _keys.word_rects()
	var cam := _game.camera.cam
	var ball := cam.unproject_position(_game.player.ball)
	_t.check("%s the escape key stands beside the ball" % size, usual.size() == 1 and usual[0].position.x > ball.x and usual[0].size.y >= KeyGlyphs.KEY_H * KeyGlyphs.URGENT_SCALE, str(usual))
	_attack([Vector2(1.3, -0.2)])
	var moved := _keys.word_rects()
	_t.check("%s the escape key is off the machine" % size, _clear(moved) and moved[0].end.x < ball.x, "%s, machine %s" % [moved, _covers()])
	_attack([Vector2(1.3, -0.2), Vector2(-1.3, -0.2)])
	var under := _keys.word_rects()
	_t.check("%s with one on each side it stands under the ball" % size, _clear(under) and under[0].position.y > ball.y, "%s, machines %s" % [under, _covers()])
	_attack([Vector2(1.3, -0.2), Vector2(-1.3, -0.2), Vector2(0.0, 1.0), Vector2(0.0, 1.6)])
	_t.check("%s and with machines all round it is still there" % size, _keys.word_rects().size() == 1 and _keys.shown_glyphs().size() == 1)
	# Whichever of them is about to strike, and with the red mark in the way.
	var around := cam.unproject_position(_game.player.ball + Vector3.RIGHT).distance_to(ball)
	var hull := Rect2(ball, Vector2.ZERO).grow(around)
	for i in _machines.size():
		LandingBook.claim(_machines[i], 0.5)
		for mark in [Rect2(), Rect2(ball + Vector2(-60.0, around + 4.0), Vector2(120.0, 40.0))]:
			_game.hud.danger_mark.box = mark
			var key := _keys.word_rects()
			_t.check("%s it is off striker %d, the ball and the red mark %s" % [size, i, mark.has_area()], key.size() == 1 and not key[0].intersects(_covers()[i]) and not key[0].intersects(hull)
				and not key[0].intersects(mark) and _view_port.get_visible_rect().encloses(key[0]), "%s, striker %s, mark %s" % [key, _covers()[i], mark])
		LandingBook.cancel(_machines[i])
	_game.hud.danger_mark.box = Rect2()
	_game.hud.stop_warning.urgent = ""


# A new blow, with machines at these places as it begins.
func _attack(spots: Array) -> void:
	_keys.new_run()
	_place(spots)
	_keys.step(0.016, _view({"boost": true}))


func _side() -> String:
	var ball := _game.camera.cam.unproject_position(_game.player.ball)
	var key := _keys.word_rects()[0]
	return "right" if key.position.x > ball.x else ("left" if key.end.x < ball.x else "under")


# One machine walks all round the ball while its blow comes, others stand about: the key changes its
# place once at most, and is off the machine all the way.
func _one_attack(hz: int, start: float) -> void:
	_game.hud.stop_warning.urgent = "boost"
	_attack([Vector2.from_angle(start) * 1.5, Vector2(-3.4, -0.6)])
	LandingBook.claim(_machines[0], 3.0)
	var cam := _game.camera.cam
	var ball := cam.unproject_position(_game.player.ball)
	var wide := ball.distance_to(cam.unproject_position(_game.player.ball + Vector3.RIGHT)) * 2.0
	var changes := 0
	var over := 0
	var was := _side()
	for i in hz * 2:
		_machines[0].global_position = cam.project_position(ball + Vector2.from_angle(start + TAU * i / (hz * 2.0)) * Vector2(1.5, 1.0) * wide, 12.0)
		if _fickle:
			_game.hud.stop_warning.urgent = ""
			_keys.step(1.0, _view())
			_game.hud.stop_warning.urgent = "boost"
		_keys.step(1.0 / hz, _view({"boost": true}))
		changes += int(_side() != was)
		was = _side()
		over += int(_keys.word_rects()[0].intersects(_covers()[0]))
	LandingBook.cancel(_machines[0])
	_t.check("%d Hz: from %d degrees the key changes its place once at most" % [hz, roundi(rad_to_deg(start))], changes <= 1, "%d times" % changes)
	_t.eq("%d Hz: from %d degrees it is off the striker all the way" % [hz, roundi(rad_to_deg(start))], over, 0)
	_game.hud.stop_warning.urgent = ""


# A machine the player has not seen goes all round the ball while others strike: its spike is never under the big key, and the
# key does not flicker. Trembling at the edge of the key's place the spike sends it away once.
func _spike_round(hz: int) -> void:
	_game.hud.stop_warning.urgent = "boost"
	var ring := _game.hud.stop_ring
	var ball := _game.camera.cam.unproject_position(_game.player.ball)
	var screen := _view_port.get_visible_rect()
	var plate := (KeyGlyphs.PLATE_PAD + KeyGlyphs.InstrumentKit.TAG_ROOM) * KeyGlyphs.URGENT_SCALE
	for others: Array in [[], [Vector2(1.3, -0.2)], [Vector2(1.3, -0.2), Vector2(-1.3, -0.2)]]:
		ring.boxes.clear()
		_attack(others)
		if not others.is_empty():
			LandingBook.claim(_machines[0], 3.0)
		var over := 0
		var out := 0
		var jumps := 0
		var before := _keys.word_rects()[0].position
		for i in hz * 2:
			var way := Vector2.from_angle(TAU * i / (hz * 2.0)) * Vector2(1.0, StopRing.SQUASH)
			ring.boxes = _spike(ball, way.normalized())
			_keys.step(1.0 / hz, _view({"boost": true}))
			var key := _keys.word_rects()[0]
			over += int(ring.boxes.any(func(box: Rect2) -> bool: return box.grow(plate - 0.5).intersects(key)))
			out += int(not screen.encloses(key))
			jumps += int(before.distance_to(key.position) > 60.0)
			before = key.position
		@warning_ignore("return_value_discarded")
		_t.eq("%d Hz, %d other machines: the big key is off every red spike" % [hz, others.size()], over, 0)
		@warning_ignore("return_value_discarded")
		_t.eq("%d Hz, %d other machines: and on the screen" % [hz, others.size()], out, 0)
		@warning_ignore("return_value_discarded")
		_t.check("%d Hz, %d other machines: it jumps at most six times in a whole round" % [hz, others.size()], jumps <= 6, "%d times" % jumps)
		var at := _keys.word_rects()[0]
		jumps = 0
		before = at.position
		for i in hz:
			ring.boxes = [Rect2(at.position + Vector2(at.size.x * 0.5, -plate - 40.0 + 3.0 * (i % 2) - 1.5), Vector2(20.0, 40.0))]
			_keys.step(1.0 / hz, _view({"boost": true}))
			jumps += int(before.distance_to(_keys.word_rects()[0].position) > 1.0)
			before = _keys.word_rects()[0].position
		@warning_ignore("return_value_discarded")
		_t.check("%d Hz, %d other machines: a spike that trembles at its edge sends it away once" % [hz, others.size()], jumps <= 1, "%d times" % jumps)
		for machine in _machines:
			LandingBook.cancel(machine)
	ring.boxes.clear()
	_game.hud.stop_warning.urgent = ""


# What a spike this way covers, as large as on this screen, blade and badge.
func _spike(ball: Vector2, way: Vector2) -> Array[Rect2]:
	var scaled := _view_port.size.y / 1080.0
	var foot := ball + way * (_ball_px() + StopRing.RING_PAD * scaled + StopRing.SPIKE_GAP * scaled)
	var badge := foot + way * StopRing.badge_ahead() * scaled
	return [Rect2(foot, Vector2.ZERO).expand(foot + way * StopRing.SPIKE_LENGTH * scaled).grow(StopRing.SPIKE_HALF * scaled), Rect2(badge, Vector2.ZERO).grow(StopRing.BADGE * 0.6 * scaled)]


func _ball_px() -> float:
	var cam := _game.camera.cam
	return cam.unproject_position(_game.player.ball).distance_to(cam.unproject_position(_game.player.ball + Vector3.RIGHT))


func _ordinary_and_spike() -> void:
	_keys.new_run()
	_game.camera.used.clear()
	_place([])
	_keys.teach("new_move", "cl_boost", "cat_mobility")
	_keys.step(0.016, _view())
	var usual := _keys.word_rects()
	var ring := _game.hud.stop_ring
	ring.boxes = [usual[0]]
	var moved := _keys.word_rects()
	@warning_ignore("return_value_discarded")
	_t.check("an ordinary key is off the red spike", moved.size() == 1 and not moved[0].intersects(usual[0]), "%s, spike %s" % [moved, usual])
	ring.boxes.clear()


# Red over every place the big key has: it goes past the red on the shorter side, or on the other
# one where the screen ends there.
func _no_other_place() -> void:
	_game.hud.stop_warning.urgent = "boost"
	var ring := _game.hud.stop_ring
	var screen := _view_port.get_visible_rect()
	for shift: float in [-60.0, 260.0]:
		ring.boxes.clear()
		_keys.new_run()
		_attack([])
		_keys.step(0.016, _view({"boost": true}))
		ring.boxes = [Rect2(screen.size.x * 0.5 - 450.0 + shift, 0.0, 900.0, screen.size.y)]
		_keys.step(0.016, _view({"boost": true}))
		var key := _keys.word_rects()[0]
		@warning_ignore("return_value_discarded")
		_t.check("with red over all its places the big key goes past it, to the %s" % ("right" if shift < 0.0 else "left"),
			key.has_area() and screen.encloses(key) and not key.intersects(ring.boxes[0]) and signf(key.position.x - ring.boxes[0].position.x) == -signf(shift), "%s, red %s" % [key, ring.boxes])
	ring.boxes.clear()
	_game.hud.stop_warning.urgent = ""
	_keys.new_run()


func _new_move(size: Vector2i) -> void:
	_keys.new_run()
	_game.camera.used.clear()
	_place([])
	_keys.teach("new_move", "cl_boost", "cat_mobility")
	_keys.step(0.016, _view())
	_t.check("%s a new move's key stands beside the ball, the player's own" % size, _keys.word_rects().size() == 1 and "G" in _keys.drawn_words(), "%s %s" % [_keys.shown_glyphs(), _keys.drawn_words()])
	_place([Vector2(1.3, -0.2)])
	_t.check("%s and off the machine" % size, _clear(_keys.word_rects()), "%s, machine %s" % [_keys.word_rects(), _covers()])
	_place([Vector2(1.3, -0.2), Vector2(-1.3, -0.2), Vector2(0.0, 1.0), Vector2(0.0, 1.6)])
	_t.check("%s with machines all round it is not there" % size, _keys.word_rects().is_empty() and _keys.shown_glyphs().is_empty() and _keys.drawn_words().is_empty())
	_place([])
	_t.check("%s and comes back when they are gone" % size, _keys.word_rects().size() == 1 and _keys.shown_glyphs().size() == 1)


# The shell is about to go off: its key is there in a crowd too, off the ball, the red mark and the striker, and does not jump about.
func _hot_shell(size: Vector2i) -> void:
	_keys.new_run()
	_place([])
	var hot := _view()
	hot["too_hot"] = true
	_keys.step(0.016, hot)
	var cam := _game.camera.cam
	var ball := cam.unproject_position(_game.player.ball)
	var hull := Rect2(ball, Vector2.ZERO).grow(cam.unproject_position(_game.player.ball + Vector3.RIGHT).distance_to(ball))
	@warning_ignore("return_value_discarded")
	_t.check("%s the hot shell's key stands beside the ball" % size, KeyGlyphs.VENT_WORD in _keys.drawn_words() and _keys.word_rects().size() == 1, str(_keys.drawn_words()))
	var stood := _keys.word_rects()
	_place([Vector2(1.3, -0.2)])
	@warning_ignore("return_value_discarded")
	_t.eq("%s a machine that comes to it does not move it" % size, _keys.word_rects(), stood)
	_keys.step(0.016, _view())
	_keys.step(0.016, hot)
	@warning_ignore("return_value_discarded")
	_t.check("%s with the machine there from the start it takes the free side" % size, _clear(_keys.word_rects()), "%s, machine %s" % [_keys.word_rects(), _covers()])
	_place([Vector2(1.3, -0.2), Vector2(-1.3, -0.2), Vector2(0.0, 1.0), Vector2(0.0, 1.6)])
	var among := _keys.word_rects()
	@warning_ignore("return_value_discarded")
	_t.check("%s with machines all round it is still there, off the ball" % size, among.size() == 1 and not among[0].intersects(hull)
		and _view_port.get_visible_rect().encloses(among[0]), "%s, machines %s" % [among, _covers()])
	for i in 2:
		LandingBook.claim(_machines[i], 0.5)
		var key := _keys.word_rects()
		@warning_ignore("return_value_discarded")
		_t.check("%s and off striker %d" % [size, i], key.size() == 1 and not key[0].intersects(_covers()[i]), "%s, striker %s" % [key, _covers()[i]])
		LandingBook.cancel(_machines[i])
	# A striker so far off that it is too small to count as a machine, right behind the first place.
	_place([Vector2.ZERO])
	_machines[0].global_position = cam.project_position(stood[0].get_center(), 200.0)
	_keys.step(0.016, _view())
	_keys.step(0.016, hot)
	LandingBook.claim(_machines[0], 0.5)
	var past := _keys.word_rects()
	@warning_ignore("return_value_discarded")
	_t.check("%s a far striker behind its place sends it to another one, not away" % size, past.size() == 1 and not past[0].intersects(_covers()[0]), "%s, striker %s" % [past, _covers()])
	LandingBook.cancel(_machines[0])
	_place([Vector2(1.3, -0.2), Vector2(-1.3, -0.2), Vector2(0.0, 1.0), Vector2(0.0, 1.6)])
	var changes := 0
	var was := _side()
	var wide := hull.size.x
	var ticks := 2 * Engine.physics_ticks_per_second
	for i in ticks:
		for j in _machines.size():
			_machines[j].global_position = cam.project_position(ball + Vector2.from_angle(TAU * (float(i) / ticks + j / 4.0)) * Vector2(1.5, 1.0) * wide, 12.0)
		_keys.step(2.0 / ticks, hot)
		changes += int(_side() != was)
		was = _side()
	@warning_ignore("return_value_discarded")
	_t.check("%s with four machines circling for two seconds it never changes its place" % size, changes == 0, "%d times" % changes)
	_game.build.gates.words.append(Rect2(Vector2.ZERO, size))
	@warning_ignore("return_value_discarded")
	_t.eq("%s it never lies on a find's words" % size, _keys.word_rects().size(), 0)
	_game.build.gates.words.clear()
	_place([])


func _steer_keys(size: Vector2i) -> void:
	_keys.new_run()
	_place([])
	_game.camera.used.clear()
	_steps.new_run()
	# The driving keys come to a ball that has lain still for a while.
	_steps.step(FirstSteps.DRIVE_WAIT)
	_steps.step(0.016)
	var ball := _game.camera.cam.unproject_position(_game.player.ball)
	var usual := _steps.word_rects()
	_t.check("%s the steering keys stand left of the ball" % size, usual.size() == 1 and usual[0].end.x < ball.x, "%s %s" % [usual, _steps.shown_ids()])
	_place([Vector2(-1.3, 0.0)])
	var moved := _steps.word_rects()
	_t.check("%s and right of it with a machine there" % size, _clear(moved) and moved[0].position.x > ball.x, "%s, machine %s" % [moved, _covers()])
	_steps.shown.clear()


# The gauges in their corner: a key beside the ball and the driving lesson go to its other side, one on a thing goes up.
func _gauges() -> void:
	var gauges := _game.hud.gauges
	_keys.new_run()
	_game.camera.used.clear()
	_place([])
	_keys.teach("new_move", "cl_boost", "cat_mobility")
	_keys.step(0.016, _view())
	var ball := _game.camera.cam.unproject_position(_game.player.ball)
	gauges.append(_keys.word_rects()[0])
	var moved := _keys.word_rects()
	_t.check("a gauge on the right of the ball: the key stands on the left", moved.size() == 1 and moved[0].end.x < ball.x, "%s, gauge %s" % [moved, gauges])
	gauges.clear()
	_keys.new_run()
	var aimed := _view({"harpoon": true})
	aimed.points["harpoon"] = _game.player.ball
	_keys.step(0.016, aimed)
	var hook := _keys.word_rects()[0]
	gauges.append(hook.grow(6.0))
	var up := _keys.word_rects()
	_t.check("a gauge where the hook's key stands: it stands on top of it", up.size() == 1 and is_equal_approx(up[0].end.y, gauges[0].position.y) and is_equal_approx(up[0].position.x, hook.position.x),
		"%s, gauge %s" % [up, gauges])
	gauges.clear()
	_keys.new_run()
	_steps.new_run()
	# The driving keys come to a ball that has lain still for a while.
	_steps.step(FirstSteps.DRIVE_WAIT)
	_steps.step(0.016)
	gauges.append(_steps.word_rects()[0])
	var steer := _steps.word_rects()
	_t.check("a gauge where the steering keys stand: they go to the other side", steer.size() == 1 and steer[0].position.x > ball.x, "%s, gauge %s" % [steer, gauges])
	gauges.clear()
	_steps.shown.clear()


# The player chooses by a find's own words: a key goes to the ball's other side, or waits until they are
# gone. The key against a closing hit is there all the same.
func _finds() -> void:
	var words := _game.build.gates.words
	_keys.new_run()
	_game.camera.used.clear()
	_place([])
	_keys.teach("new_move", "cl_boost", "cat_mobility")
	_keys.step(0.016, _view())
	var ball := _game.camera.cam.unproject_position(_game.player.ball)
	var usual := _keys.word_rects()[0]
	words.append(usual.grow(6.0))
	var moved := _keys.word_rects()
	_t.check("a find's words on the right of the ball: the key stands on the left", moved.size() == 1 and moved[0].end.x < ball.x, "%s, words %s" % [moved, words])
	words.append(Rect2(0.0, 0.0, 1600.0, 900.0))
	_t.eq("words on every side: the key waits", _keys.word_rects().size(), 0)
	words.clear()
	_t.check("and is back when they are gone", _keys.word_rects().size() == 1 and _keys.word_rects()[0].position.x > ball.x)
	# These have one place only: on the thing, or in the middle.
	_keys.new_run()
	var aimed := _view({"harpoon": true})
	aimed.points["harpoon"] = _game.player.ball
	_keys.step(0.016, aimed)
	var hook := _keys.word_rects()
	_t.eq("the hook's key stands on what it is aimed at", hook.size(), 1)
	words.append(hook[0])
	var beside := _keys.word_rects()
	_t.check("with a find's words there it stands just below them", beside.size() == 1 and beside[0].position.y >= words[0].end.y
			and is_equal_approx(beside[0].position.x, hook[0].position.x) and beside[0].position.y - hook[0].position.y <= KeyGlyphs.LINE_REACH, "%s, words %s" % [beside, words])
	words[0] = Rect2(hook[0].end + Vector2(4.0, 0.0), hook[0].size)
	_t.check("it does not go back while they are close by", _keys.word_rects().size() == 1 and _keys.word_rects()[0].position.y > hook[0].position.y, str(_keys.word_rects()))
	words.clear()
	_t.eq("and does once they are gone", _keys.word_rects(), hook)
	words.append(Rect2(0.0, 0.0, 1600.0, 900.0))
	_t.eq("with words on every side the hook's key stays where it is", _keys.word_rects(), hook)
	words.clear()
	# Danger goes first: the key is past the spike, or not there.
	var spikes := _game.hud.stop_ring.boxes
	spikes.append(Rect2(hook[0].position + Vector2(-60.0, 4.0), Vector2(160.0, 20.0)))
	var past := _keys.word_rects()
	@warning_ignore("return_value_discarded")
	_t.check("the hook's key is off the red spike", past.size() == 1 and not past[0].intersects(spikes[0]), "%s, spike %s" % [past, spikes])
	spikes[0] = Rect2(0.0, 0.0, hook[0].get_center().x, 900.0)
	@warning_ignore("return_value_discarded")
	_t.eq("a spike all round leaves the hook without a key", _keys.word_rects().size(), 0)
	var comes := 0
	for i in 60:
		spikes[0].size.x = hook[0].position.x + (3.0 if i % 2 == 0 else -3.0)
		comes += _keys.word_rects().size()
	@warning_ignore("return_value_discarded")
	_t.eq("and it does not flicker while the spike trembles at its edge", comes, 0)
	spikes.clear()
	@warning_ignore("return_value_discarded")
	_t.eq("it is back in its place once the spike is gone", _keys.word_rects(), hook)
	# The key that says shoot waits for the words.
	_keys.new_run()
	var shot := _view()
	shot["prey"] = _game.player.ball
	_keys.step(0.016, shot)
	var shoot := _keys.word_rects()
	_t.eq("the key to shoot stands on what it is aimed at", shoot.size(), 1)
	words.append(shoot[0] if shoot.size() == 1 else Rect2())
	_t.eq("with a find's words there it waits", _keys.word_rects().size(), 0)
	words[0] = Rect2(words[0].end + Vector2(4.0, 0.0), words[0].size)
	_t.eq("it does not come back while they are close by", _keys.word_rects().size(), 0)
	words.clear()
	_t.eq("and does once they are gone, too", _keys.word_rects().size(), 1)
	words.append(Rect2(0.0, 0.0, 1600.0, 900.0))
	_game.hud.stop_warning.urgent = "boost"
	_keys.new_run()
	_keys.step(0.016, _view({"boost": true}))
	_t.eq("the key against a closing hit never waits for them", _keys.word_rects().size(), 1)
	_game.hud.stop_warning.urgent = ""
	words.clear()


# A machine that trembles at the edge of a key's place moves it once, not every time.
func _edge(hz: int) -> void:
	_keys.new_run()
	_game.camera.used.clear()
	_place([])
	_keys.teach("new_move", "cl_boost", "cat_mobility")
	_keys.step(1.0 / hz, _view())
	var ball := _game.camera.cam.unproject_position(_game.player.ball)
	var key := _keys.word_rects()[0]
	_place([Vector2(4.0, -0.2)])
	var machine := _machines[0]
	var cam := _game.camera.cam
	var wide := cam.unproject_position(machine.global_position + Vector3.RIGHT * machine.radius).x - cam.unproject_position(machine.global_position).x
	var turns := 0
	var was := false
	for i in hz * 4:
		var shake := 9.0 * sin(TAU * 3.0 * i / hz)
		machine.global_position = cam.project_position(Vector2(key.end.x + wide * 1.2 + shake, key.get_center().y), 12.0)
		var left := _keys.word_rects()[0].end.x < ball.x
		turns += int(left != was)
		was = left
	_t.check("%d Hz: a machine trembling at its edge moves the key once" % hz, turns == 1, "%d times" % turns)
	_place([])
	_t.check("%d Hz: and it goes back when the machine is gone" % hz, _keys.word_rects()[0].position.x > ball.x)


func _stands(seconds: float, view: Dictionary) -> float:
	var stood := 0.0
	var tick := 1.0 / Engine.physics_ticks_per_second
	for i in roundi(seconds / tick):
		_keys.step(tick, view)
		stood += tick * float(not _keys.word_rects().is_empty())
	return stood


# With more than 24 machines about, the keys are laid out every second frame at most, a hidden key's as well.
func _crowd() -> void:
	var round := [Vector2(1.3, -0.2), Vector2(-1.3, -0.2), Vector2(0.0, 1.0), Vector2(0.0, 1.6)]
	for row: Array in [["a key in sight", [], 60, 31], ["a hidden key", round, 60, 31], ["both, with few machines,", [], 20, 60]]:
		_keys.new_run()
		_game.camera.used.clear()
		_place(row[1])
		_keys.teach("new_move", "cl_boost", "cat_mobility")
		_keys.step(0.016, _view())
		_game.combat = Crowd.new()
		_game.combat.count = row[2]
		_game.camera.asked = 0
		for i in 60:
			await physics_frame
			if _restless:
				_keys.shown = [{"verb": "interact" if i % 2 == 0 else "boost", "state": "", "word": ""}]
			_keys.notification(Node.NOTIFICATION_PROCESS)
			_keys.word_rects()
		_game.combat = null
		var asked: int = _game.camera.asked
		_t.check("in a crowd %s costs at most every second frame" % row[0] if row[2] > 24 else "%s follow every frame" % row[0],
			asked <= row[3] and asked >= 20 if row[2] > 24 else asked == row[3], "%d layouts in 60 frames" % asked)


func _hours() -> void:
	_keys.new_run()
	_game.camera.used.clear()
	_place([])
	_keys.teach("new_move", "cl_boost", "cat_mobility")
	var hushed := _view()
	hushed["hushed"] = true
	_t.eq("behind a boss's bar, a card or a voice line it waits", _stands(2.0, hushed), 0.0)
	_t.near("then it stands six seconds", _stands(20.0, _view()), KeyGlyphs.LESSON_SHOWN, 0.05)
	_t.near("and again after a rest", _stands(20.0, _view()), KeyGlyphs.LESSON_SHOWN, 0.05)
	_stands(KeyGlyphs.LESSON_REST, _view())
	_keys.record_use("new_move")
	_t.eq("done once, it is gone", _stands(40.0, _view()), 0.0)
	_keys.teach("new_move", "cl_boost", "cat_mobility")
	_t.eq("and asking again does not bring it back", _stands(10.0, _view()), 0.0)
	# A line to a thing is pulled in for as long as the key is held.
	_keys.new_run()
	_game.camera.used.clear()
	var line := _view({"winch": true})
	line.merge({"line": "body", "points": {"winch": _game.player.ball, "boost": _game.player.ball}}, true)
	_keys.step(0.016, line)
	var tapped := _keys.word_rects()[0]
	line.line = "world"
	_keys.step(0.016, line)
	var holding := _keys.word_rects()[0]
	_t.check("a key that has to be held has a track under it, one to tap has none", holding.size.y > tapped.size.y + KeyGlyphs.TRACK_H, "%s, %s" % [holding, tapped])
	var tap := line.duplicate()
	tap.winching = true
	for i in 3:
		_keys.step(0.1, tap)
		_keys.step(0.1, line)
	_t.eq("three taps have not learned to hold it", _game.camera.uses("winch"), 0)
	for i in 8:
		_keys.step(0.1, tap)
	_t.eq("one long pull counts once", _game.camera.uses("winch"), 1)
	_keys.new_run()
	_keys.teach("other", "cl_boost", "cat_mobility")
	_t.check("any other key goes first", _keys.shown_prompts().is_empty())
	_keys.step(0.016, _view({"interact": true}))
	_t.eq("a key the ball needs now goes before it", _keys.shown_prompts(), ["interact"])
