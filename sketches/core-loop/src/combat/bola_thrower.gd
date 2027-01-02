extends "res://src/combat/counter.gd"

const FLIGHT := 1.3
const RING_RADIUS := 3.2
const RING_REACH := 5.0
const HEIGHT := 2.6
const WRAP := 1.3
const DRAG := 3.0
const DOWN := 16.0
const STING := 6.0
const HP := 40.0

var _bola: MeshInstance3D
var _launch := Vector3.ZERO
var _bump := 0.0
var _landed := false
var _spin := 0.0
var _flight_basis := Basis.IDENTITY


func _configure(threat: float) -> void:
	_set_health(HP * threat)
	scrap_value = 4
	weight = 1.0
	warn_seconds = 0.6
	live_seconds = FLIGHT + WRAP
	rest_seconds = 3.2
	attack_range = 30.0
	keep_near = 14.0


const SPIN := 0.25
const WIND_SPIN := 0.35
const SEAT_AXIS := Vector3(0.6, 0.53, 0.6)

func _build_tool() -> void:
	_crew.free()
	_crew = null
	_base_color = Palette.BRASS
	_material.albedo_color = _base_color
	EnemyModelKit.dress_plate(_material)
	EnemyModelKit.edge_light(_material)
	var parts := _parts()
	var body := MeshInstance3D.new()
	body.name = "BolaThrowerBody"
	body.mesh = parts["meshes"]["BolaThrowerBody"]
	body.set_surface_override_material(parts["flash"], _material)
	_visual_parent().add_child(body)
	_bola = MeshInstance3D.new()
	_bola.name = "BolaLoop"
	_bola.mesh = parts["meshes"]["BolaLoop"]
	_bola.position = Vector3(0.0, CREW_HALF + 1.1, 0.0)
	_bola.basis = _seat()
	_visual_parent().add_child(_bola)


static func _seat() -> Basis:
	return Basis(Quaternion(Vector3.UP, SEAT_AXIS.normalized()))


static func _parts() -> Dictionary:
	return EnemyModelKit.slot_meshes(ModelVariantPaths.path("res://assets/models/world_one/enemy_bola_thrower.glb"), "bola_thrower", {
		"accent": EnemyModelKit.dress_plate(Palette.solid(Palette.HAZARD, 0.6)),
	})


func attack_lead(_to_ball: Vector3) -> float:
	return warn_seconds + FLIGHT


func _commit(_to_ball: Vector3) -> Node3D:
	var landing: Vector3 = _ball() + target.planar_velocity() * (FLIGHT + warn_seconds)
	_facing(landing - global_position)
	var ring := _commit_ring(Threat.Type.PROJECTILE, landing, RING_RADIUS, RING_REACH)
	_launch = global_position + Vector3.UP * HEIGHT
	_bump = Threat.lob_bump(GRAVITY, FLIGHT)
	ring.set_flight(_launch, _bump)
	return ring


# The mark fills over the wind-up and the flight together: full is the blow.
func _warn_progress() -> float:
	return _t / (warn_seconds + FLIGHT)


func _go_live() -> void:
	_landed = false


func _take_flight() -> void:
	_flight_basis = global_basis * _seat()
	_bola.top_level = true


func _live(_delta: float) -> bool:
	var ring := telegraph()
	if ring == null:
		return false
	if _t < FLIGHT:
		if not _bola.top_level:
			_take_flight()
		_bola.global_position = Threat.flight_point(_launch, ring.center, _bump, _t / FLIGHT)
		(ring as Telegraph).set_progress((warn_seconds + _t) / (warn_seconds + FLIGHT))
		return true
	if not _landed:
		_landed = true
		(ring as Telegraph).set_progress(1.0)
		_bola.top_level = false
		_bola.position = Vector3(0.0, CREW_HALF + 1.1, 0.0)
		_bola.basis = _seat() * Basis(Vector3.UP, _spin)
		if not ring.contains(_real_ball()) or not _catch(WRAP):
			return false
		hit_player.emit(STING, Vector3.ZERO)
		return true
	if not _holding():
		return false
	var player = _player()
	var v: Vector3 = player.state.velocity
	_pull(Vector3(-v.x * DRAG, -DOWN if not player.state.on_floor() else 0.0, -v.z * DRAG))
	return true


func _reset_tool_for_pool() -> void:
	_landed = false
	_spin = 0.0
	_launch = Vector3.ZERO
	_bump = 0.0
	_flight_basis = Basis.IDENTITY
	if _bola != null and is_instance_valid(_bola):
		_bola.top_level = false
		_bola.position = Vector3(0.0, CREW_HALF + 1.1, 0.0)
		_bola.basis = _seat()


func reset_for_pool() -> void:
	_reset_tool_for_pool()
	super.reset_for_pool()


func _on_end() -> void:
	if _bola != null:
		_bola.top_level = false
		_bola.position = Vector3(0.0, CREW_HALF + 1.1, 0.0)
		_bola.basis = _seat() * Basis(Vector3.UP, _spin)


func _pose() -> void:
	if _bola != null:
		var wind := clampf(_t / warn_seconds, 0.0, 1.0) if phase == Phase.WARN else 0.0
		_spin = fposmod(_spin + lerpf(SPIN, WIND_SPIN, wind), TAU)
		var seat := _flight_basis if _bola.top_level else _seat()
		_bola.basis = seat * Basis(Vector3.UP, _spin)

