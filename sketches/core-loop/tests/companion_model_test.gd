extends SceneTree

const Companion := preload("res://src/core/companion.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("companion_model_test")


func _sorted(a: Array) -> Array:
	var b := a.duplicate()
	b.sort()
	return b


func _initialize() -> void:
	var c := Companion.new()
	_t.check("acquire known", c.acquire("primer_coil"))
	_t.check("acquire leaves sockets empty", c.sockets.is_empty())
	_t.check("unknown id refused", not c.acquire("nope"))
	_t.check("duplicate refused", not c.acquire("primer_coil"))
	_t.check("refusals add nothing", c.owned.size() == 1)
	c.acquire("ram_prow")
	c.acquire("escape_vent")
	c.acquire("primer_mesh")

	_t.check("two families assemble", c.assemble(["primer_coil", "ram_prow"]) == "")
	var first := c.sockets.duplicate()
	c.unassemble()
	_t.check("reverse order assembles", c.assemble(["ram_prow", "primer_coil"]) == "")
	_t.check("either order, same set", c.sockets == first)
	_t.check("has_family", c.has_family("ram_brace") and not c.has_family("escape_corridor"))
	_t.check("family_of", Companion.family_of("escape_vent") == "escape_corridor")

	c.unassemble()
	_t.check("duplicate family refused", c.assemble(["primer_coil", "primer_mesh"]) != "")
	_t.check("third piece refused", c.assemble(["primer_coil", "ram_prow", "escape_vent"]) != "")
	_t.check("unowned piece refused", c.assemble(["primer_coil", "ram_spring"]) != "")
	_t.check("same piece twice refused", c.assemble(["primer_coil", "primer_coil"]) != "")
	_t.check("refusals leave sockets empty", c.sockets.is_empty())

	c.assemble(["primer_coil", "escape_vent"])
	c.unassemble()
	_t.check("unassemble keeps owned", c.sockets.is_empty() and c.owned.size() == 4)

	c.assemble(["ram_prow", "escape_vent"])
	c.spend_escape()
	var parsed = JSON.parse_string(JSON.stringify(c.to_dict()))
	var r := Companion.new()
	_t.check("round trip loads", typeof(parsed) == TYPE_DICTIONARY and r.from_dict(parsed))
	_t.check("round trip arrays", _sorted(r.owned) == _sorted(c.owned) and r.sockets == c.sockets)
	_t.check("round trip flag", r.escape_spent() and not r.escape_ready())
	_t.check("owned size int", typeof(r.owned) == TYPE_ARRAY and r.owned.size() == 4)

	var before := r.to_dict()
	var bads := [
		{}, {"chassis": "spil9", "owned": "x", "sockets": [], "escape_ready": true},
		{"chassis": "spil9", "owned": [1], "sockets": [], "escape_ready": true},
		{"chassis": "spil9", "owned": ["ram_prow"], "sockets": [], "escape_ready": 1},
		{"chassis": "spil9", "owned": ["ram_prow", "ram_spring"], "sockets": ["ram_prow", "ram_spring"], "escape_ready": true},
		{"chassis": "spil9", "owned": [], "sockets": ["ram_prow", "escape_vent"], "escape_ready": true},
		{"chassis": "other", "owned": [], "sockets": [], "escape_ready": true},
	]
	for b in bads:
		_t.check("bad dict refused: %s" % str(b), not r.from_dict(b))
	_t.check("bad dicts change nothing", r.to_dict() == before)

	r.reset()
	_t.check("reset", r.owned.is_empty() and r.sockets.is_empty() and not r.escape_spent() and not r.escape_ready())

	_t.check("shipped table valid: %s" % str(Companion.validate()), Companion.validate().is_empty())
	var bad := [
		{"id": "a", "family": "ram_brace", "name": "One", "effect": "x"},
		{"id": "a", "family": "bogus", "name": "Far Too Many Words Here", "effect": ""},
	]
	_t.check("bad fixture flagged", Companion.validate(bad).size() >= 3)

	quit(_t.verdict())
