extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const WordBudget := preload("res://src/core/word_budget.gd")


const DEFAULT_LIMIT := 4
const DEFAULT_RAIL_MIN_S := 3.0
const SHORT_FLASH_MIN_S := 0.25
const SHORT_FLASH_MAX_S := 1.5
const KIND_TIMER := "timer"
const KIND_COUNT := "count"
const EPSILON := 0.000001
const DEFAULT_TONE := Palette.SAND
const DEFAULT_SHAPE := "diamond"
const SHAPE_CYCLE := ["diamond", "hex", "triangle", "ring"]
const ICON_SHAPES := {
	"el_arc": "spark",
	"el_frost": "hex",
	"el_heat": "triangle",
	"cat_damage": "diamond",
	"cat_defense": "shield",
	"cat_mobility": "chevron",
	"cat_charge": "ring",
	"cat_utility": "square",
}

static var default_rail_min_s := DEFAULT_RAIL_MIN_S

signal buff_changed
signal buff_expired(id: String)

var _entries := {}
var _flashes: Array[Dictionary] = []
var _seq := 0
var _events: Node = null
var step_gen: int = 0


static func reset_for_tests() -> void:
	default_rail_min_s = DEFAULT_RAIL_MIN_S


func bind_events(events: Node) -> void:
	if _events == events:
		return
	if _events != null and is_instance_valid(_events):
		_disconnect_if(_events, "run_started", _on_run_started)
		_disconnect_if(_events, "stage_entered", _on_stage_entered)
		_disconnect_if(_events, "stage_content_cleared", _on_stage_content_cleared)
		_disconnect_if(_events, "player_died", _on_player_died)
		_disconnect_if(_events, "run_ended", _on_run_ended)
	_events = events
	if _events != null and is_instance_valid(_events):
		_connect_if(_events, "run_started", _on_run_started)
		_connect_if(_events, "stage_entered", _on_stage_entered)
		_connect_if(_events, "stage_content_cleared", _on_stage_content_cleared)
		_connect_if(_events, "player_died", _on_player_died)
		_connect_if(_events, "run_ended", _on_run_ended)


func post(id: String, spec: Dictionary) -> void:
	if id.strip_edges().is_empty():
		return
	var existing: Dictionary = _entries.get(id, {})
	var duration_s := maxf(0.0, float(spec.get("duration_s", existing.get("duration_s", 0.0))))
	var raw_kind := String(spec.get("kind", existing.get("kind", "")))
	var kind := raw_kind if (raw_kind == KIND_TIMER or raw_kind == KIND_COUNT) else (KIND_TIMER if duration_s > 0.0 else KIND_COUNT)
	if kind == KIND_TIMER and duration_s <= EPSILON:
		if not existing.is_empty():
			var before := _visible_snapshot()
			if _entries.erase(id) and _visible_snapshot() != before:
				buff_changed.emit()
		return
	var max_stacks := maxi(0, int(spec.get("max_stacks", existing.get("max_stacks", 0))))
	var default_stacks := 1 if kind == KIND_COUNT else 0
	var stacks := maxi(0, int(spec.get("stacks", existing.get("stacks", default_stacks))))
	if max_stacks > 0:
		stacks = mini(stacks, max_stacks)
	if kind == KIND_COUNT and stacks <= 0:
		if not existing.is_empty():
			var before := _visible_snapshot()
			if _entries.erase(id) and _visible_snapshot() != before:
				buff_changed.emit()
		return
	var left_s := 0.0
	if duration_s > EPSILON:
		left_s = clampf(float(spec.get("left_s", duration_s)), 0.0, duration_s)
		if left_s <= EPSILON:
			if not existing.is_empty():
				var before := _visible_snapshot()
				if _entries.erase(id) and _visible_snapshot() != before:
					buff_changed.emit()
			return
	var icon := String(spec.get("icon", existing.get("icon", "")))
	var raw_tone = spec.get("tone", existing.get("tone", DEFAULT_TONE))
	var tone: Color = raw_tone if raw_tone is Color else DEFAULT_TONE
	var shape := String(spec.get("shape", existing.get("shape", _shape_for(icon, id))))
	var flash := bool(spec.get("flash", false))
	var default_min := minf(SHORT_FLASH_MIN_S, duration_s) if flash and duration_s > EPSILON else default_rail_min_s
	var rail_min_s := maxf(0.0, float(spec.get("rail_min_s", existing.get("rail_min_s", default_min))))
	var order: int = int(existing.get("order", 0))
	if existing.is_empty():
		_seq += 1
		order = _seq
	var label := String(spec.get("label", existing.get("label", "")))
	var same_slot: bool = (
		not existing.is_empty()
		and String(existing.get("icon", "")) == icon
		and existing.get("tone") == tone
		and String(existing.get("shape", "")) == shape
		and String(existing.get("label", "")) == label
		and String(existing.get("kind", "")) == kind
		and int(existing.get("stacks", 0)) == stacks
		and int(existing.get("max_stacks", 0)) == max_stacks
		and is_equal_approx(float(existing.get("rail_min_s", 0.0)), rail_min_s)
		and bool(existing.get("flash", false)) == flash
		and is_equal_approx(float(existing.get("duration_s", 0.0)), duration_s)
		and is_equal_approx(float(existing.get("left_s", 0.0)), left_s)
	)
	var entry := {
		"id": id,
		"icon": icon,
		"tone": tone,
		"shape": shape,
		"label": label,
		"kind": kind,
		"left_s": left_s,
		"duration_s": duration_s,
		"stacks": stacks,
		"max_stacks": max_stacks,
		"rail_min_s": rail_min_s,
		"flash": flash,
		"order": order,
	}
	if same_slot and _is_rail_visible(entry) == _is_rail_visible(existing):
		_entries[id] = entry
		if kind == KIND_TIMER and duration_s > EPSILON and (flash or duration_s < DEFAULT_RAIL_MIN_S):
			var flash_life := clampf(duration_s, SHORT_FLASH_MIN_S, SHORT_FLASH_MAX_S)
			_record_flash({
				"id": id,
				"icon": icon,
				"tone": tone,
				"shape": shape,
				"label": String(spec.get("label", "")),
				"left_s": flash_life,
				"duration_s": flash_life,
				"frac": 1.0,
				"font_px": maxi(WordBudget.CAPTION_MIN_PX, int(spec.get("font_px", WordBudget.CAPTION_MIN_PX))),
			})
		return
	var before := _visible_snapshot()
	var becomes_visible := _is_rail_visible(entry) and (existing.is_empty() or not _is_rail_visible(existing))
	if becomes_visible:
		_evict_if_full(id, DEFAULT_LIMIT)
	_entries[id] = entry
	if kind == KIND_TIMER and duration_s > EPSILON and (flash or duration_s < DEFAULT_RAIL_MIN_S):
		var flash_life := clampf(duration_s, SHORT_FLASH_MIN_S, SHORT_FLASH_MAX_S)
		_record_flash({
			"id": id,
			"icon": icon,
			"tone": tone,
			"shape": shape,
			"label": String(spec.get("label", "")),
			"left_s": flash_life,
			"duration_s": flash_life,
			"frac": 1.0,
			"font_px": maxi(WordBudget.CAPTION_MIN_PX, int(spec.get("font_px", WordBudget.CAPTION_MIN_PX))),
		})
	if _visible_snapshot() != before:
		buff_changed.emit()


func post_short_flash(id: String, icon := "", tone := DEFAULT_TONE, duration_s := 1.2, shape := "", label := "", pin_to_rail := true) -> void:
	var life := maxf(SHORT_FLASH_MIN_S, duration_s)
	var existing = _entries.get(id)
	if existing != null:
		var cur := existing as Dictionary
		if cur.get("kind") == KIND_TIMER and bool(cur.get("flash", false)):
			var same_shape := shape if shape != "" else _shape_for(icon, id)
			if cur.get("icon") == icon and cur.get("tone") == tone and cur.get("shape") == same_shape \
					and cur.get("label") == label and (not pin_to_rail or cur.has("rail_min_s")):
				cur["duration_s"] = life
				cur["left_s"] = life
				if pin_to_rail:
					cur["rail_min_s"] = maxf(float(cur.get("rail_min_s", 0.0)), SHORT_FLASH_MIN_S)
				var flash_life := clampf(life, SHORT_FLASH_MIN_S, SHORT_FLASH_MAX_S)
				for i in _flashes.size():
					if String(_flashes[i]["id"]) == id:
						_flashes[i]["left_s"] = flash_life
						_flashes[i]["duration_s"] = flash_life
						_flashes[i]["frac"] = 1.0
						return
				_flashes.append({
					"id": id,
					"icon": icon,
					"tone": tone,
					"shape": same_shape,
					"label": label,
					"left_s": flash_life,
					"duration_s": flash_life,
					"frac": 1.0,
					"font_px": WordBudget.CAPTION_MIN_PX,
				})
				return
	var spec := {
		"id": id,
		"icon": icon,
		"tone": tone,
		"shape": shape if shape != "" else _shape_for(icon, id),
		"kind": KIND_TIMER,
		"duration_s": life,
		"left_s": life,
		"flash": true,
		"label": label,
	}
	if pin_to_rail:
		spec["rail_min_s"] = SHORT_FLASH_MIN_S
	post(id, spec)


func short_flashes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f in _flashes:
		var row := f.duplicate()
		row["kind"] = KIND_TIMER
		row["rail_min_s"] = SHORT_FLASH_MIN_S
		row["short_flash"] = true
		out.append(row)
	return out


func clear_id(id: String) -> void:
	if not _entries.has(id):
		return
	step_gen += 1
	var before := _visible_snapshot()
	_entries.erase(id)
	if _visible_snapshot() != before:
		buff_changed.emit()


func clear() -> void:
	step_gen += 1
	if _entries.is_empty() and _flashes.is_empty():
		return
	var before := _visible_snapshot()
	_entries.clear()
	_flashes.clear()
	_seq = 0
	if _visible_snapshot() != before:
		buff_changed.emit()


func step(delta: float) -> void:
	if delta <= 0.0:
		return
	step_gen += 1
	if not _flashes.is_empty():
		var kept: Array[Dictionary] = []
		for f in _flashes:
			f["left_s"] = maxf(0.0, float(f["left_s"]) - delta)
			var dur := maxf(EPSILON, float(f["duration_s"]))
			f["frac"] = clampf(float(f["left_s"]) / dur, 0.0, 1.0)
			if float(f["left_s"]) > EPSILON:
				kept.append(f)
		_flashes = kept
	if _entries.is_empty():
		return
	var any_expired := false
	var expired: Array[Dictionary] = []
	for id in _entries:
		var e: Dictionary = _entries[id]
		if float(e["duration_s"]) <= EPSILON:
			continue
		e["left_s"] = maxf(0.0, float(e["left_s"]) - delta)
		if float(e["left_s"]) <= EPSILON:
			expired.append(e)
			any_expired = true
	if any_expired:
		var before := _visible_structural_snapshot()
		expired.sort_custom(_sort_oldest_first)
		for e in expired:
			_entries.erase(e["id"])
		for e in expired:
			buff_expired.emit(String(e["id"]))
		if _visible_structural_snapshot() != before:
			buff_changed.emit()


func active_rows(limit := DEFAULT_LIMIT) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if limit <= 0 or _entries.is_empty():
		return out
	var visible: Array[Dictionary] = []
	for id in _entries:
		var e: Dictionary = _entries[id]
		if _is_rail_visible(e):
			visible.append(e)
	while visible.size() > limit:
		var victim_idx := _shortest_remaining_index(visible)
		visible.remove_at(victim_idx)
	visible.sort_custom(_sort_oldest_first)
	for e in visible:
		out.append(_to_row(e))
	return out


func _is_rail_visible(e: Dictionary) -> bool:
	var duration_s := float(e["duration_s"])
	if String(e["kind"]) == KIND_COUNT and duration_s <= EPSILON:
		return int(e["stacks"]) > 0
	return duration_s >= float(e["rail_min_s"]) and float(e["left_s"]) > EPSILON


func _evict_if_full(incoming_id: String, cap: int) -> void:
	if cap <= 0:
		return
	var visible: Array[Dictionary] = []
	for id in _entries:
		if id == incoming_id:
			continue
		var e: Dictionary = _entries[id]
		if _is_rail_visible(e):
			visible.append(e)
	while visible.size() >= cap:
		var victim_idx := _shortest_remaining_index(visible)
		var victim: Dictionary = visible[victim_idx]
		_entries.erase(victim["id"])
		visible.remove_at(victim_idx)
		step_gen += 1


func _shortest_remaining_index(list: Array[Dictionary]) -> int:
	var best := 0
	for i in range(1, list.size()):
		if _evict_before(list[i], list[best]):
			best = i
	return best


static func _evict_before(a: Dictionary, b: Dictionary) -> bool:
	var a_left := float(a["left_s"]) if float(a["duration_s"]) > EPSILON else INF
	var b_left := float(b["left_s"]) if float(b["duration_s"]) > EPSILON else INF
	if not is_equal_approx(a_left, b_left):
		return a_left < b_left
	if int(a["order"]) != int(b["order"]):
		return int(a["order"]) < int(b["order"])
	return String(a["id"]) < String(b["id"])


static func _sort_oldest_first(a: Dictionary, b: Dictionary) -> bool:
	if int(a["order"]) != int(b["order"]):
		return int(a["order"]) < int(b["order"])
	return String(a["id"]) < String(b["id"])


static func _to_row(e: Dictionary) -> Dictionary:
	var duration_s := float(e["duration_s"])
	var left_s := float(e["left_s"])
	var stacks := int(e["stacks"])
	var max_stacks := int(e["max_stacks"])
	var kind := String(e["kind"])
	var frac := 1.0
	if duration_s > EPSILON:
		frac = clampf(left_s / duration_s, 0.0, 1.0)
	elif max_stacks > 0:
		frac = clampf(float(stacks) / float(max_stacks), 0.0, 1.0)
	return {
		"id": String(e["id"]),
		"icon": String(e["icon"]),
		"tone": e["tone"] as Color,
		"shape": String(e.get("shape", _shape_for(String(e["icon"]), String(e["id"])))),
		"kind": kind,
		"left_s": left_s,
		"duration_s": duration_s,
		"frac": frac,
		"stacks": stacks,
		"max_stacks": max_stacks,
		"rail_min_s": float(e.get("rail_min_s", DEFAULT_RAIL_MIN_S)),
		"short_flash": bool(e.get("flash", false)) or float(e.get("rail_min_s", DEFAULT_RAIL_MIN_S)) < DEFAULT_RAIL_MIN_S,
		"show_digit": kind == KIND_COUNT or stacks > 1,
	}


func _record_flash(entry: Dictionary) -> void:
	var id := String(entry["id"])
	for i in _flashes.size():
		if String(_flashes[i]["id"]) == id:
			_flashes[i] = entry
			return
	_flashes.append(entry)


static func _shape_for(icon: String, id: String) -> String:
	if ICON_SHAPES.has(icon):
		return String(ICON_SHAPES[icon])
	if id == "":
		return DEFAULT_SHAPE
	var idx := absi(id.hash()) % SHAPE_CYCLE.size()
	return SHAPE_CYCLE[idx]


func _visible_snapshot() -> Array[Dictionary]:
	return active_rows(DEFAULT_LIMIT)


func _visible_structural_snapshot() -> Array:
	var out: Array = []
	for row in active_rows(DEFAULT_LIMIT):
		out.append([row["id"], row["kind"], row["stacks"], row["duration_s"], row["short_flash"]])
	return out


func _connect_if(obj: Node, sig: String, fn: Callable) -> void:
	if obj.has_signal(sig) and not obj.is_connected(sig, fn):
		obj.connect(sig, fn)


func _disconnect_if(obj: Node, sig: String, fn: Callable) -> void:
	if obj.has_signal(sig) and obj.is_connected(sig, fn):
		obj.disconnect(sig, fn)


func _on_run_started(_class_id: String) -> void:
	clear()


func _on_stage_entered(_stage: int, _retry: bool) -> void:
	clear()


func _on_stage_content_cleared(_reason: String) -> void:
	clear()


func _on_player_died() -> void:
	clear()


func _on_run_ended(_won: bool) -> void:
	clear()
