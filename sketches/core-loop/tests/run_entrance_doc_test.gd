extends SceneTree

const RunState := preload("res://src/core/run_state.gd")
const Companion := preload("res://src/core/companion.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("run_entrance_doc_test")


func _populated() -> RunState:
	var r := RunState.new(null)
	r.run_id = "1760000000-004242"
	r.run_seed = 123456789
	r._loaded_class_id = "rivet"
	r.stage = 5
	r.world = 2
	r.max_hp = 120.0
	r.hp = 87.5
	r.mass = 431.25
	r.scrap = 77
	r._heft_class = 2
	r._wear_accum = 0.375
	r.bonus_cores = 1
	r.class_rewarded = 2
	r.parts.assign(["plate", "coil", "plate", "arm"])
	r.kills = 19
	r.events_won.assign(["vault_a", "crane"])
	r.run_time = 301.125
	r.retries = 3
	r.tree_picks.assign(["a1", "b2"])
	r.tree_allowed = 3
	r.retries_spent = {1: 2, 2: 1}
	r.cogs = 14
	r.companion = _companion_doc()
	r.snapshot(Vector3(1.5, -2.25, 3.125), Vector3(0.1, 0.2, -30.5), 1.75)
	return r


func _companion_doc() -> Dictionary:
	var piece: String = Companion.PIECES[0]["id"]
	return {"chassis": Companion.CHASSIS, "owned": [piece], "sockets": [piece], "escape_ready": true, "escape_spent": false}


func _initialize() -> void:
	var a := _populated()
	var doc_a := a.to_entrance_doc()
	_t.check("fresh doc validates: " + RunState.validate_entrance_doc(doc_a), RunState.validate_entrance_doc(doc_a) == "")
	var parsed = JSON.parse_string(JSON.stringify(doc_a))
	var b := RunState.new(null)
	_t.check("round trip applies", b.from_entrance_doc(parsed))
	_t.check("round trip doc equals original", b.to_entrance_doc() == doc_a)
	_t.check("parts order kept", b.parts == a.parts and b.parts == (["plate", "coil", "plate", "arm"] as Array[String]))
	_t.check("stage int", b.stage == 5 and typeof(b.stage) == TYPE_INT)
	_t.check("scrap int", typeof(b.scrap) == TYPE_INT and b.scrap == 77)
	_t.check("seed int", typeof(b.run_seed) == TYPE_INT and b.run_seed == 123456789)
	_t.check("retries_spent int keys and values", typeof(b.retries_spent.keys()[0]) == TYPE_INT and b.retries_spent == {1: 2, 2: 1})
	_t.check("entry position exact", b.snapshot_value("entry_position") == Vector3(1.5, -2.25, 3.125))
	_t.check("entry velocity exact", b.snapshot_value("entry_velocity") == Vector3(0.1, 0.2, -30.5))
	_t.check("class, cogs, companion", b.class_id() == "rivet" and b.cogs == 14 and b.companion == _companion_doc())
	_t.check("tree picks", b.tree_picks == (["a1", "b2"] as Array[String]) and b.tree_allowed == 3)

	var c := _populated()
	var before := JSON.stringify(c.to_entrance_doc())
	var bad := doc_a.duplicate(true)
	bad["hp"] = "full"
	bad["kills"] = 500
	_t.check("bad hp named", RunState.validate_entrance_doc(bad).contains("hp"))
	_t.check("wrong-typed doc rejected", not c.from_entrance_doc(bad))
	_t.check("live state unchanged after rejection", JSON.stringify(c.to_entrance_doc()) == before)

	var newer := doc_a.duplicate(true)
	newer["schema"] = 99
	var msg := RunState.validate_entrance_doc(newer)
	_t.check("schema 99 named: " + msg, msg.contains("schema") and msg.contains("99"))
	_t.check("schema 99 rejected", not c.from_entrance_doc(newer))
	_t.check("live state unchanged after schema reject", JSON.stringify(c.to_entrance_doc()) == before)

	var d := RunState.new(null)
	d.retries_spent = {1: 3, 2: 1}
	d.merge_retries_spent({1: 2, 2: 4, 3: 1})
	_t.check("merge takes max per world", d.retries_spent == {1: 3, 2: 4, 3: 1})
	d.merge_retries_spent({})
	d.merge_retries_spent({"1": 0, "2": 2})
	_t.check("merge never decreases", d.retries_spent == {1: 3, 2: 4, 3: 1})

	var e_doc := doc_a.duplicate(true)
	e_doc.erase("cogs")
	e_doc.erase("companion")
	var e := _populated()
	_t.check("doc without cogs and companion applies", e.from_entrance_doc(e_doc))
	_t.check("absent cogs and companion restore as 0 and {}", e.cogs == 0 and e.companion == {})

	var f_doc = JSON.parse_string(JSON.stringify(doc_a))
	f_doc["future_thing"] = {"n": 1, "list": ["q"]}
	var f := RunState.new(null)
	_t.check("doc with unknown key applies", f.from_entrance_doc(f_doc))
	_t.check("unknown key in extra", f.extra.has("future_thing") and f.extra["future_thing"]["list"] == ["q"])
	var again = JSON.parse_string(JSON.stringify(f.to_entrance_doc()))
	_t.check("unknown key survives round trip", again.has("future_thing") and again["future_thing"]["n"] == 1)

	quit(_t.verdict())
