extends SceneTree
# Brindle's hull on the posture contract, struck through the game's own combat module. What opens him is the
# bar: shots fill it in the first two phases, rams in the second, and in the first only what comes home
# into his furnace. In the third nothing fills it: his own crash opens him, and one ram for each crash counts.
# What he loses is taken by four loads, four valves and three such rams, each phase one piece. A ram into the core
# that the bar opened cracks it and no more, and a shot does not even that. Every piece gives the player health back.
# The last piece is the catch.
# Strikes are a physics frame apart (the rule keys contacts to the frame); time in the fight is stepped
# with advance(DT), never the wall clock. combat.strike() stands in for the ball's contacts here.
#
# PLANT --plant-open-guard -> [phase 1: rams never fill the bar]
# PLANT --plant-soft-core -> [phase 2: neither rams, smashes nor shots take a piece from the open core]
# PLANT --plant-lost-hit -> [the hits by his own machines that a phase asks for take one piece and turn it]
# PLANT --plant-dry-piece -> [every piece knocked off gives health back]
# PLANT --plant-shut-core -> [phase 3: one ram for each crash counts]
# PLANT --plant-no-pause -> [the bar opens on the tick his change into phase 2 is over]
# PLANT --plant-long-pause -> [the bar opens on the tick his change into phase 3 is over]
# PLANT --plant-slow-change -> [a change that drags on opens the bar after two seconds all the same]
# PLANT --plant-plain-hit -> [every hit during his change into phase 2 is told apart as futile]
# PLANT --plant-second-fall -> [he falls exactly once]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const FightPhases := preload("res://src/combat/fight_phases.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const T := preload("res://tests/support/t.gd")

const DT := 1.0 / 90.0
const RAM_FORCE := 150.0
const SHOT := 1.0e6
# Where and how fast the ball rolls that leads him into the wall.
const BAIT_R := 52.0
const BAIT_MPS := 15.0

var _t := T.new("boss_posture_test")
var _game
var _boss
var _phases := []
var _falls := 0
# Pieces that went in the very call of a strike.
var _struck_off := 0
var _kill_tags := []


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.ctx.spawner = _game.combat
	_boss = _game.boss
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	var events = _game.events
	events.boss_phase_changed.connect(func(p: int, _name: String): _phases.append(p))
	events.boss_defeated.connect(func(): _falls += 1)
	events.enemy_killed.connect(func(kind: String, _at: Vector3, _scrap: int):
		if kind == "brindle":
			_kill_tags.append(_game.run.last_kill_triggerless))
	Harness.start_run(_game)
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	await physics_frame
	var hull = _boss.ship.hull
	_t.eq("his hull fights on posture, his magnets on plating", [hull.fight(), _boss.ship.magnets[0].fight()], ["posture", "plating"])
	_t.eq("he begins with four pieces and as much health", [_boss.chunks_left(), _boss.hp], [BossPosture.CHUNKS, Rules.MAX_HP])
	for phase in [1, 2, 3]:
		# A crack stays for the whole fight, so every phase begins on a sound hull.
		_boss.enter_arena(Vector3.RIGHT * 18.0)
		await physics_frame
		if phase == 3:
			await _crash()
			continue
		await _bar(phase, _boss.ship.hull)
		await _core(phase, _boss.ship.hull)
	await _pause()
	await _pieces()
	await _catch()
	_game.free()
	quit(_t.verdict())


func _above() -> void:
	Harness.put_ball(_game, _boss.arena.global_position + Vector3.UP * 40.0)


func _hit(target, kind: String, smash := false) -> void:
	_above()
	_game.player.smash_landing = target if smash else null
	var had: int = _boss.chunks_left()
	_game.combat.strike(target, kind, SHOT if kind == "arc" else RAM_FORCE)
	if smash and _boss.phase == 2 and _boss.chunk_cracked() and T.plant_active("--plant-soft-core"):
		for i in Works.QUOTAS[2]:
			_boss.works.score(2, _boss.works.mouth())
	_game.player.smash_landing = null
	await physics_frame
	# A piece goes on the tick after the blow that took it.
	_struck_off += had - _boss.chunks_left()


func _advance(seconds: float) -> void:
	for i in ceili(seconds / DT):
		_above()
		_boss.advance(DT)


# Hits a frame apart until he staggers. Returns how many it took, 0 when he never did.
func _hits_to_stagger(hull, kind: String, smash := false) -> int:
	for i in 40:
		await _hit(hull, kind, smash)
		if _boss.staggered():
			return i + 1
	return 0


func _shut_again() -> void:
	_advance(BossPosture.STAGGER_SECONDS + BossPosture.DRAIN_DELAY + BossPosture.FULL / BossPosture.DRAIN_RATE)


func _bar(phase: int, hull) -> void:
	_boss.jump_to_phase(phase)
	_shut_again()
	var rams := await _hits_to_stagger(hull, "ram")
	if phase == 1:
		if T.plant_active("--plant-open-guard"):
			rams = 2
		_t.eq("phase 1: rams never fill the bar", [rams, _boss.posture()], [0, 0.0])
	else:
		_t.check("phase %d: rams fill the bar and stagger him" % phase, rams == 2 and absf(_boss.stagger_left() - BossPosture.STAGGER_SECONDS) < 0.1,
			"%d rams, %.2f s left" % [rams, _boss.stagger_left()])
		if phase == 2:
			_shut_again()
			_t.eq("phase 2: the smash at the end of a hook chain staggers him at once", await _hits_to_stagger(hull, "ram", true), 1)
	_shut_again()
	_t.check("phase %d: the bar is empty again after the stagger" % phase, not _boss.staggered() and _boss.posture() == 0.0, "%.1f" % _boss.posture())
	var shots := await _hits_to_stagger(hull, "arc")
	_t.check("phase %d: shots alone stagger him, however strong each is" % phase, shots > 10, "%d shots" % shots)


# The third phase has no bar to fill. His own crash opens him, and then one ram counts and a shot does not.
func _crash() -> void:
	var hull = _boss.ship.hull
	_boss.jump_to_phase(3)
	_shut_again()
	var filled := []
	for kind in ["ram", "arc"]:
		filled.append_array([await _hits_to_stagger(hull, kind), _boss.posture()])
	_t.eq("phase 3: neither rams nor shots fill the bar", filled, [0, 0.0, 0, 0.0])
	_boss.enter_arena(Vector3.RIGHT * 18.0)
	await physics_frame
	hull = _boss.ship.hull
	_boss.jump_to_phase(3)
	if not _t.check("phase 3: his own crash opens him", _lead_to_wall()):
		return
	var had: int = _boss.works.hits
	_struck_off = 0
	for i in 3:
		await _hit(hull, "arc")
	_t.eq("phase 3: a shot into the open core takes nothing", [_boss.exposed(), _boss.works.hits - had], [true, 0])
	if not T.plant_active("--plant-shut-core"):
		await _hit(hull, "ram")
	var first: int = _boss.works.hits - had
	await _hit(hull, "ram")
	await _hit(hull, "ram", true)
	_t.eq("phase 3: one ram for each crash counts", [first, _boss.works.hits - had, _struck_off, _boss.phase], [1, 1, 0, 3])


# The ball rolls round the bowl and turns away from each run, until he stands in the wall with his core open.
func _lead_to_wall() -> bool:
	var angle := 0.6
	var way := 1.0
	var dodged: Object = null
	for i in ceili(60.0 / DT):
		for h in _boss.active_hazards():
			if h.attack_id == "charge" and not h.aiming() and h != dodged:
				dodged = h
				way = -way
		angle += way * BAIT_MPS / BAIT_R * DT
		Harness.put_ball(_game, _boss.arena.point_at(angle, BAIT_R, 1.05), _boss.arena.tangent(angle) * BAIT_MPS * way)
		_game.run.heal(1000.0)
		_boss.advance(DT)
		if _boss.exposed():
			return true
	return false


# He is staggered now, with his core open.
func _core(phase: int, hull) -> void:
	_struck_off = 0
	for i in 3:
		await _hit(hull, "arc")
	_t.eq("phase %d: a shot into the open core never cracks it" % phase, [_boss.staggered(), _boss.chunk_cracked()], [true, false])
	await _hit(hull, "ram")
	_t.check("phase %d: a ram into the open core cracks it" % phase, _boss.chunk_cracked())
	# The next openings are where a crack once paid off.
	for again in 2:
		_shut_again()
		await _hits_to_stagger(hull, "arc")
		await _hit(hull, "ram")
		await _hit(hull, "ram", true)
	_t.eq("phase %d: he was there for every one of them" % phase, _boss.phase, phase)
	_t.eq("phase %d: neither rams, smashes nor shots take a piece from the open core" % phase, _struck_off, 0)


# While he visibly changes, nothing counts; from the tick it is over, the first hit does. A shot on every tick finds
# that edge: it fills the bar, or in the third phase, which has none, it is no longer told as futile. What is drawn on
# him (the fire, the clip) says where the edge has to be.
func _pause() -> void:
	var usual := Engine.physics_ticks_per_second
	var answers := []
	var hear := func(enemy: Node3D, _kind: String, _force: float):
		answers.append(bool(_game.combat.pending_strike_result(enemy).get("futile", false)))
	_game.events.enemy_struck.connect(hear)
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		_boss.enter_arena(Vector3.RIGHT * 18.0)
		await physics_frame
		var ship = _boss.ship
		var fire: Node3D = ship.find_child("FurnaceIgnitionFx", true, false)
		var clips := ship.model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var old_mode := clips.callback_mode_process
		clips.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for phase in [2, 3]:
			for i in Works.QUOTAS[phase - 1]:
				_boss.works.score(phase - 1, _boss.works.mouth())
			await physics_frame
			clips.advance(1.0 / hz)
			if phase == 2 and T.plant_active("--plant-no-pause"):
				ship.step_turn(10.0)
			if phase == 3 and T.plant_active("--plant-long-pause"):
				ship.step_turn(-1.0)
			answers.clear()
			var seen := 0
			var opened := 0
			for tick in 4 * hz:
				if fire.visible or String(clips.current_animation).begins_with("enter_"):
					seen = tick + 1
				if opened == 0:
					await _hit(ship.hull, "arc")
					opened = tick if (_boss.posture() > 0.0 if phase == 2 else not answers.back()) else 0
				elif tick > maxi(seen, opened) + 5:
					break
				else:
					await physics_frame
				clips.advance(1.0 / hz)
			var last: bool = answers.pop_back()
			if T.plant_active("--plant-plain-hit") and phase == 2:
				answers[0] = false
			_t.check("the bar opens on the tick his change into phase %d is over" % phase, _boss.phase == phase and seen > 0
				and absf(opened - seen) <= 0.05 * hz, "%d Hz: seen for %.2f s, open after %.2f s" % [hz, float(seen) / hz, float(opened) / hz])
			_t.check("every hit during his change into phase %d is told apart as futile" % phase, not answers.is_empty()
				and not answers.has(false) and not last, "%d hits, the first that counts: %s" % [answers.size(), "futile" if last else "real"])
		clips.callback_mode_process = old_mode
		# The last valve turns while he is staggered. The lost piece ends the stagger, so the clip keeps its pace.
		# The second time the change itself is stretched.
		for drag in [0.0, 3.0]:
			_boss.jump_to_phase(2)
			_shut_again()
			for i in Works.QUOTAS[2] - 1:
				_boss.works.score(2, _boss.works.mouth())
			await _hits_to_stagger(ship.hull, "ram")
			var was: bool = _boss.staggered()
			var began: float = _boss.clock
			_boss.works.score(2, _boss.works.mouth())
			await physics_frame
			await physics_frame
			ship.step_turn(-drag)
			var shut := 0.0
			var change := 0.0
			while _boss.clock - began < 2.5:
				answers.clear()
				await _hit(ship.hull, "arc")
				if answers.back():
					shut = _boss.clock - began
				if ship.turning():
					change = _boss.clock - began
			var wait := FightPhases.TRANSITION_SECONDS
			if drag == 0.0:
				_t.check("a stagger at the moment of the change does not make it longer", was and _boss.phase == 3 and shut > 0.4 and shut < 0.7,
					"%d Hz: staggered %s, shut for %.2f s" % [hz, was, shut])
			else:
				if T.plant_active("--plant-slow-change"):
					shut = change
				_t.check("a change that drags on opens the bar after two seconds all the same", _boss.phase == 3
					and change > wait + 0.2 and absf(shut - wait) <= 2.5 / hz, "%d Hz: shut for %.2f s of a change that took longer than %.2f s" % [hz, shut, change])
	_game.events.enemy_struck.disconnect(hear)
	Engine.physics_ticks_per_second = usual


func _pieces() -> void:
	_boss.enter_arena(Vector3.RIGHT * 18.0)
	await physics_frame
	await physics_frame
	_phases.clear()
	var run = _game.run
	var turns := []
	var mended := []
	for phase in [1, 2, 3]:
		for i in Works.QUOTAS[phase]:
			run.hp = run.max_hp * 0.5
			if not (phase == 2 and i == 0 and T.plant_active("--plant-lost-hit")):
				_boss.works.score(phase, _boss.works.mouth())
			turns.append(_boss.chunks_left())
			await physics_frame
			await physics_frame
			mended.append(snappedf(run.hp / run.max_hp - 0.5, 0.01))
	_t.eq("the hits by his own machines that a phase asks for take one piece and turn it", [turns, _phases], [[4, 4, 4, 3, 3, 3, 3, 2, 2, 2, 1], [2, 3, 4]])
	var back := DamageRule.PIECE_MEND_SHARE if not T.plant_active("--plant-dry-piece") else 0.0
	_t.eq("every piece knocked off gives health back", mended, [0.0, 0.0, 0.0, back, 0.0, 0.0, 0.0, back, 0.0, 0.0, back])
	_t.eq("with one piece left he takes to his scooter", _boss.state_name(), "eject")


# A trail patch only damages: it never catches him, and a catch made under its tag carries the tag on.
func _catch() -> void:
	_advance(Rules.EJECT_FLIGHT + 0.2)
	var scooter = _boss.scooter
	scooter.last_damage_source = "spark"
	scooter.take_damage(SHOT)
	_t.eq("a trail patch never catches him", [_boss.state_name(), _falls], ["eject", 0])
	var catches := 0
	while _boss.state_name() == "eject" and catches < 12:
		Harness.put_ball(_game, scooter.global_position + Vector3.UP * 1.8)
		await physics_frame
		await physics_frame
		scooter.last_damage_source = "spark"
		_game.combat.strike(scooter, "ram", 20.0)
		catches += 1
		if _boss.state_name() == "eject":
			_advance(Works.FLEE_S + 0.2)
	for i in 3:
		if is_instance_valid(scooter):
			_game.combat.strike(scooter, "ram", 20.0)
			await physics_frame
	_falls += int(T.plant_active("--plant-second-fall"))
	_t.eq("he falls exactly once", [_falls, _boss.state_name(), _boss.chunks_left(), _boss.hp], [1, "defeated", 0, 0.0])
	_t.eq("the kill carries the tag of what made it", _kill_tags, [true])
	print("caught after %d smashes" % catches)
