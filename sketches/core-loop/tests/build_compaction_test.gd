# 2026-10-12 FIXTURE-ADAPT: eb9cbd7 replaced shell growth with the Hoberman lattice (ROSTER-LOOK section 5).
# ROSTER-LOOK: "`SHELL_PER_CLASS` goes to 0.0 for Hoberman shells, because the panels now carry the growth read."
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RunState := preload("res://src/core/run_state.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# Compaction (DEMO-SPEC, reconciled.json owner B): the shell is drawn from mass and
# parts, not the scrap wallet. After add_scrap(120) and a 40-scrap purchase, the chunk
# count is not lower and heft is higher. After lose_scrap(30) the chunk count drops and
# the lost chunks fly off. With mass and parts restored, the shell redraw is
# idempotent. The Hoberman shell grows with heft while the collider stays 1 m. A
# Warden's scrap lands in a line along the ball's heading.

var _game
var _build
var _failures := 0
var _ticks := 0
var _phase := 0
var _state := {}


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	_ticks += 1
	if _ticks == 1:
		_game.ctx.calm = true
		_game.player.source = Intent.Scripted.new()
		# Pin the Hoberman cutaway look so _check_shell verifies lattice growth rather than the fixed CraftBall ring.
		var switches: Tuning = _game.ctx.tuning
		var _set: bool = switches.set_option(Tuning.BALL_LOOK_KEY, "cutaway")
		_game.flow.press_start()
		_game.flow.choose_class(0)
		_build = _game.ctx.build
		return false
	if _ticks < 12:
		return false
	match _phase:
		0:
			_check_purchase()
			_start_theft()
		1:
			_check_theft()
			_check_idempotent()
			_check_shell()
			_check_warden_line()
			print("build_compaction_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
			_game.free()
			quit(0 if _failures == 0 else 1)
			return true
	_phase += 1
	return false


func _check_purchase() -> void:
	var run: RunState = _game.run
	run.add_scrap(120, Vector3.ZERO)
	var chunks_before: int = _build.accretion.chunk_count()
	var heft_before: float = run.heft()
	var mass_before: float = run.mass
	run.add_cogs(120)
	var spent: bool = run.spend_cogs(40)
	run.add_part("slag_rounds", "fabricator")
	_report("purchase compacts", spent and _build.accretion.chunk_count() >= chunks_before and is_equal_approx(run.heft(), heft_before)
			and is_equal_approx(run.mass, mass_before) and run.cogs == 80,
		"add_scrap(120) then a 40-cog purchase (a part adds no heft under armour): chunks %d -> %d, heft %.3f -> %.3f, mass %.0f -> %.0f, cogs %d"
			% [chunks_before, _build.accretion.chunk_count(), heft_before, run.heft(), mass_before, run.mass, run.cogs])


func _start_theft() -> void:
	_state["chunks"] = _build.accretion.chunk_count()
	_state["taken"] = _game.run.lose_scrap(30, _game.player.ball_position() + Vector3(12.0, 2.0, 0.0), "crane")
	_state["flung"] = _build.accretion.flung_count()
	var drawn := 0
	for child in _game.ctx.root.get_children():
		if child is MeshInstance3D and child.has_node("HeroChunk") and child.is_visible_in_tree() and child.layers != 0:
			drawn += 1
	_report("the crane carries the visible shell pieces away", drawn == _state["flung"] and drawn > 0,
		"%d drawn of %d in flight" % [drawn, _state["flung"]])


func _check_theft() -> void:
	var drawn := 0
	for child in _build.accretion.get_children():
		if child is MultiMeshInstance3D and child.is_visible_in_tree():
			drawn += child.multimesh.visible_instance_count
	_report("the shell keeps only the pieces still attached", drawn == _build.accretion.chunk_count(),
		"%d drawn of %d attached" % [drawn, _build.accretion.chunk_count()])
	_report("theft drops chunks", _state["taken"] == 30 and _build.accretion.chunk_count() < _state["chunks"] and _state["flung"] > 0
			and _state["flung"] == _state["chunks"] - _build.accretion.chunk_count(),
		"lose_scrap(30) took %d mass: chunks %d -> %d, %d flung toward the crane"
			% [_state["taken"], _state["chunks"], _build.accretion.chunk_count(), _state["flung"]])


func _check_idempotent() -> void:
	var run = _game.run
	var first := [_build.accretion.chunk_count(), _build.accretion.piece_count(), _build.accretion.shell_class()]
	_build.recompute()
	_build.recompute()
	var again := [_build.accretion.chunk_count(), _build.accretion.piece_count(), _build.accretion.shell_class()]
	_game.flow.retry_stage()
	var restored := [_build.accretion.chunk_count(), _build.accretion.piece_count(), _build.accretion.shell_class()]
	_build.recompute()
	var restored_again := [_build.accretion.chunk_count(), _build.accretion.piece_count(), _build.accretion.shell_class()]
	_report("shell redraw is idempotent", first == again and restored == restored_again and restored == [0, 0, 1]
			and run.mass == 0.0,
		"chunks, pieces, class %s, %s after two recomputes; %s after a retry to the stage start, %s after another"
			% [first, again, restored, restored_again])


func _check_shell() -> void:
	var run = _game.run
	var small: float = _build.accretion.scale.x
	# 900 mass is heft 3.0 at 1 + mass/450 (class 3), as 300 was at the old 1/150.
	run.add_scrap(900, Vector3.ZERO)
	var big: float = _build.accretion.scale.x
	var shape: CollisionShape3D = null
	for child in _game.player.body().get_children():
		if child is CollisionShape3D:
			shape = child
	var radius: float = (shape.shape as SphereShape3D).radius
	_report("Hoberman shell grows, collider stays fixed", is_equal_approx(small, 1.0) and is_equal_approx(big, 1.09)
		and run.heft_class() == 3 and is_equal_approx(radius, Tuning.RADIUS),
		"heft class %d: shell scale %.2f -> %.2f; collider radius %.2f m" % [run.heft_class(), small, big, radius])


func _check_warden_line() -> void:
	var scrap = _build.scrap
	# _items holds gears too (CG1), so slice by the item list, not count().
	var before: int = scrap._items.size()
	var cogs_before: int = scrap.cog_count()
	var at: Vector3 = _game.player.ball_position() + Vector3(0.0, 0.0, 30.0)
	_game.run.record_kill("warden", at, 12)
	var pieces := 0
	var far := 0.0
	var gear_far := 0.0
	for item in scrap._items.slice(before):
		var item_pos: Vector3 = item.global_position
		var reach := Vector2(item_pos.x - at.x, item_pos.z - at.z).length()
		if scrap._cogs.has(item):
			gear_far = maxf(gear_far, reach)
		else:
			pieces += 1
			far = maxf(far, reach)
	# 2026-10-04: the default table is now the alpha's, whose stage rows pay kill_scrap
	# 4.0 (build.gd scales a kill by it), so a 12-scrap Warden lays 12 x the row's pay.
	var want := int(round(12 * _build.sheet.kill_scrap * float(_game.flow.stage_def().get("kill_scrap", 1.0))))
	_report("warden scrap lines out", pieces == want and far >= 15.0 and far <= 23.0,
		"a Warden worth 12 scrap (%d at the stage's pay) dropped %d pieces reaching %.1f m along the heading" % [want, pieces, far])
	var gears: int = scrap.cog_count() - cogs_before
	_report("warden gears line out", gears == want and gear_far <= 23.0,
		"the same Warden laid %d one-cog gears (want %d) reaching %.1f m" % [gears, want, gear_far])
