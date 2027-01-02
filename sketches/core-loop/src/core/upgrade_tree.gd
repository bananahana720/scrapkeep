extends RefCounted

const AbilityState := preload("res://src/core/ability_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Patch := preload("res://src/core/trees/patch.gd")
const Sable := preload("res://src/core/trees/sable.gd")
const Rivet := preload("res://src/core/trees/rivet.gd")
const Kest := preload("res://src/core/trees/kest.gd")
const Tarn := preload("res://src/core/trees/tarn.gd")
const Tally := preload("res://src/core/trees/tally.gd")
const Cannon := preload("res://src/core/trees/cannon.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const Augments := preload("res://src/movement/augments.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const Sticky := preload("res://src/combat/sticky.gd")


const DEPTHS := 4
const SIZE := 30
const WORLD_ONE_DEPTHS := 2
const WORLD_ONE_SIZE := 6
const TREES := {"pylon_engineer": Sable.NODES, "runner_gunner": Rivet.NODES, "demolitions_caster": Kest.NODES,
	"tarn": Tarn.NODES, "tally": Tally.NODES,
	"remembered_cannon": Cannon.NODES, "line_splicer": Patch.NODES}
const WORLD_ONE_TABLES := {"pylon_engineer": Sable, "runner_gunner": Rivet, "demolitions_caster": Kest, "tarn": Tarn,
	"tally": Tally,
	"remembered_cannon": Cannon, "line_splicer": Patch}

# The cards of a pilot who is on trial (class_def.gd trial): while the dial is above 0 they stand in for those with the same id.
const TRIALS := {"runner_gunner": {"dial": "kit.near_miss_gunner", "cards": Rivet.GUNNER, "drops": Rivet.GUNNER_DROPS}}

const KEYS := ["weapon", "movement", "special", "smash", "line", "ultimate"]
const OPS := ["swap", "knob", "proc", "pattern", "charges", "cooldown"]
const TAGS := ["air", "burst", "close", "ranged", "mobility", "mounted", "sustain", "cc_immune", "traps", "stealth"]
const OFFER_PAIR := "pair"
const OFFER_TAKE_OR_SKIP := "take_or_skip"
const OFFER_FORCED := "forced"
const NAME_WORDS := 3
const EFFECT_WORDS := 8

const KNOBS := {
	"throw_poles": {"default": false}, "mount_pass": {"default": false},
	"sprint_through": {"default": false}, "sprint_feed": {"default": false},
	"blast_ride": {"default": false}, "sticky_wait": {"default": false},
	"clamp_carry": {"default": false}, "claw_leap": {"default": false},
	"plate_ride": {"default": false}, "plate_track": {"default": false},
	"lane_kick": {"default": false}, "lane_load": {"default": false},
	"tie_crash": {"default": false}, "tie_pin": {"default": false},
	"live_fence": {"default": false}, "storm_drum": {"default": false},
	"ride_wire": {"default": false}, "call_home": {"default": false},
	"yard_poles": {"default": false}, "be_storm": {"default": false},
	"own_rail": {"default": false}, "burn_road": {"default": false},
	"ride_train": {"default": false}, "sprint_gears": {"default": false},
	"ride_cart": {"default": false}, "sprint_sides": {"default": false},
	"lane_back": {"default": false}, "kick_loads": {"default": false},
	"lane_row": {"default": false}, "kick_again": {"default": false},
	"lane_twice": {"default": false}, "kick_ahead": {"default": false},
	"splice_width": {"default": 1.0}, "splice_pulses": {"default": 0},
	"splice_ground": {"default": false}, "splice_refund": {"default": 0.0},
	"mount_reach": {"default": 1.0}, "grapple_fling": {"default": 0.0}, "air_charge": {"default": 1.0},
	"mount_cc_immune": {"default": false}, "vault_air": {"default": false}, "vault_lock": {"default": Augments.VAULT_FACE_COOLDOWN, "time": true},
	"mounted_recharge": {"default": 1.0}, "winch_mount": {"default": false}, "plant_all": {"default": false},
	"anchor_pulse": {"default": 0.0, "time": true}, "winch_punch": {"default": 1.0}, "discharge_chain": {"default": false},
	"special_echo": {"default": 0.0, "time": true}, "vault_gain": {"default": Augments.VAULT_GAIN},
	"vault_enemies": {"default": false}, "air_turret": {"default": false}, "mounted_autogauge": {"default": false},
	"winch_bank": {"default": 1.0}, "sentry": {"default": 0.0}, "mount_pulse": {"default": 0.0, "time": true},
	"plant_repel": {"default": 1.0}, "mass_launch": {"default": false},
	"sprint_fire_drain": {"default": 1.0}, "sprint_no_rebound": {"default": false}, "sprint_punch": {"default": Weapons.SPRINT_PUNCH},
	"blast_pull": {"default": false}, "sprint_full_blast": {"default": false}, "skid_keep": {"default": Augments.SKID_KEEP},
	"overdrive_immune": {"default": false}, "skid_pins": {"default": 1.0}, "crush_refund": {"default": 0.0},
	"sprint_perpetual": {"default": false}, "sprint_kick": {"default": 0.0}, "sprint_float": {"default": 1.0},
	"sticky_fuse": {"default": Weapons.STICKY_FUSE}, "sticky_max_live": {"default": Weapons.STICKY_MAX_LIVE},
	"cloak_sight": {"default": Weapons.CLOAK_SIGHT},
	"sticky_reach": {"default": Sticky.CONTACT_REACH}, "mini_count": {"default": Weapons.MINI_COUNT}, "glide_cloak": {"default": false},
	"cloak_keep": {"default": false}, "glide_bombs": {"default": 0.0, "time": true}, "rocket_auto": {"default": false},
	"line_marks": {"default": 0.0}, "sticky_chain": {"default": 0.0}, "sticky_breach": {"default": 1.0},
	"sticky_grow": {"default": false}, "slam_fall_scale": {"default": false}, "mini_linger": {"default": 0.0},
	"blink_cut": {"default": false}, "smoke_cloud": {"default": 0.0}, "sticky_ride": {"default": false},
	"mark_burst": {"default": false}, "line_charges": {"default": 0}, "cloak_free_blink": {"default": false},
	"cloak_hold_fast": {"default": false},
	"load_bounces": {"default": 0}, "load_keeps": {"default": 1.0}, "load_targets": {"default": 0},
	"ult_beats": {"default": 0},
	"ult_encore": {"default": false},
	"ult_radius": {"default": 0.0},
	"ult_volley": {"default": 0},
	"ult_pins": {"default": 1.0},
	"ult_settle": {"default": Weapons.SETTLE_SHARE},
}

const DAMAGE_FACTS := ["enemy_struck", "enemy_killed", "strike_deflected", "enemy_pinned"]
const ACTIONS := {
	"discharge": DAMAGE_FACTS,
	"blast": DAMAGE_FACTS,
	"volley": DAMAGE_FACTS + ["shot_fired"],
	"charge": DAMAGE_FACTS + ["sticky_detonated", "rocket_jumped", "cloak_started", "cloak_broken"],
	"detonate": DAMAGE_FACTS + ["sticky_detonated", "rocket_jumped", "cloak_started", "cloak_broken"],
	"grant_special": [], "grant_move": [], "refund_special": [], "refund_move": [], "overdrive": [], "air": [],
}

var class_id := ""
var picks: Array[String] = []
var turns: Array[String] = []
var turns_allowed := 0
var _chain_cap := CraftTurns.chain_cap(1)
var allowed := 0
var max_depth := DEPTHS
var world_one := false
var late_offer := false
var replaying := false
var events

var _knobs := {}
var _procs: Array = []
var _patterns := {}
var _tags: Array[String] = []
var _late_skipped := false

signal picked(node: Dictionary)
signal chain_grew(cap: int)


func has_procs() -> bool:
	return not _procs.is_empty()


func _init(events_ref = null) -> void:
	events = events_ref


static var unknown_warned := {}


static func reset_for_tests() -> void:
	unknown_warned.clear()
	_on_trial.clear()


static func depth_cap(world_index: int) -> int:
	return clampi(world_index + 1, WORLD_ONE_DEPTHS, DEPTHS)


static var _on_trial := {}


static func nodes(for_class: String, world_one := false) -> Array:
	if TRIALS.has(for_class) and ChallengeDials.f(String(TRIALS[for_class]["dial"])) > 0.0:
		var key := [for_class, world_one]
		if not _on_trial.has(key):
			var trial: Dictionary = TRIALS[for_class]
			_on_trial[key] = _table(for_class, world_one).map(func(card: Dictionary) -> Dictionary: return _for_trial(card, trial))
		return _on_trial[key]
	return _table(for_class, world_one)


static func _for_trial(card: Dictionary, trial: Dictionary) -> Dictionary:
	var cards: Dictionary = trial["cards"]
	var other: Dictionary = cards.get(card["id"], {})
	if other.is_empty():
		return card
	var out := card.duplicate()
	if not other.has("key"):
		return out.merged(other, true)
	for op: String in trial["drops"]:
		var _had := out.erase(op)
	return out.merged(other, true)


static func _table(for_class: String, early: bool) -> Array:
	if early and WORLD_ONE_TABLES.has(for_class):
		return WORLD_ONE_TABLES[for_class].NODES_WORLD_ONE
	if not TREES.has(for_class):
		if for_class == "":
			return []
		if not unknown_warned.has(for_class):
			unknown_warned[for_class] = true
			push_warning("upgrade_tree: no tree for '%s'; it offers no picks" % for_class)
		return []
	return TREES[for_class]


static func depth_of(index: int) -> int:
	return int(floor(log(float(index + 2)) / log(2.0)))


static func children_of(index: int) -> Array:
	return [2 * index + 2, 2 * index + 3]


static func index_of(for_class: String, node_id: String, world_one := false) -> int:
	var list := nodes(for_class, world_one)
	for i in list.size():
		if list[i]["id"] == node_id:
			return i
	return -1


static func node(for_class: String, node_id: String, world_one := false) -> Dictionary:
	var i := index_of(for_class, node_id, world_one)
	return nodes(for_class, world_one)[i] if i >= 0 else {}


static func path_to(for_class: String, node_id: String, world_one := false) -> Array[String]:
	var out: Array[String] = []
	var i := index_of(for_class, node_id, world_one)
	while i >= 0:
		out.push_front(nodes(for_class, world_one)[i]["id"])
		i = (i - 2) / 2 if i >= 2 else -1
	return out


static func icon_of(for_class: String, node_id: String, world_one := false) -> Dictionary:
	var i := index_of(for_class, node_id, world_one)
	if i < 0:
		return {}
	return {"id": nodes(for_class, world_one)[i]["icon"], "notch": depth_of(i)}


static func safe_pick_problems(for_class: String, n: Dictionary, earlier: Array = []) -> Array[String]:
	var out: Array[String] = []
	var id: String = n.get("id", "<fixture>")
	var def := ClassDef.by_id(for_class)
	if def == null:
		out.append("%s: unknown pilot '%s'" % [id, for_class])
		return out
	var slots := {}
	var knobs := {}
	for slot in AbilityState.SWAPPABLE:
		slots[slot] = def.get("%s_id" % slot)
	for k in KNOBS:
		knobs[k] = KNOBS[k]["default"]
	for prior in earlier:
		for slot in prior.get("swap", {}):
			slots[slot] = prior["swap"][slot]
		for k in prior.get("knob", {}):
			knobs[k] = prior["knob"][k]
	for slot in n.get("swap", {}):
		var replacement = n["swap"][slot]
		if not slots.has(slot) or not AbilityState.ABILITIES.has(replacement):
			out.append("%s: swap %s -> %s removes a valid slot ability" % [id, slot, replacement])
		elif _grows(slots[slot], replacement):
			continue
		elif replacement != slots[slot] or replacement != def.get("%s_id" % slot):
			out.append("%s: swap %s -> %s replaces ability %s" % [id, slot, replacement, slots[slot]])
	for k in n.get("knob", {}):
		if not KNOBS.has(k):
			out.append("%s: unknown knob '%s' cannot be certified safe" % [id, k])
			continue
		var value = n["knob"][k]
		var base = KNOBS[k]["default"]
		var previous = knobs[k]
		if typeof(base) == TYPE_BOOL:
			if typeof(value) != TYPE_BOOL:
				out.append("%s: knob %s is not a boolean" % [id, k])
			elif not value and (base or previous):
				out.append("%s: knob %s disables an enabled ability" % [id, k])
			elif k == "sprint_no_rebound" and value:
				out.append("%s: knob sprint_no_rebound removes enemy rebound" % id)
		elif typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
			out.append("%s: knob %s is not a finite number" % [id, k])
		elif float(value) < float(base):
			out.append("%s: knob %s lowers default %s to %s" % [id, k, base, value])
		elif float(value) < float(previous):
			out.append("%s: knob %s lowers earlier pick %s to %s" % [id, k, previous, value])
	return out


static func _grows(held, replacement) -> bool:
	var base := String(AbilityState.ABILITIES.get(String(replacement), {}).get("variant_of", ""))
	return base != "" and base == String(held)


static func safe_growth_problems(for_class: String, world_one := false) -> Array[String]:
	var out: Array[String] = []
	var list := nodes(for_class, world_one)
	if list.is_empty():
		out.append("%s: no growth tree" % for_class)
		return out
	if world_one:
		list = list.slice(0, WORLD_ONE_SIZE)
	for i in list.size():
		var earlier: Array = []
		var parent: int = (i - 2) / 2 if i >= 2 else -1
		while parent >= 0:
			earlier.push_front(list[parent])
			parent = (parent - 2) / 2 if parent >= 2 else -1
		out.append_array(safe_pick_problems(for_class, list[i], earlier))
	return out


static func problems(for_class: String, world_one := false) -> Array[String]:
	var out: Array[String] = []
	var list := nodes(for_class, world_one)
	if list.size() != SIZE:
		out.append("%s has %d nodes, not %d" % [for_class, list.size(), SIZE])
	var seen := {}
	var bus: Script = GameEvents
	var first_leaf := list.size() - 16
	if world_one:
		list = list.slice(0, WORLD_ONE_SIZE)
		first_leaf = WORLD_ONE_SIZE - 4
	for leaf in range(first_leaf, list.size()):
		var loop := _proc_loop(for_class, path_to(for_class, list[leaf].get("id", ""), world_one), world_one)
		if loop != "":
			out.append("%s: the build ending in %s can loop on %s" % [for_class, list[leaf].get("id", ""), loop])
	for n in list:
		var id: String = n.get("id", "")
		if id == "" or seen.has(id):
			out.append("%s: missing or repeated id '%s'" % [for_class, id])
		seen[id] = true
		var words: int = String(n.get("name", "")).split(" ", false).size()
		if words < 1 or words > NAME_WORDS:
			out.append("%s: name has %d words" % [id, words])
		words = String(n.get("effect", "")).split(" ", false).size()
		if words < 1 or words > EFFECT_WORDS:
			out.append("%s: effect has %d words" % [id, words])
		if not n.get("key", "") in KEYS:
			out.append("%s: key '%s' is not one of %s" % [id, n.get("key", ""), KEYS])
		if not String(n.get("icon", "")).begins_with("ab_"):
			out.append("%s: icon '%s' is not an ab_ id" % [id, n.get("icon", "")])
		var tags: Array = n.get("tags", [])
		if tags.is_empty() or tags.any(func(t): return not t in TAGS):
			out.append("%s: tags %s outside %s" % [id, tags, TAGS])
		if not OPS.any(func(op): return n.has(op)):
			out.append("%s: no op" % id)
		for k in n.get("knob", {}):
			if not KNOBS.has(k):
				out.append("%s: unknown knob '%s'" % [id, k])
		for slot in n.get("swap", {}):
			var variant: String = n["swap"][slot]
			if not slot in AbilityState.SWAPPABLE or not AbilityState.ABILITIES.has(variant):
				out.append("%s: swap %s -> %s is not a slot and ability row" % [id, slot, variant])
		for slot in n.get("charges", {}):
			if not slot in AbilityState.SLOTS or int(n["charges"][slot]) < 1:
				out.append("%s: charges %s" % [id, n["charges"]])
		for slot in n.get("cooldown", {}):
			if not slot in AbilityState.SLOTS:
				out.append("%s: cooldown slot %s" % [id, slot])
		for weapon in n.get("pattern", {}):
			if not weapon in Weapons.ALL:
				out.append("%s: pattern for unknown weapon %s" % [id, weapon])
				continue
			var base: Resource = Weapons.base(weapon)
			for part in n["pattern"][weapon]:
				for key in n["pattern"][weapon][part]:
					if not part in ["set", "add", "mul", "min"] or base.get(key) == null:
						out.append("%s: pattern %s.%s" % [id, part, key])
		for p in n.get("proc", []):
			if not ACTIONS.has(p.get("do", "")) or not bus.has_script_signal(p.get("on", "")):
				out.append("%s: proc %s" % [id, p])
	return out


static func _proc_loop(for_class: String, build: Array[String], world_one := false) -> String:
	var links := {}
	for id in build:
		for p in node(for_class, id, world_one).get("proc", []):
			if not links.has(p["on"]):
				links[p["on"]] = []
			links[p["on"]].append_array(ACTIONS.get(p["do"], []))
	for start in links:
		var frontier: Array = links[start].duplicate()
		var visited := {}
		while not frontier.is_empty():
			var fact = frontier.pop_back()
			if fact == start:
				return start
			if visited.has(fact):
				continue
			visited[fact] = true
			frontier.append_array(links.get(fact, []))
	return ""


func reset(for_class: String) -> void:
	class_id = for_class
	picks.clear()
	allowed = 0
	turns.clear()
	turns_allowed = 0
	_late_skipped = false
	reach(1)
	_resolve()


func open_checkpoint() -> void:
	if allowed >= max_depth or class_id == "":
		return
	allowed += 1
	if _path_pending() and not turn_pending():
		var depth := picks.size() + 1
		events_emit("tree_offered", [class_id, depth, offered(class_id, depth).map(func(n): return n["id"])])


# The hook chain grows with the way a run has come, not with what the pilot picked.
func reach(world: int, at_door := false) -> void:
	var cap := CraftTurns.chain_cap(world, at_door)
	if cap != _chain_cap:
		_chain_cap = cap
		chain_grew.emit(cap)


# Opens the turns a pilot has earned on reaching this world. A turn is offered before any
# upgrade that waits. Returns true when it opened one.
func open_turns(world: int, at_door := false) -> bool:
	reach(world, at_door)
	var due := CraftTurns.due(class_id, world, CraftTurns.ROWS, at_door)
	if due <= turns_allowed:
		return false
	turns_allowed = due
	_offer_next()
	return true


# A turn the pilot holds already has done its work on the buttons and is not told again.
func restore_turns(saved: Array) -> void:
	var held := turns.duplicate()
	turns.clear()
	for id in saved:
		if not CraftTurns.pair(class_id, turns.size() + 1).any(func(n): return n["id"] == id):
			break
		turns.append(String(id))
	turns_allowed = turns.size()
	_resolve()
	for id in turns:
		if not id in held:
			picked.emit(CraftTurns.node(class_id, id))


func chain_cap() -> int:
	return _chain_cap


func turn_pending() -> bool:
	return turns.size() < turns_allowed


func pending() -> bool:
	return turn_pending() or _path_pending()


# What the open choice is called in offered(), pick cards and the tree_offered fact: the depth
# of the next upgrade, or minus the number of the turn.
func next_depth() -> int:
	return -(turns.size() + 1) if turn_pending() else picks.size() + 1


func _offer_next() -> void:
	if pending():
		events_emit("tree_offered", [class_id, next_depth(), offered(class_id, next_depth()).map(func(n): return n["id"])])


func _path_pending() -> bool:
	return picks.size() < allowed and picks.size() < max_depth and not nodes(class_id, world_one).is_empty()


func offer_kind(depth: int) -> String:
	if world_one or depth != DEPTHS:
		return OFFER_PAIR
	if _late_skipped:
		return OFFER_FORCED
	if late_offer:
		return OFFER_TAKE_OR_SKIP
	return OFFER_PAIR


func late_item() -> Dictionary:
	if picks.size() < DEPTHS - 1 or offer_kind(DEPTHS) != OFFER_TAKE_OR_SKIP:
		return {}
	var list := nodes(class_id, world_one)
	var i := _late_index(class_id, list)
	return list[i] if i >= 0 else {}


func skip() -> bool:
	if turn_pending() or not _path_pending() or picks.size() + 1 != DEPTHS or late_item().is_empty():
		return false
	_late_skipped = true
	events_emit("tree_offered", [class_id, DEPTHS, offered(class_id, DEPTHS).map(func(n): return n["id"])])
	return true


func restore_late_skip(skipped: bool) -> void:
	_late_skipped = skipped


func late_skipped() -> bool:
	return _late_skipped


func offered(for_class: String, depth: int) -> Array:
	if depth < 0:
		return CraftTurns.pair(class_id, -depth) if for_class == class_id and turn_pending() and depth == next_depth() else []
	if for_class != class_id or depth < 1 or depth > max_depth or depth > picks.size() + 1:
		return []
	var early := _in_world_one(for_class, depth)
	var list := nodes(for_class, early)
	if list.is_empty():
		return []
	var pair := _pair_indices(for_class, list, depth, turns, early)
	if pair.is_empty():
		return []
	match offer_kind(depth):
		OFFER_TAKE_OR_SKIP:
			return [list[pair[_LATE]]]
		OFFER_FORCED:
			return [list[pair[1 - _LATE]]]
	return pair.map(func(i): return list[i])


# The first upgrade's card names the pair it leads to. A pilot who takes the second one only in the next world still
# gets that pair, but for a side that a turn has made useless. A saved run is replayed by the table it asks for
# (flow.gd), so that an older one loads with what it took.
func _in_world_one(for_class: String, depth: int) -> bool:
	return world_one or not replaying and depth == WORLD_ONE_DEPTHS and index_of(for_class, picks[0]) < 0


func _pair_indices(for_class: String, list: Array, depth: int, held_turns: Array = turns, early := world_one, once := false) -> Array:
	var pair := [0, 1]
	if depth > 1:
		pair = children_of(index_of(for_class, picks[depth - 2], early))
	if depth > 1 and not early and not _pair_fits(pair, list, depth):
		pair = _retained_pair(for_class, list, depth)
	if not _pair_fits(pair, list, depth):
		return []
	return _living_pair(list, pair, depth, CraftTurns.dead(for_class, held_turns, CraftTurns.ROWS, once))


# A turn can make an upgrade useless. The nearest one of the same depth takes its place.
func _living_pair(list: Array, pair: Array, depth: int, dead: Array) -> Array:
	for side in pair.size():
		if not list[pair[side]]["id"] in dead:
			continue
		var best := -1
		for i in list.size():
			var id: String = list[i]["id"]
			if depth_of(i) != depth or i in pair or id in dead or id in picks:
				continue
			if best < 0 or absi(i - pair[side]) < absi(best - pair[side]):
				best = i
		if best >= 0:
			pair[side] = best
	return pair


const _LATE := 0


func _late_index(for_class: String, list: Array) -> int:
	var pair := _pair_indices(for_class, list, DEPTHS)
	return int(pair[_LATE]) if not pair.is_empty() else -1


func _pair_fits(pair: Array, list: Array, depth: int) -> bool:
	return pair.size() == 2 and pair.all(func(i): return i >= 0 and i < list.size() and depth_of(i) == depth)


func _retained_pair(for_class: String, list: Array, depth: int) -> Array:
	var slot := index_of(for_class, picks[depth - 2], true)
	var first := index_of(for_class, picks[0], true)
	if slot < 0 or first < 0:
		return []
	var pair := children_of(slot)
	if not _pair_fits(pair, list, depth):
		return []
	var held := picks.slice(0, depth - 1)
	for n in pair.size():
		if list[pair[n]]["id"] not in held:
			continue
		var other: int = pair[1 - n]
		var found := -1
		for i in list.size():
			if depth_of(i) == depth and ((i + 2) >> (depth - 1)) - 2 == first and i != other \
					and list[i]["id"] not in held:
				found = i
				break
		if found < 0:
			return []
		pair[n] = found
	return pair


func pick(node_id: String) -> bool:
	if turn_pending():
		return _take_turn(node_id)
	if not _path_pending():
		return false
	var depth := picks.size() + 1
	if not offered(class_id, depth).any(func(n): return n["id"] == node_id) and not _was_offered(node_id, depth):
		return false
	var early := _in_world_one(class_id, depth)
	var row := node(class_id, node_id, early)
	picks.append(node_id)
	_resolve()
	picked.emit(row if not row.is_empty() else node(class_id, node_id, not early))
	events_emit("tree_picked", [class_id, node_id, depth])
	_offer_next()
	return true


func _take_turn(node_id: String) -> bool:
	var depth := next_depth()
	if not offered(class_id, depth).any(func(n): return n["id"] == node_id):
		return false
	turns.append(node_id)
	_resolve()
	picked.emit(CraftTurns.node(class_id, node_id))
	events_emit("tree_picked", [class_id, node_id, depth])
	_offer_next()
	return true


# A saved run replays its picks with its turns already taken. A pick made before a turn was
# offered from the pair as it stood then, and one made in an earlier build from the pair of that build.
func _was_offered(node_id: String, depth: int) -> bool:
	if not replaying:
		return false
	var list := nodes(class_id, world_one)
	for n in turns.size():
		if _pair_indices(class_id, list, depth, turns.slice(0, n)).any(func(i): return list[i]["id"] == node_id):
			return true
	return index_of(class_id, node_id, world_one) in _pair_indices(class_id, list, depth, turns, world_one, true)


# The held upgrades that a side of a turn makes useless.
static func ended_by(for_class: String, turn_id: String, held: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in CraftTurns.dead(for_class, [turn_id]):
		if id in held:
			out.append(node(for_class, id))
	return out


func path() -> Array[String]:
	return picks.duplicate()


func gives_swap(slot: String, ability: String) -> bool:
	for node_id in picks:
		var n := node(class_id, node_id, world_one)
		if n.is_empty() and not world_one:
			n = node(class_id, node_id, true)
		if n.get("swap", {}).get(slot, "") == ability:
			return true
	return false


func knob(name: String) -> Variant:
	return _knobs.get(name, KNOBS[name]["default"])


func procs() -> Array:
	return _procs


func pattern_ops(weapon_id: String) -> Array:
	return _patterns.get(weapon_id, [])


func branch_tags() -> PackedStringArray:
	return PackedStringArray(_tags)


static func apply_pick(abilities, n: Dictionary) -> void:
	for slot in n.get("swap", {}):
		if slot == AbilityState.ULTIMATE:
			abilities.ultimate_id = String(n["swap"][slot])
		else:
			abilities.swap(slot, n["swap"][slot])
	for slot in n.get("charges", {}):
		var extra := int(n["charges"][slot])
		abilities.set_max_charges(slot, abilities.slot(slot).max_charges + extra)
		abilities.grant(slot, extra)
	for slot in n.get("cooldown", {}):
		abilities.set_cooldown_scale(slot, abilities.slot(slot).cooldown_scale * float(n["cooldown"][slot]))


func _resolve() -> void:
	_knobs = {}
	_procs = []
	_patterns = {}
	_tags = []
	for id in picks + turns:
		var n := CraftTurns.node(class_id, id) if id in turns else node(class_id, id, world_one)
		if n.is_empty() and not world_one:
			n = node(class_id, id, true)
		for k in n.get("knob", {}):
			var value = n["knob"][k]
			if KNOBS[k].get("time", false) and float(value) > 0.0:
				value = maxf(AbilityState.COOLDOWN_FLOOR, float(value))
			_knobs[k] = value
		for p in n.get("proc", []):
			var row: Dictionary = p.duplicate()
			row["gap"] = maxf(AbilityState.COOLDOWN_FLOOR, float(row.get("gap", 0.5)))
			row["node"] = id
			_procs.append(row)
		for w in n.get("pattern", {}):
			if not _patterns.has(w):
				_patterns[w] = []
			_patterns[w].append(n["pattern"][w])
		for tag in n.get("tags", []):
			if not tag in _tags:
				_tags.append(tag)


func events_emit(kind: String, args: Array) -> void:
	if events != null and events.has_signal(kind):
		events.callv("emit_signal", [kind] + args)
