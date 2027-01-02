extends "res://tests/throw_finds_test.gd"
# smoke: solo fixed-fps=60 timeout=180s
# slow: every throw flies out and back for real, as a machine and as a wreck
# guards: src/combat/machine_throw.gd _turns_back _half_way coming _bring_back _arrives _returns_of _caught _lost _ride _flies_on
# guards: src/presentation/throw_mark.gd _shows_place

# Tarn throws a rammed machine as Sable does, but on the beat it flies back after its first hit, or when it has run out.
# A ring on the ground shows where it comes down. Who is there has it again for the next throw, who is not has lost it,
# and after three returns it is worn out. On its way back it hits nobody, and the ball keeps its speed.
# PLANT --plant-no-fetch -> [on the beat it flies back after its hit]: every pilot throws as Sable does
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const ClassDef := preload("res://src/core/class_def.gd")
const ThrowMark := preload("res://src/presentation/throw_mark.gd")
const TARN := "tarn"
const OFF := BEAT_S * 0.5
const STANDS_M := 8.0
# The ball is put this far before the place when the machine is about to arrive: just near enough, or just too far off.
const NEAR := 3.0
const FAR := 5.5
const PUT_S := 0.05
# Or it is there before the machine: it rolls on past the place and the machine runs into it, or it stands there.
const PAST := -2.0
const ON_IT := 0.0
const WAITS_S := 0.3
const RETURNS := 3
# A throw that hits nothing turns back after 1.1 s. One that has not by then never will.
const NOT_S := 1.4

var _mark: MeshInstance3D
var _kind := "chaser"


func _suite() -> String:
	return "tarn_throw_test"


func _all() -> void:
	var def: Resource = ClassDef.by_id(TARN)
	_t.check("Tarn's row says fetches", def.throws == "fetches", def.throws)
	_game.run.class_def = def
	_game.player.fit_class(def)
	_game.player.tree.reset(TARN)
	_listen()
	# The tools torn off the last wrecks would strike those that stand there as well.
	TornTools.on = false
	_mark = ThrowMark.new()
	_game.ctx.root.add_child(_mark)
	_mark.setup(_game.combat.machine_throw, 0)
	# It is asked by hand, right when it matters.
	_mark.set_process(false)
	Engine.physics_ticks_per_second = 60
	for weak: bool in [true, false]:
		await _plays(60, weak, "a wreck: " if weak else "a machine: ")
	if not T.plant_active("--plant-no-fetch"):
		Engine.physics_ticks_per_second = 120
		for weak: bool in [true, false]:
			var past := await _fetch(120, weak, "fetches", 0.0, true, PAST)
			_t.check("120 Hz, %s: a ball that rolls on past the place has it once and throws it once" % ("a wreck" if weak else "a machine"),
				past.came and past.rings and past.twice == 0 and past.threw == [true, true], str(past))
		Engine.physics_ticks_per_second = 60
		await _lies_down(60)
	Engine.physics_ticks_per_second = 60
	_mark.free()
	MusicBeat.heard = Callable()


func _plays(hz: int, weak: bool, label: String) -> void:
	var near := await _fetch(hz, weak, "fetches", 0.0, true, NEAR)
	_t.check(label + "on the beat it flies back after its hit", near.hit and near.came, str(near))
	if T.plant_active("--plant-no-fetch"):
		return
	_t.check(label + "the ball at the place has it again", near.rings, str(near))
	_t.check(label + "and the next press throws it again", near.threw == [true, true], str(near))
	_t.check(label + "the place lies between the ball's way and the throw", near.turned > 5.0 and near.turned < 36.0, "%.1f degrees" % near.turned)
	_t.check(label + "the mark lies on the ground at the place while it comes", near.mark_off < 0.3, "%.2f m off" % near.mark_off)
	_t.check(label + "the ball keeps its speed as it takes it", near.mps > BANK_MPS - 1.0, "%.2f m/s" % near.mps)
	var far := await _fetch(hz, weak, "fetches", 0.0, true, FAR)
	_t.check(label + "a ball too far off has lost it", far.came and not far.rings and far.threw == [true], str(far))
	_t.check(label + "and it does not hang in the air", far.down, str(far))
	_t.check(label + "nor does its mark stay", not far.marked, str(far))
	var empty := await _fetch(hz, weak, "fetches", 0.0, false, ON_IT)
	_t.check(label + "it flies back too when it hit nothing", empty.came and not empty.hit and empty.rings, str(empty))
	_t.check(label + "a ball that stands at the place has it once and throws it once", empty.twice == 0 and empty.threw == [true, true], str(empty))
	_t.check(label + "it hits nobody on its way back", empty.stood and empty.struck == 0 and near.hits == 1,
		"%d hits on one that stands in its way, %d on the one it was thrown at" % [empty.struck, near.hits])
	var off := await _fetch(hz, weak, "fetches", OFF, true, NEAR)
	_t.check(label + "off the beat it does not", off.threw == [false] and not off.came, str(off))
	var plain := await _fetch(hz, weak, "", 0.0, true, NEAR)
	_t.check(label + "nor does Sable's throw on the beat", plain.threw == [true] and not plain.came, str(plain))
	_t.check(label + "the ball rolls on as with Sable's", near.going.distance_to(plain.going) < 0.6, "%s and %s" % [near.going, plain.going])
	await _wears_out(hz, weak, label)
	await _ends(hz, weak, label + "when play ends nothing of one that comes back is left", true)
	await _ends(hz, weak, label + "nor does one that still flew come back later", false)
	await _roofed(hz, label)


func _set_style(style: String) -> void:
	# The game itself asks the pilot who plays how they throw.
	_game.run.class_def = ClassDef.by_id("tarn" if style == "fetches" and not T.plant_active("--plant-no-fetch") else "pylon_engineer")


func _sturdy_at(at: Vector3) -> Node3D:
	var stands := _still(at)
	stands.max_hp = 1000.0
	stands.hp = 1000.0
	return stands


func _still(at: Vector3) -> Node3D:
	if _kind == "chaser":
		return super(at)
	var enemy: Node3D = _game.ctx.spawner.spawn_enemy(_kind, at + Vector3(0.0, 30.0, 0.0))
	enemy.velocity = Vector3.ZERO
	enemy.set_physics_process(false)
	_stand(enemy, at.x, at.z)
	return enemy


# The ball is `short` of the place when the machine is there. It rolls, or it stands on it.
func _put_ball(to: Vector3, short: float, left := PUT_S) -> void:
	var mps := 0.0 if short == ON_IT else BANK_MPS
	_game.player.reset_to(to + Vector3.FORWARD * (short + mps * left), Vector3.BACK * mps)


# Whether what was thrown is let go: a wreck breaks up, a machine that lives is back on the ground.
func _is_down(weak: bool, wreck: Dictionary) -> bool:
	if weak:
		return not wreck.is_empty() and not wreck.has("whole") and not wreck.has("rides") and wreck["left"] <= 0.0
	return is_instance_id_valid(_first) and instance_from_id(_first).is_on_floor()


func _rings_again() -> bool:
	var ring: RefCounted = _game.combat.machine_throw.ringing
	return ring != null and ring.id == _first


# One throw, with a machine in its way or none, and the ball `short` of the place when the thrown one is back there.
func _fetch(hz: int, weak: bool, style: String, since: float, stand: bool, short: float) -> Dictionary:
	var throws: RefCounted = _game.combat.machine_throw
	_set_style(style)
	_hold([])
	_since_beat = since
	var from := await _rings_at(hz, weak)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(60.0))
	var target := 0
	if stand:
		target = _sturdy_at(from + way * STANDS_M).get_instance_id()
	await _press((from + way * 18.0 - _game.player.ball_position()).slide(Vector3.UP))
	var out := {"came": false, "hit": false, "rings": false, "stood": false, "struck": 0, "hits": 0, "twice": 0, "down": false, "marked": false,
		"turned": 0.0, "mark_off": 0.0, "mps": 0.0, "going": Vector3.ZERO}
	var wreck := {}
	var between := 0
	var put := false
	var over := -1
	for i in int(2.6 * hz):
		await physics_frame
		if i == int(0.5 * hz):
			out.going = _game.player.state.velocity
		var comes: RefCounted = throws.coming()
		if comes != null:
			if not out.came:
				out.came = true
				wreck = comes.wreck
				var at: Vector3 = wreck["at"] if weak else instance_from_id(_first).global_position
				out.turned = rad_to_deg((comes.to - _game.player.ball_position()).slide(Vector3.UP).angle_to(_game.player.state.velocity.slide(Vector3.UP)))
				if not stand:
					# Only this way back is clear of the ball's own.
					between = _sturdy_at(at.lerp(comes.to, 0.3)).get_instance_id()
					out.stood = true
			_mark._process(0.0)
			out.mark_off = maxf(out.mark_off, maxf(_mark.global_position.distance_to(comes.ground), (_mark.global_position - comes.to).slide(Vector3.UP).length()) if _mark.visible else INF)
			if not put and comes.left <= (WAITS_S if short <= ON_IT else PUT_S):
				put = true
				_put_ball(comes.to, short, comes.left)
		elif out.came and over < 0:
			over = i
			out.struck = _hit.count(between)
			out.rings = _rings_again()
			_mark._process(0.0)
			out.marked = _mark.visible
		var loaded := range(3).filter(func(n: int) -> bool: return throws.carried(n) != null and throws.carried(n).id == _first)
		out.twice += int(loaded.size() > 1)
		if not out.came and i == int(NOT_S * hz):
			break
		if over >= 0 and i == over + int(0.3 * hz):
			out.rings = out.rings if short != FAR else out.rings or _rings_again()
			out.mps = _game.player.state.velocity.slide(Vector3.UP).length()
			_source.press = {"fire_pressed": true}
		if over >= 0 and i == over + int((1.0 if short == FAR else 0.4) * hz):
			break
	out.hits = _hit.count(target)
	out.hit = out.hits > 0
	out.down = _is_down(weak, wreck)
	out.threw = _threw.duplicate()
	return out


# The ball is there each time, and throws it again each time.
func _wears_out(hz: int, weak: bool, label: String) -> void:
	var throws: RefCounted = _game.combat.machine_throw
	_set_style("fetches")
	_since_beat = 0.0
	var _from := await _rings_at(hz, weak)
	var start := _spot("open")
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(60.0))
	var returns := 0
	for n in RETURNS + 2:
		if throws.ringing == null:
			break
		var stands := _sturdy_at(throws.ringing.at() + way * STANDS_M)
		await _press((stands.global_position - _game.player.ball_position()).slide(Vector3.UP))
		for i in 3:
			await physics_frame
		# Every throw begins at the same place, or the last ones would leave the park.
		_game.player.reset_to(start, Vector3.BACK * BANK_MPS)
		var came := false
		var put := false
		for i in int(2.4 * hz):
			await physics_frame
			var comes: RefCounted = throws.coming()
			if not came and comes == null and i > int(NOT_S * hz):
				break
			if comes != null:
				came = true
				if not put and comes.left <= PUT_S:
					put = true
					_put_ball(comes.to, NEAR)
			elif came:
				break
		stands.free()
		if not came:
			break
		returns += 1
		for i in int(WAIT_S * hz):
			await physics_frame
	_t.check(label + "after three returns it comes back no more", returns == RETURNS and _threw.size() == RETURNS + 1 and throws.ringing == null,
		"%d returns, %d throws" % [returns, _threw.size()])


# One whose body lies down where it ends, wrecked in the air by a blow: it is no wreck that could come back.
func _lies_down(hz: int) -> void:
	var throws: RefCounted = _game.combat.machine_throw
	_set_style("fetches")
	_since_beat = 0.0
	_kind = "plated_brute"
	var from := await _rings_at(hz, false)
	_kind = "chaser"
	var first: Node3D = instance_from_id(_first)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(60.0))
	await _press((from + way * 18.0 - _game.player.ball_position()).slide(Vector3.UP))
	for i in int(0.15 * hz):
		await physics_frame
	var flew: bool = _threw == [true] and first.body_stays() and not first.is_dead()
	first.take_damage(1000000.0)
	var ended: bool = not is_instance_valid(first) or first.is_dead()
	var came := false
	for i in int(NOT_S * hz):
		await physics_frame
		came = came or throws.coming() != null
	_t.check("a machine that lies down where it ends does not come back as a wreck", flew and ended and not came, "flew %s, ended %s, came %s" % [flew, ended, came])


# Play ends while one comes back, or while it still flies out.
func _ends(hz: int, weak: bool, what: String, back: bool) -> void:
	var throws: RefCounted = _game.combat.machine_throw
	_set_style("fetches")
	_since_beat = 0.0
	var from := await _rings_at(hz, weak)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(60.0))
	if back:
		_sturdy_at(from + way * STANDS_M)
	await _press((from + way * 18.0 - _game.player.ball_position()).slide(Vector3.UP))
	var wreck := {}
	var there := false
	for i in 2 * hz:
		await physics_frame
		var comes: RefCounted = throws.coming()
		if back and comes != null and comes.left < comes.takes * 0.5:
			there = true
			wreck = comes.wreck
			break
		if not back and i == int(0.3 * hz):
			there = _threw == [true] and comes == null
			wreck = throws.sent[0] if weak and not throws.sent.is_empty() else {}
			break
	throws.clear()
	var left := false
	for i in int(0.8 * hz):
		left = left or throws.coming() != null or throws.ringing != null
		await physics_frame
	var down := _is_down(weak, wreck)
	# One that lives and was just thrown may still be falling.
	var falls := not weak and not back
	_t.check(what, there and not left and throws.sent.is_empty() and (down or falls), "there %s, left %s, %d sent, down %s" % [there, left, throws.sent.size(), down])


# A roof over the field: the mark lies under it, where the ball rolls.
func _roofed(hz: int, label: String) -> void:
	_set_style("fetches")
	_since_beat = 0.0
	var from := await _rings_at(hz, false)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(60.0))
	var roof := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(120.0, 0.5, 120.0)
	roof.add_child(shape)
	_game.ctx.root.add_child(roof)
	roof.global_position = from + Vector3.UP * 3.0
	await _press((from + way * 18.0 - _game.player.ball_position()).slide(Vector3.UP))
	var lies := INF
	for i in 2 * hz:
		await physics_frame
		var comes: RefCounted = _game.combat.machine_throw.coming()
		if comes != null:
			lies = comes.ground.y - _game.player.ball_position().y
			break
	roof.free()
	_t.check(label + "under a roof the mark lies on the ground", lies < 0.0, "%.1f m over the ball" % lies)
