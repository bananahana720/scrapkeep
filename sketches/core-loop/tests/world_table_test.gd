extends SceneTree

const T := preload("res://tests/support/t.gd")
const Worlds := preload("res://src/core/worlds.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const SliceDefs := preload("res://src/core/slice_defs.gd")
const TwoWorld := preload("res://tests/doubles/two_world_defs.gd")
const Parts := preload("res://src/build/parts.gd")
const Panels := preload("res://src/build/panels.gd")

# The world helpers on the three tables, and the world and boss rows in worlds.gd.


func _initialize() -> void:
	var t := T.new("world_table_test")
	_default(t)
	_slice(t)
	_double(t)
	_rows(t)
	quit(t.verdict())


func _default(t) -> void:
	t.eq("default maps", StageDefs.DEFS.map(func(row): return row["map"]), ["spillway", "reach", "dig", "dig_deep", "highdraft", "highdraft_crown"])
	t.eq("default count", StageDefs.COUNT, StageDefs.DEFS.size())
	for s in range(1, StageDefs.COUNT + 1):
		var w := ceili(s / 2.0)
		t.eq("default world_of %d" % s, StageDefs.world_of(s), w)
		t.eq("default local %d" % s, StageDefs.local(s), (s - 1) % 2 + 1)
		t.eq("default is_world_last %d" % s, StageDefs.is_world_last(s), s % 2 == 0)
		t.eq("default is_run_last %d" % s, StageDefs.is_run_last(s), s == StageDefs.COUNT)
		t.eq("default is_run_last == is_last %d" % s, StageDefs.is_run_last(s), StageDefs.is_last(s))
	for w in StageDefs.worlds():
		t.eq("default first_of %d" % w, StageDefs.first_of(w), 2 * w - 1)
		t.eq("default last_of %d" % w, StageDefs.last_of(w), 2 * w)
	t.eq("default worlds", StageDefs.worlds(), [1, 2, 3])


func _slice(t) -> void:
	t.eq("slice world_of 1", SliceDefs.world_of(1), 1)
	t.eq("slice local 1", SliceDefs.local(1), 1)
	t.eq("slice first_of 1", SliceDefs.first_of(1), 1)
	t.eq("slice last_of 1", SliceDefs.last_of(1), 1)
	t.eq("slice worlds", SliceDefs.worlds(), [1])
	t.eq("slice is_world_last 1", SliceDefs.is_world_last(1), true)
	t.eq("slice is_run_last == is_last", SliceDefs.is_run_last(1), SliceDefs.is_last(1))


func _double(t) -> void:
	var want_world := [1, 1, 1, 2, 2, 2]
	for s in range(1, 7):
		t.eq("double world_of %d" % s, TwoWorld.world_of(s), want_world[s - 1])
		t.eq("double local %d" % s, TwoWorld.local(s), (s - 1) % 3 + 1)
		t.eq("double is_world_last %d" % s, TwoWorld.is_world_last(s), s == 3 or s == 6)
		t.eq("double is_run_last %d" % s, TwoWorld.is_run_last(s), s == 6)
		t.eq("double is_last %d" % s, TwoWorld.is_last(s), s == 6)
		t.eq("double row stage %d" % s, int(TwoWorld.of(s)["stage"]), s)
	t.eq("double world_of(4) == 2", TwoWorld.world_of(4), 2)
	t.eq("double local(4) == 1", TwoWorld.local(4), 1)
	t.check("double is_world_last(3)", TwoWorld.is_world_last(3))
	t.check("double is_run_last(6)", TwoWorld.is_run_last(6))
	t.eq("double first_of 1", TwoWorld.first_of(1), 1)
	t.eq("double first_of 2", TwoWorld.first_of(2), 4)
	t.eq("double last_of 1", TwoWorld.last_of(1), 3)
	t.eq("double last_of 2", TwoWorld.last_of(2), 6)
	t.eq("double worlds", TwoWorld.worlds(), [1, 2])


func _rows(t) -> void:
	t.eq("three worlds", Worlds.ROWS.size(), 3)
	for r in Worlds.ROWS:
		var world_id := int(r["id"])
		var boss := String(r["boss"])
		t.check("world %d boss %s has a row" % [world_id, boss], Worlds.BOSSES.has(boss))
		t.check("world %d boss_of resolves" % world_id, not Worlds.boss_of(world_id).is_empty())
		t.check("world %d has final, scenery, world_one_rules, ending_log, hotwire_cap, panel_drop" % world_id,
			r.has("final") and r.has("scenery") and r.has("world_one_rules") and r.has("ending_log")
			and r.has("hotwire_cap") and r.has("panel_drop"))
		t.eq("world %d ending_log matches ENDING.log" % world_id, r["ending_log"], Worlds.ENDING["log"][world_id])
		t.eq("world %d Parts.hotwire_cap delegates to Worlds" % world_id, Parts.hotwire_cap(world_id), Worlds.hotwire_cap(world_id))
		t.eq("world %d Panels.drop_row delegates to Worlds" % world_id, Panels.drop_row(world_id), Worlds.panel_drop(world_id))
	t.check("is_final matches world 3 only", not Worlds.is_final(1) and not Worlds.is_final(2) and Worlds.is_final(3))
	t.eq("scenery_of world 1", Worlds.scenery_of(1), "spillway_scenery")
	t.eq("scenery_of world 2", Worlds.scenery_of(2), "dig_scenery")
	t.eq("scenery_of world 3", Worlds.scenery_of(3), "highdraft_scenery")
	t.check("uses_world_one_rules matches world 1 only", Worlds.uses_world_one_rules(1) and not Worlds.uses_world_one_rules(2) and not Worlds.uses_world_one_rules(3))
	t.eq("Parts.hotwire_cap fallback out-of-range", Parts.hotwire_cap(99), 2)
	t.eq("Panels.drop_row fallback out-of-range", Panels.drop_row(99), Panels.DROP)
	for id in Worlds.BOSSES:
		var b: Dictionary = Worlds.BOSSES[id]
		if b["built"]:
			t.check("built boss %s script exists" % id, ResourceLoader.exists(String(b["script"])), String(b["script"]))
		else:
			t.check("unbuilt boss %s script is absent" % id, not ResourceLoader.exists(String(b["script"])), String(b["script"]))
	t.eq("default table boss is world one's", StageDefs.BOSS, String(Worlds.row(1)["boss"]))
