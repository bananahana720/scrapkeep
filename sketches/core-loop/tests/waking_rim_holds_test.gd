extends SceneTree

# smoke: timeout=300s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-upright-rim -> [no ball leaves the hall over the rim]

# No ball leaves the hall over the rim of the Waking. It is rolled out on the highest floor at 15, 25 and 40 m/s,
# straight and slanting, at three clock rates. Here nobody is at the controls. In waking_rim_kick_test the pilot
# jumps at the rim and kicks off it, and in waking_rim_boost_test they boost in the air over it.
# Evidence limit: it says nothing about a player who steers or is struck out there.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Waking := preload("res://src/boss/waking.gd")
const Augments := preload("res://src/movement/augments.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const SPEEDS := [15.0, 25.0, 40.0]
# How far the way slants from straight out.
const SLANTS := [0.0, 35.0, 65.0]
const SIDES := 2
const SECONDS := 4.0

var t := T.new(get_script().resource_path.get_file().get_basename())
var game
var boss
var ball
var source := Intent.Scripted.new()
var kicks := 0
var boosts := 0
var landed := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	ball = game.player
	ball.source = source
	if _act() == "kick":
		# The strongest kick there is: Sable with Octave Kick.
		ball.tree.picks.append("s_octave_kick")
		ball.tree.restore_turns([])
		ball.kit.set_on(Augments.VAULT, true)
		game.events.vault_kicked.connect(func(_at: Vector3, _speed: float):
			kicks += 1)
	if T.plant_active("--plant-upright-rim"):
		_upright_rim()
	_prepare()
	var left := 0
	for hz: int in [90, 60, 120]:
		Engine.physics_ticks_per_second = hz
		for speed: float in SPEEDS:
			var gone := PackedStringArray()
			var highest := 0.0
			var acts := kicks + boosts
			for slant: float in SLANTS:
				var out := 0
				for side in SIDES:
					var top := await _roll(TAU * (side + 0.3) / SIDES, slant, speed)
					out += int(top == INF)
					highest = maxf(highest, top if top != INF else 0.0)
				gone.append("%d at %d deg" % [out, slant])
				left += out
			print("rim holds [%s] %3d Hz %2d m/s: of %d each gone %s, highest ball that stayed %.1f m, %d kicks or boosts" % [_act(), hz, speed,
				SIDES, ", ".join(gone), highest, kicks + boosts - acts])
		for hard: Vector2 in _hard():
			for side in SIDES:
				left += int(await _roll(TAU * (side + 0.3) / SIDES, hard.y, hard.x) == INF)
	Engine.physics_ticks_per_second = 90
	if _act() != "roll":
		t.check("the pilot did it out there", kicks + boosts > 40, "%d times" % (kicks + boosts))
	if _act() != "roll":
		print("rim holds [%s]: landed %s" % [_act(), landed])
		t.check("a ball that comes back lands on the floor or in the rim", landed.get("elsewhere", 0) == 0, str(landed))
	t.check("no ball leaves the hall over the rim", left == 0, "%d left" % left)
	game.free()
	quit(t.verdict())


func _act() -> String:
	return "roll"


# With the plant only the shape of the rim has to hold: what leads a ball back past the lip is off, and hid the upright rim.
func _prepare() -> void:
	if T.plant_active("--plant-upright-rim"):
		boss.rim.above = INF


# More rolls at each clock rate, as (speed, slant).
func _hard() -> Array[Vector2]:
	return []


# How high above the deck the ball came, INF when it left the hall.
func _roll(angle: float, slant: float, speed: float) -> float:
	var out := Vector3(sin(angle), 0.0, cos(angle))
	var way := out.rotated(Vector3.UP, deg_to_rad(slant))
	var deck: float = boss.floors.floor_height(boss.phase)
	game.run.max_hp = 100000.0
	game.run.hp = 100000.0
	boss.floors.next_attack = boss.floors.age + 1000.0
	boss.floors.age = minf(boss.floors.age, 1.0)
	ball.kit.vault_faces.clear()
	ball.kit.vault_aim = {}
	ball.state.boost_cooldown = 0.0
	ball.state.jump_buffer = 0.0
	ball.reset_to(boss.arena_center() + Vector3.UP * (deck + 1.02) + out * 22.0, way * speed)
	game.ctx.camera.snap(way)
	var top := 0.0
	var went := false
	var jumped := false
	var did := false
	var is_down := false
	for i in ceili(SECONDS * Engine.physics_ticks_per_second):
		source.press = {}
		var flat: Vector3 = (ball.shown_position() - boss.arena_center()) * Vector3(1, 0, 1)
		var up: float = ball.shown_position().y - boss.arena_center().y - deck
		if _act() != "roll" and not did:
			if not jumped and flat.length() > 28.0:
				source.press = {"jump_pressed": true}
				jumped = true
			elif _act() == "kick" and jumped and not ball.state.grounded and not ball.kit.vault_aim.is_empty():
				ball.state.air_actions = 0
				source.press = {"jump_pressed": true}
				did = true
			elif _act() == "boost" and jumped and flat.length() > 32.0 and not ball.state.grounded:
				source.press = {"boost_pressed": true}
				did = true
				boosts += 1
		await physics_frame
		top = maxf(top, up)
		var now := flat_of(ball.shown_position())
		if did and not is_down:
			if ball.state.grounded:
				is_down = true
				var place := "rim" if now > Waking.BANK_IN else "floor" if ball.shown_position().y - boss.arena_center().y - deck < 1.6 else "elsewhere"
				landed[place] = landed.get(place, 0) + 1
		if flat.length() > Waking.PAD_RADIUS + 1.0 or up < -2.0:
			var v: Vector3 = ball.state.velocity
			print("gone [%s] %d Hz %d m/s %d deg: %.1f m out, %.1f m up, %.1f m/s flat, %.1f m/s up, after %.2f s" % [_act(),
				Engine.physics_ticks_per_second, speed, slant, flat.length(), up, Vector2(v.x, v.z).length(), v.y, i / float(Engine.physics_ticks_per_second)])
			return INF
		went = went or flat.length() > Waking.BANK_IN + 0.5
		if went and flat.length() < 24.0 and up < 1.5 and ball.state.grounded:
			break
	return top


func flat_of(at: Vector3) -> float:
	return ((at - boss.arena_center()) * Vector3(1, 0, 1)).length()


# The rim as it was before it bent over: a quarter pipe with two upright courses on it.
func _upright_rim() -> void:
	var top := Waking.PAD_THICK * 0.5
	var cut := PackedVector2Array()
	for j in 9:
		var a := PI * 0.5 * j / 8.0
		cut.append(Vector2(30.0 + 6.0 * sin(a), top + 6.0 * (1.0 - cos(a))))
	cut.append(Vector2(36.0, top + 6.8))
	cut.append(Vector2(35.9, top + 7.6))
	boss.floor_bodies()[boss.phase].get_node("RimBank").shape.set_faces(Waking.bank_faces(cut))
