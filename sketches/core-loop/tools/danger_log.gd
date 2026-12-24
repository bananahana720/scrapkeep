extends RefCounted

# What could have hurt the ball in a recorded run, for arc_log.gd:
#   "hit"    one blow: which attack, what it was to cost, what health and armour lost
#   "mark"   one marked attack: where it lay, where the ball was at the strike, how it ended
#   "heal"   one healing that was not the slow mend, with its cause
# and, added to each second's row, the slow mend and the armour that came back.
# It only listens and reads. Nothing here may change the run.

const Telegraph := preload("res://src/combat/telegraph.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const MarkRows := preload("res://src/combat/mark_rows.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const Shape := preload("res://tools/mark_shape.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")

# A blow this long after a mark struck can still be that mark's.
const BLOW_AFTER_S := 0.25
# A mark that never goes away is closed this long after its strike.
const LINGER_S := 6.0
const TOUCH_M := 0.5
# A machine fell to automatic fire alone when nothing the player did had hit it this long before.
const ALONE_S := 4.0
const STRIKE_M := 40.0
# The damage ledger's sources. Anything else it files is a part firing by itself.
const HOW := {"ram_or_contact": "ball", "drop_or_slam": "ball", "weapon": "shot", "special": "special or hook",
	"debris": "set off"}

var _game
var _write: Callable
var _place: Callable
var _now := 0.0
var _marks: Array[Dictionary] = []
var _enemy_facts := {}
var _mended := 0.0
var _strikes := 0
var _armour := {}
var _kills := {}
var _rolling := 0
var _ticks := 0
var _strikes: Object
var _struck_by := {}
var _fallen: Array[Dictionary] = []


func setup(game, write: Callable, place: Callable) -> void:
	_game = game
	_write = write
	_place = place
	game.get_tree().node_added.connect(_on_node_added)
	for node in game.get_tree().get_nodes_in_group("enemy"):
		_on_node_added(node)
	game.events.player_blow.connect(_on_blow)
	game.events.player_died.connect(func(): _row("died", {}))
	game.events.enemy_killed.connect(func(kind: String, _at: Vector3, _scrap: int): _kills[kind] = int(_kills.get(kind, 0)) + 1)
	game.events.mark_laid.connect(_on_mark_laid)
	game.events.mark_struck.connect(_on_mark_struck)
	game.run.healed.connect(_on_healed)
	game.run.armour_gained.connect(_on_armour)
	game.run.blow_spared.connect(_on_spared)
	game.ctx.spawner.delivered.connect(_on_delivered)


func step(now: float) -> void:
	_now = now
	var player = _game.player
	if player == null or _game.run == null:
		return
	_ticks += 1
	if player.speed_tier() >= SpeedTier.CRUISE or not _game.run.regen_needs_roll():
		_rolling += 1
	for mark in _marks.duplicate():
		_step_mark(mark)
	_watch_charges()
	_count_fallen()


# The carried charge of a storm park, from whenever its field exists.
func _watch_charges() -> void:
	if _game.get("world") == null:
		return
	var field = _game.world.strike_field()
	if not is_instance_valid(field) or field.carry == null or field.carry == _strikes:
		return
	_strikes = field.carry
	field.carry.turned.connect(func(what: String, left: float): _row("charge", {"what": what, "left": snappedf(left, 0.01)}))


# What the second that just ended healed, mended and could have mended.
func second() -> Dictionary:
	var run = _game.run
	var out := {"strikes": _strikes, "mend": snappedf(run.mend_rate(_game.flow.big_fight_on()), 0.01), "wait": snappedf(run.mend_delay(), 0.01),
		"roll": snappedf(float(_rolling) / maxi(1, _ticks), 0.01)}
	if _mended > 0.0:
		out["mended"] = snappedf(_mended, 0.01)
	if not _armour.is_empty():
		var back := {}
		for cause in _armour:
			back[cause] = snappedf(_armour[cause], 0.01)
		out["armour_back"] = back
	if _game.hud != null and run.armor_mode:
		out["gauge"] = snappedf(_game.hud.armour_share(), 0.01)
	if not _kills.is_empty():
		out["kills_by"] = _kills.duplicate()
	_strikes = 0
	_mended = 0.0
	_armour.clear()
	_kills.clear()
	_rolling = 0
	_ticks = 0
	return out


func close() -> void:
	_count_fallen()
	for mark in _marks.duplicate():
		_finish(mark)
	_game.get_tree().node_added.disconnect(_on_node_added)


func _row(kind: String, row: Dictionary) -> void:
	var out := {"t": snappedf(_now, 0.01), "row": kind, "stage": _game.run.stage, "place": _place.call(),
		"fight": _game.flow.big_fight_on()}
	out.merge(row)
	_write.call(out)


func _on_node_added(node: Node) -> void:
	if node is EnemyBase and not node.attack_phase.is_connected(_on_attack_phase):
		node.attack_phase.connect(_on_attack_phase)
		node.died.connect(_on_machine_died.bind(node))
	elif node.get_script() == Telegraph or node.get_script() == Hazard:
		var mark := {"node": node, "born": _now}
		_marks.append(mark)
		node.went_live.connect(_on_went_live.bind(node))


func _on_delivered(enemy: Node3D, source: String) -> void:
	var seen: Dictionary = _struck_by.get_or_add(enemy.get_instance_id(), {})
	seen[HOW.get(source, "automatic")] = _now


# The blow that killed it is filed after this, so it is judged on the next step.
func _on_machine_died(_at: Vector3, scrap: int, node: Node) -> void:
	if node.kind != "warden" and node.kind != "vault":
		_fallen.append({"id": node.get_instance_id(), "kind": node.kind, "scrap": scrap, "last": String(node.last_damage_source),
			"t": _now})


func _count_fallen() -> void:
	for fell in _fallen:
		_row("fell", {"by": fell.kind, "how": _how(fell), "scrap": fell.scrap})
		_struck_by.erase(fell.id)
	_fallen.clear()


# The player's own doing comes first; automatic fire counts only when it is alone.
func _how(fell: Dictionary) -> String:
	var seen: Dictionary = _struck_by.get(fell.id, {})
	for how in ["ball", "shot", "special or hook", "set off"]:
		if fell.t - float(seen.get(how, -INF)) <= ALONE_S:
			return how
	if fell.last == "air_ram":
		return "ball"
	if fell.last != "" and fell.last != "spark":
		return "set off"
	if fell.last == "spark" or fell.t - float(seen.get("automatic", -INF)) <= ALONE_S:
		return "automatic alone"
	return "nothing recorded"


func _count_strike(at: Vector3) -> void:
	if at != Vector3.INF and at.distance_to(_game.player.ball_position()) < STRIKE_M:
		_strikes += 1


# An enemy says which of its rows a Telegraph it just laid belongs to.
func _on_attack_phase(facts: Dictionary) -> void:
	if facts.get("phase", "") == "strike":
		_count_strike(facts.get("at", Vector3.INF))
	var geometry: Dictionary = facts.get("geometry", {})
	if geometry.is_empty():
		return
	for i in range(_marks.size() - 1, -1, -1):
		var mark: Dictionary = _marks[i]
		if mark.has("node") and not mark.has("facts") and is_instance_valid(mark.node) and mark.node is Telegraph \
				and (mark.node.center as Vector3).distance_squared_to(geometry["centre"]) < 0.01:
			mark["facts"] = facts
			return


func _on_mark_laid(id: String, data: Dictionary) -> void:
	var mark := {"id": id, "born": _now, "warn": float(data.get("warn", 0.0))}
	if data.has("at"):
		if data.has("r"):
			mark["shape"] = Shape.disc(data["at"], float(data["r"]))
		else:
			var half := float(data["length"]) * 0.5
			mark["shape"] = Shape.lane(data["at"], data["heading"], half, half, float(data["width"]) * 0.5)
	_marks.append(mark)
	_open(mark)


func _on_mark_struck(id: String) -> void:
	if is_instance_valid(_game.flow.warden):
		_count_strike(_game.flow.warden.global_position)
	for mark in _marks:
		if not mark.has("node") and mark.id == id and not mark.has("struck"):
			_strike(mark)
			return


func _on_went_live(node: Node) -> void:
	for mark in _marks:
		if mark.get("node") != node:
			continue
		if not mark.has("v0"):
			_open(mark)
		if not mark.has("struck"):
			_strike(mark)
		return


# The first look at a mark: its name, its shape and the ball as it was.
func _open(mark: Dictionary) -> void:
	var player = _game.player
	var ball: Vector3 = player.ball_position()
	var velocity: Vector3 = player.planar_velocity()
	if mark.has("node"):
		var node = mark.node
		if not node.is_hostile():
			_marks.erase(mark)
			return
		mark["shape"] = node.descriptor()
		if node is Hazard:
			mark["id"] = MarkRows.base_id(node.attack_id)
			mark["by"] = _boss_kind()
		else:
			mark["id"] = node.attack_id
			mark["by"] = "warden" if String(MarkRows.row(node.attack_id).get("fight", "")).ends_with("Warden") else ""
			if mark.has("facts"):
				mark["by"] = mark.facts.owner
				if mark.id == "":
					mark["id"] = mark.facts.row
			if mark.by == "":
				mark["by"] = _enemy_near(node.center)
			if mark.id == "":
				var tag: String = node.mechanic_tag if node.mechanic_tag != "" else "mark"
				mark["id"] = "%s %s" % [mark.by if mark.by != "" else "unnamed", tag]
			if node.aerial:
				mark["id"] += " (air)"
	mark["v0"] = velocity.length()
	mark["t0"] = _now
	if mark.has("shape"):
		mark["lay"] = Shape.edge(mark.shape, ball)
		mark["was_in"] = mark.lay <= 0.0


func _step_mark(mark: Dictionary) -> void:
	if mark.has("node"):
		if not is_instance_valid(mark.node):
			_finish(mark)
			return
		if not mark.has("v0"):
			_open(mark)
			if not _marks.has(mark):
				return
		mark["shape"] = mark.node.descriptor()
	_watch_mark(mark)
	var ball: Vector3 = _game.player.ball_position()
	if not mark.has("struck"):
		if mark.has("shape") and Shape.edge(mark.shape, ball) <= 0.0:
			mark["was_in"] = true
		# A mark nobody ever strikes, as when its fight ends under it.
		if _now - mark.born > 20.0:
			_finish(mark)
		return
	var live: bool = mark.has("node") and (mark.node.is_live() if mark.node is Hazard else true)
	if live:
		_meet(mark)
	if _now - mark.struck > (LINGER_S if live else BLOW_AFTER_S):
		_finish(mark)


# How long this mark has been in the picture so far: in the camera's view with nothing solid before it.
func _watch_mark(mark: Dictionary) -> void:
	var since: float = _now - float(mark.get("looked", mark.born))
	mark["looked"] = _now
	mark["seen"] = float(mark.get("seen", 0.0)) + (since if mark.has("shape") and _in_picture(mark.shape) else 0.0)


func _in_picture(shape: Dictionary) -> bool:
	var view: Camera3D = _game.get_viewport().get_camera_3d()
	if view == null:
		return false
	var centre: Vector3 = shape["centre"]
	var points := [Shape.middle(shape)]
	if String(shape["form"]) == "lane":
		points.append_array([centre, centre + (shape["dir"] as Vector3) * float(shape["length"])])
	else:
		var reach := float(shape["r_out"])
		points.append_array([centre + Vector3.RIGHT * reach, centre + Vector3.LEFT * reach, centre + Vector3.FORWARD * reach,
			centre + Vector3.BACK * reach])
	var space := view.get_world_3d().direct_space_state
	for point: Vector3 in points:
		var at := point + Vector3.UP * 0.5
		if view.is_position_in_frustum(at) and space.intersect_ray(PhysicsRayQueryParameters3D.create(view.global_position, at,
				ChaseCamera.WORLD_BIT | ChaseCamera.CAMERA_BODY_BIT)).is_empty():
			return true
	return false


func _strike(mark: Dictionary) -> void:
	var player = _game.player
	var ball: Vector3 = player.ball_position()
	mark["struck"] = _now
	var at := {"t": snappedf(_now, 0.01), "ball": _spot(ball), "speed": snappedf(player.planar_velocity().length(), 0.1)}
	if mark.has("node") and is_instance_valid(mark.node):
		mark["shape"] = mark.node.descriptor()
	if mark.has("shape"):
		var edge := Shape.edge(mark.shape, ball)
		var side := "on"
		if edge > 0.0:
			var velocity: Vector3 = player.planar_velocity()
			var heading := velocity.normalized() if velocity.length() > 1.0 else Vector3.ZERO
			var to := Shape.nearest(mark.shape, ball) - ball
			var along := Vector3(to.x, 0.0, to.z).dot(heading)
			side = "behind" if along < -0.7 * edge else ("ahead" if along > 0.7 * edge else "beside")
		at["edge"] = snappedf(edge, 0.1)
		at["side"] = side
	mark["at"] = at
	_meet(mark)


# Whether the ball is in a striking mark right now, and if not held, what held it off.
func _meet(mark: Dictionary) -> void:
	if not mark.has("shape"):
		return
	var player = _game.player
	var ball: Vector3 = player.ball_position()
	if Shape.edge(mark.shape, ball) > 0.0:
		return
	mark["was_in"] = true
	mark["met"] = true
	if not player.state.grounded:
		mark["airborne"] = true
	if player.state.carving:
		mark["rode"] = true
	if mark.has("node") and is_instance_valid(mark.node) and mark.node.contains(ball):
		mark["covered"] = true


func _finish(mark: Dictionary) -> void:
	_marks.erase(mark)
	if not mark.has("v0"):
		return
	var id := String(mark.id)
	var row := MarkRows.row(id)
	var out := {"attack": _name(id), "id": id, "by": mark.get("by", ""), "aim": row.get("aim", ""), "boss": _is_boss(id, mark.get("by", "")),
		"t0": snappedf(mark.t0, 0.01), "v0": snappedf(mark.v0, 0.1), "outcome": _outcome(mark)}
	if mark.has("shape"):
		out["mark"] = _spot(Shape.middle(mark.shape))
		out["lay"] = snappedf(mark.lay, 0.1)
	if mark.has("at"):
		out["strike"] = mark.at
	_row("mark", out)


func _outcome(mark: Dictionary) -> String:
	if mark.has("landed"):
		return "landed"
	if not mark.has("struck"):
		return "never struck"
	if mark.has("spared"):
		return mark.spared
	if not mark.has("shape"):
		return "missed"
	if not mark.has("met"):
		return "left the mark" if mark.get("was_in", false) else "out of reach"
	if mark.has("node") and not mark.has("covered"):
		return "over or under it"
	if mark.has("airborne"):
		return "jumped"
	if mark.has("rode"):
		return "rode it"
	return "inside, no blow"


# The striking mark a blow from `source` most likely came from.
func _striker(source: String, named: String) -> Dictionary:
	var ball: Vector3 = _game.player.ball_position()
	var best := {}
	var score := -INF
	for mark in _marks:
		if not mark.has("struck") or not mark.has("id"):
			continue
		var fresh: bool = _now - mark.struck <= BLOW_AFTER_S
		var live: bool = mark.has("node") and is_instance_valid(mark.node) and (not mark.node is Hazard or mark.node.is_live())
		if not fresh and not live:
			continue
		var edge: float = Shape.edge(mark.shape, ball) if mark.has("shape") else 0.0
		if edge > Tuning.RADIUS + TOUCH_M:
			continue
		var same: bool = named == mark.id or mark.get("by", "") == source or source.begins_with(String(mark.id)) \
				or String(mark.id).begins_with(_boss_source(source))
		if named != "" and named != mark.id:
			continue
		if not same and mark.get("by", "") != "":
			continue
		var here: float = (100.0 if same else 0.0) + mark.struck - maxf(0.0, edge)
		if here > score:
			score = here
			best = mark
	return best


func _on_blow(blow: Dictionary) -> void:
	var player = _game.player
	var source := String(blow.source)
	var named := _blow_name(source)
	var mark := _striker(source, named)
	var id := _blow_id(source, String(blow.get("attack", "")), named, mark)
	if not mark.is_empty():
		mark["landed"] = true
	var from: Vector3 = blow.get("from", Vector3.INF)
	var ball: Vector3 = player.ball_position()
	var row := {"attack": _name(id), "id": id, "by": source, "boss": _is_boss(id, source),
		"planned": snappedf(blow.get("planned", blow.amount), 0.01), "hot": float(blow.get("factor", 1.0)) > 1.0,
		"scaled": snappedf(float(blow.get("planned", blow.amount)) * float(blow.get("factor", 1.0)), 0.01), "lost": snappedf(blow.get("hull", 0.0), 0.01),
		"armoured": snappedf(blow.get("armoured", 0.0), 0.01), "speed": snappedf(player.planar_velocity().length(), 0.1),
		"at": _spot(ball), "hp": snappedf(_game.run.hp, 0.1), "max": snappedf(_game.run.max_hp, 0.1),
		"big": blow.get("marked", false), "in_mark": not mark.is_empty()}
	if from != Vector3.INF:
		row["dist"] = snappedf(Vector2(ball.x - from.x, ball.z - from.z).length(), 0.1)
	if mark.has("t0"):
		row["seen"] = snappedf(mark.get("seen", 0.0), 0.01)
		row["warned"] = snappedf(_now - float(mark.t0), 0.01)
	_row("hit", row)


func _blow_id(source: String, attack: String, named: String, mark: Dictionary) -> String:
	var id: String = mark.get("id", named)
	if id == "":
		return source if attack == "" else "%s %s" % [source, attack]
	return id


# A blow that found the ball and cost nothing. One that slid off at speed is not a miss.
func _on_spared(source: String, why: String, attack: String) -> void:
	var named := _blow_name(source)
	var mark := _striker(source, named)
	var id := _blow_id(source, attack, named, mark)
	if not mark.is_empty() and not mark.has("landed"):
		mark["spared"] = "glanced" if why == "speed" else why
	_row("spared", {"by": source, "why": why, "attack": _name(id), "id": id, "boss": _is_boss(id, source),
		"speed": snappedf(_game.player.planar_velocity().length(), 0.1)})


func _on_healed(offered: float, gained: float, cause: String) -> void:
	if cause == "time":
		_mended += gained
	elif offered > 0.0:
		_row("heal", {"cause": cause, "offered": snappedf(offered, 0.01), "gained": snappedf(gained, 0.01),
			"hp": snappedf(_game.run.hp, 0.1)})


func _on_armour(health: float, cause: String) -> void:
	_armour[cause] = float(_armour.get(cause, 0.0)) + health


# The name a Warden's driver puts on a blow that draws no mark.
func _blow_name(source: String) -> String:
	var warden = _game.flow.warden
	if source == "warden" and is_instance_valid(warden):
		return String(warden.blow_name)
	return ""


func _boss_source(source: String) -> String:
	return {"crane": "crane", "brindle_slag": "slag_ring", "brindle_charge": "charge"}.get(source, source)


func _boss_kind() -> String:
	return String(_place.call()) if _game.flow.state_name() == "boss" else ""


func _is_boss(id: String, by: String) -> bool:
	var row := MarkRows.row(id)
	if not row.is_empty():
		return true
	return by == "warden" or by == "warden_counter" or id.begins_with("mind_") or (id.length() == 3 and (id[0] == "W" or id[0] == "B"))


func _name(id: String) -> String:
	var row := MarkRows.row(id)
	if not row.is_empty():
		return row.name
	if EventKinds.ATTACK_ROWS.has(id):
		return EventKinds.ATTACK_ROWS[id].label
	return id.replace("_", " ")


func _enemy_near(at: Vector3) -> String:
	var best := 3.0
	var kind := ""
	for enemy in _game.get_tree().get_nodes_in_group("enemy"):
		if enemy is EnemyBase and enemy.is_inside_tree():
			var d := Vector2(enemy.global_position.x - at.x, enemy.global_position.z - at.z).length()
			if d < best:
				best = d
				kind = enemy.kind
	return kind


func _spot(at: Vector3) -> Array:
	return [snappedf(at.x, 0.1), snappedf(at.y, 0.1), snappedf(at.z, 0.1)]
