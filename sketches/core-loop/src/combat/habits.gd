extends RefCounted

const Rows := preload("res://src/combat/habit_rows.gd")

const HALF_LIFE := 45.0
const MIN_HABIT := 3.0
const WEAPON_HIT := 0.25

const BRACES := {
	"ram": {"kinds": ["ram"], "icon": "trg_on_speed_tier_up"},
	"rebound": {"kinds": ["ram", "stomp"], "icon": "trg_on_rebound"},
	"stomp": {"kinds": ["stomp"], "icon": "trg_on_land"},
	"smash": {"kinds": ["slam"], "icon": "trg_on_smash"},
	"vault": {"kinds": ["stomp", "slam"], "icon": "trg_on_vault"},
	"weapon": {"kinds": ["runner", "arc", "turret", "sticky", "shell", "claw", "ledger", "cannon"], "icon": "trg_on_hit"},
	"special": {"kinds": ["line", "runner", "arc", "turret", "claw", "ledger", "cannon"], "icon": "trg_on_charge_release"},
}
const MOVES := ["jump", "air", "boost", "grapple", "glide"]
const WEAPON_KINDS := ["runner", "arc", "turret", "sticky", "shell", "claw", "ledger", "cannon"]

var counts := {}
var class_id := ""
var runs := 0

var _events
var _world := 0
var _park := 0
# Pack -> who fell to what, and how long it has been quiet.
var _fights := {}
var _counted := {}
var _streak := {"act": "", "fights": 0}
var _known := {"act": "", "step": 0, "fights": 0}
# Act -> fights until they can notice it again.
var _forgotten := {}


func bind(events) -> void:
	_events = events
	events.run_started.connect(func(id: String): reset(id))
	events.enemy_struck.connect(func(_enemy: Node3D, kind: String, _force: float): _on_struck(kind))
	events.enemy_rebounded.connect(func(_enemy: Node3D, _speed: float): add("rebound"))
	events.vault_kicked.connect(func(_at: Vector3, _speed: float): add("vault"))
	events.special_used.connect(func(_id: String, _at: Vector3): add("special"))
	events.slammed.connect(func(_at: Vector3, _strength: float, _flatness: float): add("smash"))
	events.jumped.connect(func(air: bool): add("air" if air else "jump", 0.5))
	events.boosted.connect(func(_dir: Vector3): add("boost", 0.5))
	events.grapple_fired.connect(func(_anchor: Vector3): add("grapple"))


func reset(id := "") -> void:
	counts.clear()
	class_id = id
	runs += 1
	forget()


func add(habit: String, amount := 1.0) -> void:
	counts[habit] = float(counts.get(habit, 0.0)) + amount


func tick(delta: float) -> void:
	var keep := pow(0.5, delta / HALF_LIFE)
	for habit in counts:
		counts[habit] = float(counts[habit]) * keep
	for pack in _fights.keys():
		_fights[pack].quiet += delta
		if _fights[pack].quiet >= Rows.COUNT.quiet_s:
			_close(pack)


# Everything they learned about the pilot is gone.
func forget() -> void:
	_fights.clear()
	_counted.clear()
	_forgotten.clear()
	_streak = {"act": "", "fights": 0}
	_known = {"act": "", "step": 0, "fights": 0}


# `park` counts from 1 within its world. A new world has never met this pilot.
func enter(world: int, park: int) -> void:
	for pack in _fights.keys():
		_close(pack)
	_counted.clear()
	if world != _world:
		forget()
	_world = world
	_park = park


# One machine of a pack has fallen. Whoever belongs to no pack is no fight.
func fell(pack: int, source: String, by_hook: bool) -> void:
	if pack < 0 or _counted.has(pack):
		return
	var fight: Dictionary = _fights.get_or_add(pack, {"fell": 0, "acts": {}, "quiet": 0.0})
	fight.fell += 1
	fight.quiet = 0.0
	var act := Rows.act_of(source, by_hook)
	if act != "":
		fight.acts[act] = int(fight.acts.get(act, 0)) + 1


# 0 while they do not know the act, else how far they are with it.
func step_of(act: String) -> int:
	return _known.step if act != "" and _known.act == act else 0


# How many things a pack may prepare against the act in this park.
func prepares(act: String) -> int:
	var row := Rows.world_row(_world)
	if row.is_empty() or _park < int(row.from_park):
		return 0
	return int(row.posts.get(step_of(act), 0))


func count(habit: String) -> float:
	return float(counts.get(habit, 0.0))


func top() -> String:
	var best := ""
	var best_count := MIN_HABIT - 0.001
	for habit in BRACES:
		if count(habit) > best_count:
			best = habit
			best_count = count(habit)
	return best


func shares() -> Dictionary:
	var total := 0.0
	for habit in counts:
		total += float(counts[habit])
	var out := {}
	if total <= 0.0:
		return out
	for habit in counts:
		out[habit] = float(counts[habit]) / total
	return out


static func counter_bias_for(habit: String) -> Dictionary:
	match habit:
		"ram", "rebound", "boost":
			return {"ribbon_scale": 0.78, "brace_bonus": 1.0}
		"grapple":
			return {"ribbon_scale": 1.0, "brace_bonus": 1.25}
		_:
			return {"ribbon_scale": 1.0, "brace_bonus": 1.0}


func _close(pack: int) -> void:
	var fight: Dictionary = _fights[pack]
	_fights.erase(pack)
	_counted[pack] = true
	if fight.fell < Rows.COUNT.machines or fight.acts.is_empty():
		return
	var act := ""
	for one in fight.acts:
		if act == "" or fight.acts[one] > fight.acts[act] or (fight.acts[one] == fight.acts[act] and one == _known.act):
			act = one
	_fought(act)


func _fought(act: String) -> void:
	var rested := _forgotten.has(act)
	for one in _forgotten.keys():
		_forgotten[one] -= 1
		if _forgotten[one] <= 0:
			_forgotten.erase(one)
	if rested:
		return
	_streak = {"act": act, "fights": (_streak.fights if _streak.act == act else 0) + 1}
	if _known.act != "":
		if _known.act == act:
			_known.fights += 1
			if _known.fights < Rows.COUNT.fights_per_step:
				return
			_known.fights = 0
			if _known.step < Rows.HOLE:
				_known.step += 1
				_say()
				return
		_forget_known()
		return
	if act in Rows.world_row(_world).get("acts", []) and _streak.fights >= Rows.COUNT.fights_to_notice:
		_known = {"act": act, "step": Rows.NOTICED, "fights": 0}
		_say()


func _forget_known() -> void:
	_forgotten[_known.act] = int(Rows.COUNT.forgotten_for)
	_known.step = 0
	_say()
	_known = {"act": "", "step": 0, "fights": 0}
	_streak = {"act": "", "fights": 0}


func _say() -> void:
	if is_instance_valid(_events) and _events.has_signal("habit_stepped"):
		_events.habit_stepped.emit(_known.act, _known.step, _park)


func _on_struck(kind: String) -> void:
	match kind:
		"ram":
			add("ram")
		"stomp":
			add("stomp")
		"slam":
			pass
		_:
			if kind in WEAPON_KINDS:
				add("weapon", WEAPON_HIT)
