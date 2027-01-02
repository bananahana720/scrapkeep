extends Node

const WhyCallout := preload("res://src/ui/why_callout.gd")
const StartPicks := preload("res://src/core/start_picks.gd")
const ScreenCards := preload("res://src/core/screen_cards.gd")


# The one card the screen holds besides the job line. A higher rank takes it from a lower one,
# whose owner sees holds() turn false and takes its words down.
enum Rank { NOTE, EVENT, FIND, LINE, TEACH, STAGE, STORY, BOSS, VICTORY }

const SETTLE := 2.0
const FIND_HOLD := WhyCallout.CALM_SECONDS
# Small gifts (a part's first find, a set, a trick two parts do together) come while one steers. After the card of one the
# next waits this long, and a card that a red warning takes down sooner than GIFT_READ_S comes again: nobody has read it.
const GIFT_REST_S := 12.0
const GIFT_READ_S := 2.0
const ASK_WINDOW := 0.3
const RIDE_TAIL := 1.0
# A ball thrown or flying this long, or one just hit, has the player steering: nothing new comes up
# but a danger warning or a boss.
const FLIGHT_S := 0.35
const FLIGHT_MPS := 8.0
const HIT_S := 1.0
# A card that is fading out holds the next one back no longer than this, in real time: a fade cut off
# half way is never taken back, and nothing may wait on it for good.
const LEAVE_MAX_S := 0.6
# After the blow that breaks a Warden or a world's boss the fall is what there is to see: no reward card, no pick
# of an upgrade and no banner comes up for this long, in game time. What is due waits and comes afterwards.
const WIN_S := 4.0
# A card that waits for the words of a choice comes back once they are this far from its place.
const CHOICE_ROOM := 24.0
# An ordinary fight is an exchange of blows: the ball struck a machine or was struck, a machine within NEAR_M of it
# winds up, or a machine's blow or shot is about to land within LANDS_M. Both count from where the ball will roll
# in AHEAD_S too: a fast one is upon a far machine before its blow falls. It is over LULL_S after the last of these.
# Machines that stand or work about the ball are none, however many and however close.
const NEAR_M := 30.0
const LANDS_M := 15.0
const AHEAD_S := 1.5
const LULL_S := WhyCallout.CALM_SECONDS

# Told the moment a higher claim takes the card from `key`: its owner takes the words down then,
# so no frame is ever drawn with both.
signal lost(key: String)

var _sources: Array[Callable] = []
var opening_line := Callable()
var _starter := ""
var _win_left := 0.0
# Cards still fading, key to the seconds left.
var _leaving := {}
# Cards whose place lies over the words of a choice, by key.
var _aside := {}
var _blows_for := 0.0
# Fights known by name alone. An enemy of this kind that is in the world is followed itself
# (`_fighters`, instance id to kind): two of a kind each count, and one that goes without dying
# takes its fight along.
var _fights := {}
var _fighters := {}
var _quiet_for := INF
var _combat_quiet := INF
var _waiting: Array[String] = []
var _firsts := {}
var _holder := ""
var _rank := Rank.NOTE
var _kept := false
var _clock := 0.0
var _asked := {}
var _in_line := {}
var _flow = null
var _carry = null
var _ride_tail := 0.0
var _ctx = null
var _flying := 0.0
# Until a park's first smash (first_words.gd): what somebody says comes up, and everything written waits.
var only_speech := false
# A park's first seconds and its first words (first_words.gd): a gift's card waits, and so does the radio's.
var view_first := false
var _hit := 0.0
var _gift := ""
var _gift_up := 0.0
var _gift_rest := 0.0


func setup(ctx) -> void:
	name = "ScreenBusy"
	add_to_group(ScreenCards.OWNER)
	_flow = ctx.flow
	_ctx = ctx
	_carry = ctx.carry
	_carry.took.connect(_hush)
	_carry.let_go.connect(func(): _ride_tail = RIDE_TAIL)
	var events = ctx.events
	# The reveal and its codex card can request the screen in the very
	# same signal that grants the part, before the deal has closed.
	events.part_gained.connect(func(id: String, source: String):
		if source == StartPicks.SOURCE:
			_starter = id)
	events.enemy_struck.connect(func(_enemy: Node3D, _kind: String, _force: float): _blow())
	events.fight_phase_changed.connect(func(id: String, _phase: int, _phases: int): _name_fight(id))
	events.boss_arena_entered.connect(func(): _fights["boss"] = true)
	events.enemy_killed.connect(func(kind: String, _at: Vector3, _scrap: int): _fights.erase(kind))
	# A boss has the arena to itself and names its phases after itself: its fall ends every fight.
	events.boss_defeated.connect(_end_named_fights)
	events.boss_defeated.connect(_hold_for_win)
	events.beacon_unsealed.connect(func(_stage: int): fight_over(); _hold_for_win())
	events.run_started.connect(func(_class_id: String): fight_over(); drop_all(); _combat_quiet = INF)
	events.stage_entered.connect(func(_stage: int, _retry: bool): fight_over(); _combat_quiet = INF)
	events.stage_content_cleared.connect(func(reason: String):
		if reason != "arena_retry":
			_end_named_fights())
	events.run_ended.connect(func(_won: bool): drop_all())
	# A run left in the middle of a boss fight ends that fight.
	events.flow_changed.connect(func(state: String):
		if state == "title":
			fight_over())
	events.player_hit.connect(func(_amount: float, _source: String): _hit = HIT_S; _blow())


func _hold_for_win() -> void:
	_win_left = WIN_S


# The fall of a Warden or a boss is still being watched (WIN_S).
func win_held() -> bool:
	return _win_left > 0.0


func add_source(source: Callable) -> void:
	_sources.append(source)


# What waits for some quiet counts it from the last blow, not from the end of the lull after it.
func _blow() -> void:
	_blows_for = LULL_S
	_quiet_for = 0.0
	_combat_quiet = 0.0


func fight_over() -> void:
	_blows_for = 0.0
	_end_named_fights()


func _end_named_fights() -> void:
	_fights.clear()
	_fighters.clear()


# A mini-boss or rogue names its fight by entering a later phase, so it is found in that state.
func _name_fight(id: String) -> void:
	var named: Array = get_tree().get_nodes_in_group("enemy").filter(func(node): return _fights_as(node, id)) if is_inside_tree() else []
	if named.is_empty():
		_fights[id] = true
		return
	_fights.erase(id)
	for node in named:
		_fighters[node.get_instance_id()] = id


static func _fights_as(node: Object, kind: String) -> bool:
	return node is Node and node.has_method("enter_phase") and node.is_inside_tree() and not node.is_queued_for_deletion() \
		and not node.is_dead() and node.get("leaving") != true and node.kind == kind and node.phase >= 2


func _enemy_fighting() -> bool:
	for id in _fighters.keys():
		var node := instance_from_id(id)
		if node != null and _fights_as(node, _fighters[id]):
			return true
		_fighters.erase(id)
	return false


# A Warden's fight or a boss's arena.
func gate_fight() -> bool:
	return _fights.has("boss") or _fights.has("warden") or WhyCallout.warden_fight_live(_flow)


func fighting() -> bool:
	return _blows_for > 0.0 or named_fight()


# A mini-boss, a rogue, a Warden or a boss. Ordinary machines about the ball are not one.
func named_fight() -> bool:
	return not _fights.is_empty() or _enemy_fighting() or WhyCallout.warden_fight_live(_flow)


# A fight met on the way: not a boss's arena or a Warden's fight, which keep their own rules.
func field_fight() -> bool:
	return named_fight() and not (_fights.has("boss") or _fights.has("warden") or WhyCallout.warden_fight_live(_flow))


func _blow_coming() -> bool:
	var player = _ctx.get("player") if _ctx != null else null
	if not is_instance_valid(player) or not is_inside_tree():
		return false
	var at := Vector2(player.shown_position().x, player.shown_position().z)
	var to := at + Vector2(player.state.velocity.x, player.state.velocity.z) * AHEAD_S
	for shot in get_tree().get_nodes_in_group("enemy_shot"):
		if not shot.is_queued_for_deletion() and shot.get("returned") != true and _near(shot.get("landing"), at, to, LANDS_M):
			return true
	for node in get_tree().get_nodes_in_group("enemy"):
		if node.has_method("winding_up") and not (node.has_method("is_dead") and node.is_dead()) and node.winding_up() \
				and (_near(node.global_position, at, to, NEAR_M) or _mark_near(node.telegraph(), at, to)):
			return true
	return false


# A blow struck from afar is marked where it lands.
static func _mark_near(mark: Node3D, at: Vector2, to: Vector2) -> bool:
	return mark != null and mark.has_method("threat_at") and _near(mark.threat_at(), at, to, LANDS_M + mark.threat_reach())


static func _near(spot, at: Vector2, to: Vector2, metres: float) -> bool:
	if not spot is Vector3:
		return false
	var flat := Vector2(spot.x, spot.z)
	return flat.distance_to(Geometry2D.get_closest_point_to_segment(flat, at, to)) <= metres


func calm_for(hold: float) -> bool:
	if is_inside_tree() and get_tree().paused:
		return false
	return not fighting() and _combat_quiet >= hold


# Something carries the player (ball_carry.gd): from the way in until RIDE_TAIL after the way out only
# danger speaks. Cards wait and come afterwards, in the order they were asked for.
func riding() -> bool:
	return _carried() or _ride_tail > 0.0


func _carried() -> bool:
	return _carry != null and _carry.quiet()


# A ride, or a big enemy still falling: nothing new comes up and what is up steps down.
func held_back() -> bool:
	if riding():
		return true
	return is_inside_tree() and ScreenCards.falls(get_tree())


func _hush() -> void:
	if _holder == "" or _kept:
		return
	var before := _holder
	_holder = ""
	_lose(before)


func busy() -> bool:
	return fighting() or _taken_up()


# Busy with anything but an exchange of blows.
func _taken_up() -> bool:
	if named_fight() or held_back() or _flow != null and _flow.has_method("plays_out") and _flow.plays_out():
		return true
	for source in _sources:
		if source.is_valid() and source.call():
			return true
	return false


func settled(hold := SETTLE) -> bool:
	if is_inside_tree() and get_tree().paused:
		return false
	return _quiet_for >= hold and not busy() and not win_held()


func request(key: String, first := false) -> void:
	if key == "" or key == _holder or _firsts.has(key):
		return
	if first:
		_waiting.erase(key)
		var at := 0
		while at < _waiting.size() and _firsts.has(_waiting[at]):
			at += 1
		_waiting.insert(at, key)
		_firsts[key] = true
	elif not key in _waiting:
		_waiting.append(key)


func ready(key: String) -> void:
	_asked[key] = _clock


# Waiting costs nothing here: what is up stays, and what is due comes once the ball is down.
func settling() -> bool:
	return _flying >= FLIGHT_S or _hit > 0.0


func _not_now(rank: Rank, spoken := false) -> bool:
	return settling() and rank < Rank.BOSS or only_speech and rank < Rank.LINE and not spoken


# The holder keeps the card until it says otherwise or is done: no rank takes it, and neither does a ride.
func keep(key: String, on: bool) -> void:
	if key == _holder:
		_kept = on


func kept() -> bool:
	return _kept


# Takes the card now: nothing waits for quiet, and only a higher rank holds it off.
func claim(key: String, rank: Rank) -> bool:
	if _kept:
		return key == _holder
	if held_back() or key != _holder and (_not_now(rank) or _holder != "" and rank <= _rank):
		return false
	var before := _holder
	_waiting.erase(key)
	_holder = key
	_rank = rank
	if before != "" and before != key:
		_lose(before)
	return true


# What a pilot tells on the way to the next park (moss_bubble.gd) is the one thing that comes up on a ride. It takes
# the card only when nobody has it, and keeps it until it is read.
func tell(key: String) -> bool:
	if _holder != "" and _holder != key:
		return false
	_waiting.erase(key)
	_holder = key
	_rank = Rank.LINE
	_kept = true
	return true


# The lowest claim: anything else on screen holds it off and may take it away.
func claim_note(key: String) -> bool:
	return claim(key, Rank.NOTE)


# Signs and labels in the world wait with the cards, and behind the boss's trophy.
func signs_wait() -> bool:
	return held_back() or trophy_up()


# The finds' names at the gates make way for this alone: the choice is made while the water carries the ball.
func trophy_up() -> bool:
	return _holder != "" and _rank == Rank.VICTORY


# Whether a claim at this rank would be given the card now. `spoken`: for what somebody says, whatever it gives way to.
func open_to(key: String, rank: Rank, spoken := false) -> bool:
	if _kept:
		return key == _holder
	return not held_back() and (_holder == key or not _not_now(rank, spoken) and (_holder == "" or rank > _rank))


func holds(key: String) -> bool:
	return _holder == key


# Something asked for the screen lately and has not had it.
func card_waiting() -> bool:
	return _waiting.any(func(key): return _clock - float(_asked.get(key, -1000.0)) <= ASK_WINDOW)


func may_show(key: String, hold := SETTLE, rank := Rank.FIND) -> bool:
	_asked[key] = _clock
	if key == _holder:
		return true
	request(key)
	if (_holder != "" and rank <= _rank) or not settled(hold):
		return false
	# Let a line finish without restarting the combat quiet clock.
	var starter := _starter != "" and (key == "find:" + _starter or key == "part:" + _starter)
	if opening_line.is_valid() and opening_line.call(starter):
		return false
	for older in _waiting:
		if older == key:
			break
		if _clock - float(_asked.get(older, -1000.0)) <= ASK_WINDOW:
			return false
	return claim(key, rank)


# Keeps a gift's place among the gifts while none may come yet. It is no asking: talk and notes go on meanwhile.
func stand_in_line(key: String) -> void:
	request(key)
	_in_line[key] = _clock


func _gift_before(key: String) -> bool:
	for older in _waiting:
		if older == key:
			return false
		if _clock - float(_in_line.get(older, -1000.0)) <= ASK_WINDOW:
			return true
	return false


# The same for a small gift's card. `earned`: the player worked for this one, so it does not wait out the rest.
func may_show_gift(key: String, earned := false) -> bool:
	if key != _holder and (view_first or _gift_rest > 0.0 and not earned):
		_asked.erase(key)
		stand_in_line(key)
		return false
	if key != _holder and _gift_rest <= 0.0 and _gift_before(key):
		stand_in_line(key)
		return false
	if not may_show(key, FIND_HOLD):
		return false
	if _gift != key:
		_gift = key
		_gift_up = 0.0
	return true


# Danger first, then the words the player chooses by, then the goal, then hints, then talk. A hint asks here with the
# box it stands in: true while the name of a gate or a rack lies there. It waits, and one that is up steps down.
func gives_way(key: String, box: Rect2) -> bool:
	if not is_inside_tree() or not box.has_area():
		return false
	if not ScreenCards.over_choice(get_tree(), box.grow(CHOICE_ROOM if _aside.has(key) else 0.0)):
		_aside.erase(key)
		return false
	_aside[key] = true
	if key == _holder:
		_hush()
	return true


# Whether the gift's card that is taken down now went before anybody could read it.
func gift_unread(key: String) -> bool:
	return key == _gift and _gift_up < GIFT_READ_S


# Whoever owned the card hears of it. A gift nobody can have read goes back to the front of the line.
func _lose(key: String) -> void:
	var unread := gift_unread(key)
	lost.emit(key)
	if unread:
		give_back(key)
	_gift_gone(key)


func _gift_gone(key: String) -> void:
	if key != "" and key == _gift:
		_gift_rest = GIFT_REST_S
		_gift = ""


func take(key: String, rank := Rank.FIND) -> bool:
	_asked[key] = _clock
	return claim(key, rank)


func done(key: String) -> void:
	_waiting.erase(key)
	_asked.erase(key)
	var _was := _in_line.erase(key)
	_firsts.erase(key)
	if _holder == key:
		_holder = ""
		_gift_gone(key)
		_kept = false


func give_back(key: String) -> void:
	if _holder == key:
		_holder = ""
		_kept = false
	_waiting.erase(key)
	_waiting.insert(0, key)


func waiting() -> Array[String]:
	return _waiting.duplicate()


func showing() -> String:
	return _holder


# Something to look at is up. Small talk and notes are not that.
func card_up() -> bool:
	return _holder != "" and _rank != Rank.NOTE and _rank != Rank.LINE


# A card that gave the slot up but is still fading out of the picture: a new one is not drawn over it.
func leaving(key: String, on: bool) -> void:
	if on:
		_leaving[key] = LEAVE_MAX_S
	else:
		_leaving.erase(key)


func clearing(key: String) -> bool:
	return _leaving.keys().any(func(other): return other != key)


func drop_all() -> void:
	only_speech = false
	view_first = false
	_starter = ""
	_waiting.clear()
	_asked.clear()
	_in_line.clear()
	_firsts.clear()
	_ride_tail = 0.0
	_flying = 0.0
	_hit = 0.0
	_gift = ""
	_gift_rest = 0.0
	_holder = ""
	_leaving.clear()
	_aside.clear()
	_win_left = 0.0
	_kept = false


var _busy_accum := 0.0


func _process(delta: float) -> void:
	var tree := get_tree() if is_inside_tree() else null
	var root := tree.root if tree != null else null
	var horde_on := root != null and bool(root.get_meta("horde_active", false))
	if horde_on and delta > 0.0:
		_busy_accum += delta
		if _busy_accum < 0.048:
			return
		delta = _busy_accum
		_busy_accum = 0.0
	else:
		_busy_accum = 0.0
	step(delta)


func step(delta: float) -> void:
	_clock += delta
	for key in _leaving.keys():
		_leaving[key] -= delta / maxf(Engine.time_scale, 0.001)
		if _leaving[key] <= 0.0:
			_leaving.erase(key)
	if not (is_inside_tree() and get_tree().paused):
		_win_left = maxf(0.0, _win_left - delta)
	_ride_tail = RIDE_TAIL if _carried() else maxf(0.0, _ride_tail - delta)
	_hit = maxf(0.0, _hit - delta)
	var player = _ctx.get("player") if _ctx != null else null
	# Only a run has a ball in flight: one left mid-air behind the menus is not.
	var thrown: bool = _flow != null and _flow.has_method("in_play") and _flow.in_play() and is_instance_valid(player) \
		and not player.state.grounded and player.state.velocity.length() >= FLIGHT_MPS
	_flying = _flying + delta if thrown else 0.0
	_blows_for = maxf(0.0, _blows_for - delta)
	var tree := get_tree() if is_inside_tree() else null
	var warned := WhyCallout.threat_live(tree)
	if tree == null or not tree.paused:
		_gift_rest = maxf(0.0, _gift_rest - delta)
		_gift_up += delta
	if held_back() or warned and _gift != "" and _holder == _gift:
		_hush()
	if _taken_up() or warned:
		_quiet_for = 0.0
	else:
		_quiet_for += delta
	if named_fight():
		_combat_quiet = 0.0
	else:
		_combat_quiet += delta
	if _blow_coming():
		_blow()
