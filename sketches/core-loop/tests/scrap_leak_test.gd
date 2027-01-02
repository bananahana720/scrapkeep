extends SceneTree

# SCRAP-LEAK: scrap nobody collects must not grow the scene without bound. 800 kills drop
# 12 pieces and 12 gears each with no collection; the live node count stays at the cap and
# every unit of value is still collectable. The planted control lifts the caps and must go red.
const Field := preload("res://src/build/scrap_field.gd")
const T := preload("res://tests/support/t.gd")
const KILLS := 800
const PER_KILL := 12

var t := T.new("scrap_leak_test")


func _initialize() -> void:
	_run.call_deferred()


func _fight(field, kills: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 15
	for k in kills:
		var at := Vector3(float(k % 40) * 5.0, 0.0, float(k / 40) * 5.0)
		field.drop(at, PER_KILL, rng)
		field.drop_cogs(at, PER_KILL)
	# Warden-style line payouts take the same path.
	field.drop_line(Vector3.ZERO, Vector3.FORWARD, 30.0, 40, rng)
	field.drop_cogs_line(Vector3.ZERO, Vector3.FORWARD, 30.0, 40)


func _live(field) -> int:
	var n := 0
	for child in field.get_children():
		if not child.is_queued_for_deletion():
			n += 1
	return n


func _value_of(field) -> Array:
	# Counting brings out what still waits.
	var out := field as Field
	var _all := out.count()
	var pieces := 0
	for item in field._items:
		if not field._cogs.has(item) and not field._value.has(item):
			pieces += 1 + int(field._units.get(item, 0))
	return [pieces, field.cog_value()]


func _check_bursts() -> void:
	var field := Field.new()
	root.add_child(field)
	field.setup()
	var scattered := RandomNumberGenerator.new()
	var bundled := RandomNumberGenerator.new()
	scattered.seed = 438
	bundled.seed = scattered.seed
	for amount in 38:
		field.horde_active = false
		field.drop(Vector3.ZERO, amount, scattered)
		field.clear()
		field.horde_active = true
		field.drop(Vector3.ZERO, amount, bundled)
		field.drop_cogs(Vector3.ZERO, amount)
		t.check("horde payout of %d uses up to three pieces and one gear" % amount,
			field.count() == mini(amount, 3) and field.cog_count() == mini(amount, 1))
		t.eq("the next drop keeps its roll after paying %d" % amount, bundled.state, scattered.state)
		var coins := 0
		var scrap := 0
		for frame in 90:
			scrap += field.step(Vector3.ZERO, 0.0, 1.0 / 90.0).size()
			for value in field.cog_values:
				coins += int(value)
		t.eq("pulling in %d pays both totals exactly once" % amount, [scrap, coins], [amount, amount])
		t.eq("no stale payout after pulling in %d" % amount, _value_of(field), [0, 0])
	_fight(field, KILLS)
	var want := KILLS * PER_KILL + 40
	t.eq("horde drops and the Warden line survive folding", _value_of(field), [want, want])
	field.queue_free()


func _run() -> void:
	_check_bursts()
	var want := KILLS * PER_KILL + 40
	var field = Field.new()
	root.add_child(field)
	field.setup()
	_fight(field, KILLS)
	var live := _live(field)
	var cap: int = field.MAX_PIECES + field.MAX_GEARS
	t.check("live nodes at the cap after %d kills, nothing collected" % KILLS, live <= cap and live > 0, "%d live, cap %d" % [live, cap])
	t.check("loose pieces at or under their cap", field.count() <= field.MAX_PIECES, "%d" % field.count())
	t.check("loose gears at or under their cap", field.cog_count() <= field.MAX_GEARS, "%d" % field.cog_count())
	var totals := _value_of(field)
	t.eq("scrap value conserved", totals[0], want)
	t.eq("cog value conserved", totals[1], want)
	# Collecting everything pays every unit once: park the ball on each survivor in turn.
	var paid := 0
	var cogs_paid := 0
	var guard := 0
	while field._items.size() > 0 and guard < 5000:
		guard += 1
		var ball: Vector3 = field._items[0].global_position
		paid += field.step(ball, 0.0, 0.0).size()
		for v in field.cog_values:
			cogs_paid += int(v)
	t.eq("collecting the field pays every scrap unit", paid, want)
	t.eq("collecting the field pays every cog", cogs_paid, want)
	field.queue_free()

	var control = Field.new()
	root.add_child(control)
	control.setup()
	control.max_pieces = 1000000
	control.max_gears = 1000000
	_fight(control, KILLS)
	var open_nodes := _live(control)
	var open_items: int = control.count() + control.cog_count()
	t.check("planted control: caps off, live SceneTree nodes stay bounded", open_nodes <= cap and open_nodes > 0, "%d live" % open_nodes)
	t.check("planted control: caps off, live items exceed the cap (the base behaviour)", open_items > cap, "%d items" % open_items)
	t.check("planted control would fail the cap check", not (control.count() <= control.MAX_PIECES and control.cog_count() <= control.MAX_GEARS), "%d pieces, %d cogs vs %d/%d" % [control.count(), control.cog_count(), control.MAX_PIECES, control.MAX_GEARS])
	control.queue_free()
	quit(t.verdict())
