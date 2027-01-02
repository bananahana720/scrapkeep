extends RefCounted

# Keeps a graphics card busy for a set time, so that whatever is sent meanwhile has to wait.
const WORK := """
#version 450
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) buffer Sum { uint sum[]; };
layout(push_constant) uniform Much { uint turns; uint a; uint b; uint c; };
void main() {
	uint x = gl_GlobalInvocationID.x + 1u;
	for (uint i = 0u; i < turns; i++) {
		x ^= x << 13; x ^= x >> 17; x ^= x << 5;
	}
	sum[gl_GlobalInvocationID.x] = x;
}
"""

var _turns := 0
var _shader: RID
var _pipeline: RID
var _sum: RID
var _set: RID


func setup(late: float) -> void:
	_turns = _turns_for(late)
	_make(RenderingServer.get_rendering_device())


func keep_busy() -> void:
	_work(RenderingServer.get_rendering_device())


func free_all() -> void:
	_free_on(RenderingServer.get_rendering_device())


func _free_on(card: RenderingDevice) -> void:
	for rid: RID in [_set, _pipeline, _shader, _sum]:
		card.free_rid(rid)


# How many turns of the shader keep this card busy for so long: measured on a device of its own, in steps too short to time out.
func _turns_for(late: float) -> int:
	var own := RenderingServer.create_local_rendering_device()
	_make(own)
	_turns = 2000
	while true:
		var start := Time.get_ticks_usec()
		_work(own)
		own.submit()
		own.sync()
		var s := (Time.get_ticks_usec() - start) / 1e6
		if s > 0.15:
			_free_on(own)
			own.free()
			return int(_turns * late / s)
		_turns *= 2
	return 0


func _make(card: RenderingDevice) -> void:
	var source := RDShaderSource.new()
	source.source_compute = WORK
	_shader = card.shader_create_from_spirv(card.shader_compile_spirv_from_source(source))
	_pipeline = card.compute_pipeline_create(_shader)
	_sum = card.storage_buffer_create(4 * 64 * 4096)
	var bound := RDUniform.new()
	bound.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	bound.add_id(_sum)
	_set = card.uniform_set_create([bound], _shader, 0)


func _work(card: RenderingDevice) -> void:
	var list := card.compute_list_begin()
	card.compute_list_bind_compute_pipeline(list, _pipeline)
	card.compute_list_bind_uniform_set(list, _set, 0)
	card.compute_list_set_push_constant(list, PackedInt32Array([_turns, 0, 0, 0]).to_byte_array(), 16)
	card.compute_list_dispatch(list, 4096, 1, 1)
	card.compute_list_end()
