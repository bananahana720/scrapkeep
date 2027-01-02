extends SceneTree
@warning_ignore_start("return_value_discarded", "unsafe_method_access", "integer_division", "unsafe_cast", "unused_signal")
# guards: src/combat/cable_crew.gd _commit _go_live _live _bite flown
# guards: src/combat/telegraph.gd contains _covers run_body descriptor
# guards: src/combat/fleet.gd SCRIPTS
# guards: src/combat/roster.gd ROWS

# A machine hurts the ball only where and when its mark says so.
# 1. Every machine in the roster strikes at balls of its own, all at once on one flat floor. From just before the mark is
#    full one ball stands in the right place and is hit. The others stand just beside the mark, over it, or in its lane
#    with the body still ahead or already past, each tick on another spot, and where the mark was once it is gone.
# 2. Whenever a ball is hit, caught, dragged or thrown it is inside a mark of that machine, the mark is full, and the body
#    that runs down the mark is there. The ball waits inside the mark while it warns, so a blow too soon shows as well.
# 3. A crew's line gets a standing ball when its head is there: a near one first, a far one later.

const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const Counter := preload("res://src/combat/counter.gd")
const Fleet := preload("res://src/combat/fleet.gd")
const Habits := preload("res://src/combat/habits.gd")
const Lobber := preload("res://src/combat/lobber.gd")
const Miniboss := preload("res://src/combat/miniboss.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Roster := preload("res://src/combat/roster.gd")
const SpecialCues := preload("res://src/combat/special_cues.gd")
const Swarm := preload("res://src/combat/swarm.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# Where the ball is from just before the mark is full.
const RIGHT := 0
const LEFT_OF_IT := 1
const RIGHT_OF_IT := 2
const PAST_IT := 3
const SHORT_OF_IT := 4
const HOPS := 5
const OVER_IT := 6
const STANDS := 7
const PLACES: Array[String] = ["in the right place", "left of it", "right of it", "past it", "short of it", "round about it", "over it", "standing"]

const LURE := Vector3(12.0, 1.0, 0.0)
# So far outside. A blow that reaches further than its mark by more than this is found.
const MARGIN := 0.4
# Out of each other's reach, and all of them inside the 1000 m where machines do attack.
const APART := 80.0
const COLUMNS := 23
const HZ := 60
const LONGEST := 1200
# So many ticks after its mark went the machine is done.
const OVER_TICKS := 40
# A mark that is filled again and again is empty in the tick of its blow.
const NEARLY := 0.95

# These hurt nobody with a blow of their own. One that begins to is red here.
const NO_BLOW := {
	"linker": "It ties other machines together and never attacks.",
	"splitter": "It lets go of its pods, and the pods are a kind of their own.",
	"deflector": "A wall: it turns a ball that runs into it, and hurts none.",
	"lamp_swarm/bloom": "A light that draws the ball in and hurts none.",
}
# These have tests of their own and no roster attack to drive here.
const ELSEWHERE := {
	"warden": "The bosses' attacks: telegraph_timing_<boss>_test and the tests of each Warden.",
	"vault": "It is a thing to break and never strikes.",
}
# What a machine needs to strike, or to strike in another way, where a slow ball 12 m off is not enough.
# "lure": where the ball waits. "up": it flies this high. "hooked": it hangs on its line. "set": what the machine is given.
# "warm": so many attacks come first, with the ball in the right place. "behind": then it waits behind the machine.
# "rim": its place in a ring is near the edge. "ally": a hurt machine stands by.
const CASES := {
	"ballast_heavy/slam": {"lure": Vector3(3.5, 1.0, 0.0)},
	"boom_tender/buoy": {"set": {"popped": [true, true, true, true, true]}},
	"chaser/vault": {"up": 2.0},
	"dispatcher/flush": {"set": {"ignored_seconds": 99.0}},
	"foreman": {"ally": true},
	"hooker/whip": {"warm": 1, "behind": true},
	"jolt_layer/whip": {"warm": 1, "rim": true},
	"line_cutter/line in the air": {"up": 6.0, "hooked": true, "attack": "line"},
	"line_cutter/boomerang": {"up": 6.0, "hooked": true},
	"lobber": {"lure": Vector3(15.0, 1.0, 0.0)},
	"netcaster": {"warm": 1},
	"netcaster/in the air": {"up": 4.0},
	"plated_brute/charge": {"warm": 1},
	"plated_brute/hurl": {"up": 8.0, "hooked": true},
	"swatter/in the air": {"up": 4.0, "lure": Vector3(5.0, 4.0, 0.0)},
}
const CREWS: Array[String] = ["hooker", "winch_drone", "anchor_crew"]
# From the machine to the end of its lane, and from the middle of the head to the middle of a ball that it touches.
const LINE_S := 0.4
const HEAD_M := Tuning.RADIUS + 0.6


class Ground extends RefCounted:
	func height(_x: float, _z: float) -> float:
		return 0.0

	func drop_point(x: float, z: float, clearance := 1.8) -> Vector3:
		return Vector3(x, clearance, z)


class StillBall extends Node3D:
	signal struck(how: String)

	class Motion:
		var velocity := Vector3.ZERO
		var grounded := true
		var carving := false
		var contact_normal := Vector3.UP

		func on_floor() -> bool:
			return grounded

	class Kit:
		var hooked := false
		var gliding := false
		var slamming := false
		var sprinting := false
		var on_body := false
		var rope := 10.0
		var anchor := Vector3.ZERO
		var anchor_body: Node3D = null

	class Skills:
		func jam(_seconds: float) -> void:
			pass

	var course := Vector3.ZERO
	var drawn_at := Vector3.ZERO
	var state := Motion.new()
	var kit := Kit.new()
	var tuning := Tuning.new()
	var abilities := Skills.new()
	var events: RefCounted = null
	var class_def: RefCounted = null

	func ball_position() -> Vector3:
		return global_position

	func shown_position() -> Vector3:
		return drawn_at

	func planar_velocity() -> Vector3:
		return course

	func speed_tier() -> int:
		return 0

	func heft() -> float:
		return 1.0

	func cut_line(_by: String) -> void:
		kit.hooked = false

	func crowd_control(_what: String, _accel: Vector3, _soft := false) -> bool:
		struck.emit("crowd_control")
		return true

	func shove(_by: Vector3) -> void:
		struck.emit("shove")

	func add_external_accel(_by: Vector3) -> void:
		struck.emit("pull")

	func launch(_by: Vector3) -> void:
		struck.emit("launch")


class Holds extends RefCounted:
	const PLAYER_BREAKS := []
	@warning_ignore("unused_signal")
	signal released(source: Node3D, reason: String)
	signal caught(kind: String)
	var player: StillBall
	var ctx := Calm.new()

	func catch(_source: Node3D, kind: String, _breaks: Array, _seconds := 0.0, _shove := Vector3.ZERO, _anchor: Variant = null) -> bool:
		caught.emit("catch " + kind)
		return true

	func held(_source: Node3D) -> bool:
		return false

	func pull(_source: Node3D, _a: Variant = null, _b: Variant = null, _c: Variant = null) -> void:
		caught.emit("pull")

	func release(_source: Node3D, _reason := "") -> void:
		pass


class Bus extends RefCounted:
	@warning_ignore("unused_signal")
	signal jumped


class Calm extends RefCounted:
	var calm := true
	var events := Bus.new()


# Nobody joins the machine that calls for help.
class Nobody extends Node:
	func muster(_who: Variant, _at: Vector3) -> Node3D:
		return null


class Crew extends Node:
	signal weak_point_opened(a: Variant, b: Variant, c: Variant)
	signal vent_charging(a: Variant, b: Variant)
	signal vent_erupted(a: Variant)
	var habits := Habits.new()
	var combat: Node = null
	var ctx: RefCounted = null

	func discover(_what: String, _at: Vector3) -> void:
		pass

	func events() -> Node:
		return self

	func on_swarm_scattered(_a: Variant, _b: Variant, _c: Variant) -> void:
		pass

	func mind_adapt(_a: Variant, _b: Variant, _c: Variant) -> void:
		pass


# One machine, its marks and its ball.
class Yard extends Node3D:
	var ctx := {"calm": true}
	var say := ""
	var kind := ""
	var attack := ""
	var needs := {}
	var place := RIGHT
	var rounds := 1
	var warm := 0
	var unit: Node3D
	var ball := StillBall.new()
	var holds := Holds.new()
	var crew := Crew.new()
	var ended := false
	# Every hit that the marks did not show.
	var wrong: Array[String] = []
	# Hits in the attacks that count.
	var hits := 0
	var full_at := -1
	var hit_at := -1
	var lane_m := 0.0

	var _ground: Ground
	var _lure := LURE
	var _up := 0.0
	var _tick := 0
	var _round := 0
	var _full := false
	var _gone := 0
	var _was := {}
	var _body := {}
	var _strides := {}
	var _began := {}
	var _last := Vector3.INF

	func begin(ground: Ground) -> void:
		_ground = ground
		set_meta(AttackBudget.OFF_META, true)
		add_child(ball)
		add_child(crew)
		if kind == "dispatcher":
			crew.combat = Nobody.new()
			crew.add_child(crew.combat)
		_up = needs.get("up", 0.0)
		_lure = needs.get("lure", LURE)
		if _up > 0.0:
			_lure.y = _up
		ball.position = _lure
		ball.state.grounded = _up == 0.0
		ball.kit.anchor = ball.global_position + Vector3.UP * ball.kit.rope
		ball.kit.hooked = needs.get("hooked", false)
		ball.struck.connect(_on_struck)
		holds.player = ball
		holds.caught.connect(_on_struck)
		crew.habits.add("ram", 5.0)
		if kind == "swarm_remnant":
			var rack := Swarm.new(crew)
			_stand(unit, Vector3(0.0, 1.1, 0.0), {"swarm": rack})
			for i in range(1, rack.size()):
				_stand((unit.get_script() as GDScript).new(), Vector3(-1.0 - i * 0.9, 1.1, 0.9 * (i % 3 - 1)), {"swarm": rack})
			return
		if needs.get("ally", false):
			var ally: Node3D = (load(Roster.row("splitter")["script"]) as GDScript).new()
			_stand(ally, Vector3(-5.0, 1.1, 0.0), {"kind": "splitter"})
			ally.set("hp", float(ally.get("max_hp")) * 0.1)
		_stand(unit, Vector3(0.0, 1.1, 0.0), {"kind": kind})
		for what: String in needs.get("set", {}):
			unit.set(what, needs["set"][what])
		if "next_attack" in unit:
			unit.set("next_attack", attack)
		if unit is Counter:
			(unit as Counter).prime_attack()
		if unit is Lobber:
			(unit as Lobber).fired.connect(_shell)

	func _stand(who: Node3D, at: Vector3, spec: Dictionary) -> void:
		who.position = at
		add_child(who)
		spec.merge({"kind": kind, "holds": holds, "fleet": crew})
		who.setup(ball, _ground, self, func() -> bool: return true, 1.0, spec)
		if SpecialCues.attach(who):
			who.connect("special_tell", func(_moment: String) -> void: pass)
		_listen(who)

	func _shell(from: Vector3, to: Vector3, flight: float) -> void:
		var shell := Projectile.new()
		add_child(shell)
		shell.setup(ball, _ground, self, func() -> bool: return true, from, to, flight, unit, false)
		_listen(shell)

	func _listen(who: Node) -> void:
		if who.has_signal("hit_player"):
			who.connect("hit_player", func(amount: float, _shove: Vector3) -> void:
				if amount > 0.0:
					_on_struck("a hit of %d" % roundi(amount)))

	# Everything of this machine that says where it hurts: its marks, and what lies burning.
	func _marks() -> Array[Node3D]:
		var out: Array[Node3D] = []
		for child in get_children():
			if child != unit and child.has_method("contains") and not child.is_queued_for_deletion():
				out.append(child as Node3D)
			for below in child.get_children():
				if below.has_method("contains") and not below.is_queued_for_deletion():
					out.append(below as Node3D)
		return out

	func _shown(mark: Node3D) -> Dictionary:
		if not mark.has_method("descriptor") or not mark.is_in_group("telegraph"):
			return {}
		var d: Dictionary = mark.call("descriptor")
		return d

	func _on_struck(how: String) -> void:
		if hit_at < 0:
			hit_at = _tick
		var at := ball.global_position
		var why := PackedStringArray()
		for mark in _marks():
			var d := _shown(mark)
			var inside: bool = mark.call("contains", at)
			if d.is_empty():
				if inside and not mark.has_method("descriptor"):
					_count()
					return
				continue
			var was: float = _was.get(mark.get_instance_id(), 0.0)
			var p: float = d["progress"]
			# Full in this tick or the next: nobody sees less.
			var full := p + absf(p - was) >= 1.0 or p < was and was >= NEARLY
			var off := 0.0
			if d.has("body_m"):
				off = absf((at - Vector3(d["centre"])).dot(d["dir"]) - float(d["body_m"])) - float(d["body_reach"])
			if inside and full and off <= 0.01:
				_count()
				return
			why.append("%s %s, %d%% full%s" % [d["form"], "round the ball" if inside else "beside the ball", roundi(p * 100.0),
				", its body %.1f m too far off" % off if off > 0.01 else ""])
		wrong.append("%s: %s at %s in tick %d, %s" % [PLACES[place], how, to_local(at).snappedf(0.1), _tick, "no mark" if why.is_empty() else "; ".join(why)])

	# Attacks that came and went with a full mark.
	func full_rounds() -> int:
		return _round

	func _count() -> void:
		if _round >= warm:
			hits += 1

	# Before the machine moves.
	func step() -> void:
		_tick += 1
		var all: Array[Node3D] = []
		var lying: Array[Node3D] = []
		for mark in _marks():
			if not _shown(mark).is_empty():
				all.append(mark)
			elif not mark.has_method("descriptor"):
				lying.append(mark)
		var due: Node3D = null
		for mark in all:
			if _is_due(mark):
				due = mark
		if all.is_empty():
			_between()
			return
		_gone = 0
		if place == STANDS:
			if due != null and _shown(due)["progress"] >= 1.0 and full_at < 0:
				full_at = _tick
				lane_m = _shown(due).get("length", 0.0)
			ended = full_at >= 0 and hit_at >= 0
			return
		if due == null:
			if not all.back().call("contains", ball.global_position):
				_put(_inside(all.back()))
			return
		_full = true
		_last = _inside(due)
		_put(_last if place == RIGHT or _round < warm else _outside(due, all + lying))

	func _between() -> void:
		if _full:
			_gone += 1
			if _gone == 1:
				_round += 1
			if _round >= rounds:
				# What still hurts here has no mark any more.
				if place != RIGHT and place != STANDS:
					_put(_last)
				ended = _gone > OVER_TICKS
			elif _gone > 1:
				_full = false
		if not _full and place != STANDS:
			ball.position = _lure
			if _round > 0 and needs.get("behind", false):
				ball.global_position = unit.global_position - unit.global_basis.z.normalized() * 6.0
				ball.position.y = 1.0
		ended = ended or _tick > LONGEST

	# Full, or so near to it that the blow can come in this tick or the next.
	func _is_due(mark: Node3D) -> bool:
		var id := mark.get_instance_id()
		var d := _shown(mark)
		var p: float = d["progress"]
		var pace: float = p - float(_was.get(id, p))
		_was[id] = p
		if d.has("body_m"):
			_strides[id] = absf(float(d["body_m"]) - float(_body.get(id, d["body_m"])))
			_body[id] = d["body_m"]
		if not _began.has(id):
			_began[id] = unit.global_position
		return p >= 1.0 or pace > 0.0 and p + pace * 2.5 >= 1.0

	func _put(at: Vector3) -> void:
		ball.global_position = at

	func _ahead(mark: Node3D) -> Vector3:
		var way: Vector3 = mark.get("dir")
		return way

	func _high(d: Dictionary) -> float:
		var reach: float = d["reach"]
		if d.has("aerial"):
			return reach * 0.5
		return _up if _up > 0.0 and _up < reach else 1.0

	# A place where it has to hit: at the body if one runs down the mark, at the machine if that does.
	func _inside(mark: Node3D) -> Vector3:
		var d := _shown(mark)
		var centre: Vector3 = d["centre"]
		var ahead := _ahead(mark)
		var out := 0.0
		if d["form"] == "lane":
			var length: float = d["length"]
			out = length * 0.5
			if d.has("body_m"):
				out = clampf(d["body_m"], 1.0, length - 0.1)
			elif unit.global_position.distance_to(_began.get(mark.get_instance_id(), unit.global_position)) > 1.0:
				out = clampf((unit.global_position - centre).dot(ahead), 1.0, length - 0.1)
		elif d.has("front"):
			out = clampf(d["front"], 1.0, d["r_out"])
		else:
			out = float(d["r_out"]) * (0.95 if needs.get("rim", false) else 0.6)
		return centre + ahead * out + Vector3.UP * _high(d)

	func _outside(mark: Node3D, all: Array[Node3D]) -> Vector3:
		var d := _shown(mark)
		var centre: Vector3 = d["centre"] + Vector3.UP * _high(d)
		var ahead := _ahead(mark)
		var side := Vector3(-ahead.z, 0.0, ahead.x)
		if place == OVER_IT:
			return _inside(mark) + Vector3.UP * (float(d["reach"]) - _high(d) + MARGIN)
		var to := place if place != HOPS else LEFT_OF_IT + _tick % 4
		var way: Vector3 = {LEFT_OF_IT: -side, RIGHT_OF_IT: side, PAST_IT: ahead, SHORT_OF_IT: -ahead}[to]
		var from := centre
		if d["form"] == "lane":
			var length: float = d["length"]
			var along: float = length * [0.15, 0.35, 0.55, 0.75, 0.95][_tick % 5]
			if d.has("body_m"):
				var body: float = d["body_m"]
				var gap: float = float(d["body_reach"]) + MARGIN
				var next: float = body + gap + maxf(1.2, _strides.get(mark.get_instance_id(), 0.0))
				if to == PAST_IT and next < length:
					return centre + ahead * next
				if to == SHORT_OF_IT and body - gap > 0.2:
					return centre + ahead * (body - gap)
				along = clampf(body, 0.2, length)
			from = centre + ahead * along
		elif d.has("front"):
			var front: float = d["front"]
			if to == SHORT_OF_IT and front > Threat.WAVE_EDGE + MARGIN:
				return centre + ahead * (front - Threat.WAVE_EDGE - MARGIN)
			if to != PAST_IT:
				return centre + ahead * (front + Threat.WAVE_EDGE + MARGIN + 1.0)
			return centre + ahead * (float(d["r_out"]) + MARGIN)
		elif float(d["a1"]) - float(d["a0"]) < TAU - 0.01:
			from = centre + ahead * float(d["r_out"]) * 0.6
		var out := 0.0
		while out < 60.0 and _in_any(all, from + way * out):
			out += 1.0
		var inner := maxf(0.0, out - 1.0)
		for i in 5:
			var half := (inner + out) * 0.5
			if _in_any(all, from + way * half):
				inner = half
			else:
				out = half
		return from + way * (out + MARGIN)

	func _in_any(all: Array[Node3D], at: Vector3) -> bool:
		for mark in all:
			if mark.call("contains", at):
				return true
		return false


var _t := T.new("blow_where_shown_test")
var _ground := Ground.new()
var _yards: Array[Yard] = []
var _spot := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = HZ
	var floor_body := StaticBody3D.new()
	var plate := CollisionShape3D.new()
	plate.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(plate)
	root.add_child(floor_body)
	var cases := _cases()
	var crews: Array[Yard] = []
	for kind in CREWS:
		for share: float in [0.3, 0.8]:
			crews.append(_add(kind, {"lure": Vector3(24.0 * share if kind == "hooker" else 18.0 * share, 1.0, 0.0)}, STANDS))
	for say: String in cases:
		for place in STANDS if _blow_less(say) == "" else 1:
			_add(say, cases[say], place)
	await _fight()
	_judge(cases)
	_times(crews)
	quit(_t.verdict())


# Every attack there is, by name. Attacks that a machine lets a test choose are read from its script.
func _cases() -> Dictionary:
	var out := {}
	for kind: String in Roster.ROWS.keys() + Rogue.ROWS.keys():
		if ELSEWHERE.has(kind) or not (_by_hand(kind) or Fleet.SCRIPTS.has(kind) or Roster.built(kind)):
			continue
		for attack in _attacks(kind):
			var say := kind if attack == "" else "%s/%s" % [kind, attack]
			out[say] = CASES.get(say, {})
		for say: String in CASES:
			if say.get_slice("/", 0) == kind:
				out[say] = CASES[say]
	return out


# Why it strikes no blow, empty for one that does.
func _blow_less(say: String) -> String:
	return NO_BLOW.get(say, NO_BLOW.get(say.get_slice("/", 0), ""))


func _by_hand(kind: String) -> bool:
	return kind in ["chaser", "lobber", "miniboss"] or Rogue.ROWS.has(kind)


func _make(kind: String) -> Node3D:
	match kind:
		"chaser":
			return Chaser.new()
		"lobber":
			return Lobber.new()
		"miniboss":
			return Miniboss.new()
	if Rogue.ROWS.has(kind):
		return Rogue.make(kind)
	var script: GDScript = Fleet.SCRIPTS[kind] if Fleet.SCRIPTS.has(kind) else load(Roster.row(kind)["script"])
	return script.new()


func _attacks(kind: String) -> Array[String]:
	var out: Array[String] = []
	var made := _make(kind)
	if "next_attack" in made:
		for found in RegEx.create_from_string("next_attack == \"(\\w+)\"").search_all((made.get_script() as GDScript).source_code):
			if not found.get_string(1) in out:
				out.append(found.get_string(1))
	made.free()
	if out.is_empty():
		out.append("")
	return out


func _add(say: String, needs: Dictionary, place: int) -> Yard:
	var yard := Yard.new()
	yard.say = say
	yard.kind = say.get_slice("/", 0)
	yard.attack = needs.get("attack", say.get_slice("/", 1) if "/" in say else "")
	yard.needs = needs
	yard.place = place
	yard.warm = needs.get("warm", 0)
	# Two attacks by turns, and both count.
	yard.rounds = yard.warm + (2 if Rogue.ROWS.has(yard.kind) or yard.kind == "miniboss" else 1)
	yard.unit = _make(yard.kind)
	# A rogue lifts a machine from as far as it can: an empty row lies before them.
	if Rogue.ROWS.has(yard.kind) and not _yards.is_empty() and not Rogue.ROWS.has(_yards.back().kind):
		_spot = (_spot / COLUMNS + 2) * COLUMNS
	yard.position = Vector3(_spot % COLUMNS - COLUMNS / 2, 0.0, _spot / COLUMNS - COLUMNS / 2) * APART
	_spot += 1
	root.add_child(yard)
	yard.begin(_ground)
	_yards.append(yard)
	return yard


func _fight() -> void:
	var left := _yards.duplicate()
	while not left.is_empty():
		await physics_frame
		for yard: Yard in left:
			yard.step()
			if yard.ended:
				for child in yard.get_children():
					child.queue_free()
		left = left.filter(func(yard: Yard) -> bool: return not yard.ended)
	await physics_frame


func _judge(cases: Dictionary) -> void:
	for say: String in cases:
		var of_it := _yards.filter(func(yard: Yard) -> bool: return yard.say == say and yard.place != STANDS)
		var wrong: Array[String] = []
		var idle := PackedStringArray()
		for yard: Yard in of_it:
			wrong.append_array(yard.wrong)
			if yard.full_rounds() < yard.rounds:
				idle.append(PLACES[yard.place])
		if _blow_less(say) != "":
			_t.eq("%s: hits of a machine that strikes no blow" % say, of_it[0].hits, 0)
		else:
			_t.check("%s: it strikes at every ball, and hits the one in the right place" % say, idle.is_empty() and of_it[0].hits > 0,
				"%d hits%s" % [of_it[0].hits, "" if idle.is_empty() else ", no blow at the ball " + ", ".join(idle)])
		_t.check("%s: a ball is hit only in a full mark, and where its body is" % say, wrong.is_empty(), "%d wrong: %s" % [wrong.size(), " | ".join(wrong.slice(0, 3))])


func _times(crews: Array[Yard]) -> void:
	for i in range(0, crews.size(), 2):
		var took: Array[float] = []
		for yard: Yard in [crews[i], crews[i + 1]]:
			var along: float = yard.needs["lure"].x
			var want := LINE_S * (along - HEAD_M) / yard.lane_m
			took.append((yard.hit_at - yard.full_at) / float(HZ) if yard.hit_at >= 0 else INF)
			_t.near("%s: seconds from the full mark until a ball %.1f m down the lane is hit" % [yard.say, along], took.back(), want, 0.035)
		_t.check("%s: the near ball is hit well before the far one" % crews[i].say, took[1] - took[0] > LINE_S * 0.3, str(took))
