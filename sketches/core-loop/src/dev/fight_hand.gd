extends RefCounted
# The great ball's fight in the hands of whoever drives it by orders: key 7 goes on to the next phase, key 5 to the end of the
# climb, 0 puts the ball at the start of the phase, 8 stands a machine in front of the ball, and the log says what the picture and
# the sound tell a player.

const GreatBout := preload("res://src/world/great_bout.gd")
const GreatFight := preload("res://src/presentation/great_fight.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")

const BEHIND_M := 15.0
const SPEED := 14.0
const AHEAD_M := 12.0

var game: Variant
var fight: GreatFight
var _was := {}


func _init(game_ref: Variant, fight_ref: GreatFight) -> void:
	game = game_ref
	fight = fight_ref
	_tell()


func step() -> void:
	if _fresh(KEY_7):
		fight.begin((fight.phase + 1) % 4)
	if _fresh(KEY_0):
		fight.works.reset()
		fight.begin(fight.phase)
		put(fight.start(fight.phase), SPEED)
	if _fresh(KEY_5):
		fight.begin(GreatBout.THROWN, 0)
		put(fight.start_behind(BEHIND_M), 6.0)
	if _fresh(KEY_8):
		_stand_machine()
	tell_where()


# To see how a machine reads in this light; the fight itself has none.
func _stand_machine() -> void:
	var player: PlayerBall = game.player
	var camera: ChaseCamera = game.camera
	var spawner: Object = game.ctx.spawner
	var at := player.shown_position() - camera.yaw_basis().z * AHEAD_M
	var machine: Node3D = spawner.call("spawn_enemy", "pit_jaw", at + Vector3.UP * 2.0)
	if machine != null:
		machine.set_physics_process(false)


func put(at: Array, speed: float) -> void:
	game.player.reset_to(at[0], at[1] * speed)
	game.camera.snap(at[1])


func _fresh(key: Key) -> bool:
	var down := Input.is_physical_key_pressed(key)
	var fresh: bool = down and not _was.get(key, false)
	_was[key] = down
	return fresh


# Four times a second where both balls are.
func tell_where() -> void:
	if Engine.get_physics_frames() % 22 != 0:
		return
	var me: Vector3 = fight.to_local(game.player.shown_position())
	var v: Vector3 = game.player.state.velocity
	var bout: GreatBout = fight.bout
	var it: Vector3 = fight.to_local(fight.stone_at())
	var going: Vector3 = bout.speed if bout.visible else fight.climb.way() * fight.climb.speed()
	print("[at] me %.0f,%.0f going %.0f,%.0f yaw %.0f heat %.1f | it %.0f,%.0f going %.0f,%.0f off %.1f%s" % [me.x, me.z, v.x, v.z, rad_to_deg(game.camera.yaw), fight.works.glow.value,
		it.x, it.z, going.x, going.z, bout.off, " HOT" if bout.hot and bout.visible else ""])


# For whoever drives this by orders: what the picture and the sound tell a player.
func _tell() -> void:
	fight.began.connect(func(which):
		print("[heat] PHASE %d" % (which + 1)))
	fight.bout.struck.connect(func(_v): print("[heat] STRUCK at ", fight.to_local(game.player.shown_position()).round()))
	fight.bout.pushed.connect(func(strength, on_beat, steamed, _v):
		print("[heat] PUSH %.2f%s%s, off %.1f, %.0f m/s" % [strength, " BEAT" if on_beat else "", " STEAM" if steamed else "", fight.bout.off, fight.bout.speed.length()]))
	fight.bout.opened.connect(func(mouth, _at): print("[heat] MOUTH %d open" % (mouth + 1)))
	fight.bout.kindled.connect(func(_at): print("[heat] HOT"))
	fight.bout.thrown.connect(func(_at): print("[heat] UP"))
	fight.bout.barred.connect(func(_at): print("[heat] BARRED"))
	fight.bout.band_burst.connect(func(phase, _at): print("[heat] BAND %d gone" % phase))
	fight.bout.landed.connect(func(_at): print("[heat] DOWN at the foot of the climb"))
	fight.climb.pushed.connect(func(left, strength, steamed, _carry): print("[heat] PUSH %.2f%s, %d turns left" % [strength, " STEAM" if steamed else "", left]))
	fight.home.connect(func(): print("[heat] HOME"))
	fight.daylight.connect(func(): print("[heat] DAYLIGHT"))
	fight.rest.drew_breath.connect(func(): print("[heat] BREATH"))
	fight.rest.thrown.connect(func(_v: Vector3) -> void: print("[heat] THROWN UP"))
	fight.gone_up.connect(func():
		var player: PlayerBall = game.player
		var off: Vector3 = player.shown_position() - fight.stone_at()
		print("[heat] THROUGH THE HOLE %.0f m off its middle" % Vector2(off.x, off.z).length()))
