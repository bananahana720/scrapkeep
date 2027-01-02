extends SceneTree

# scripts/export-pack-check.mjs runs this on the source and on the exported pack: both must print the same PROBE lines.
# It asks for what the game reads in two ways, as a plain file in the source and as Godot's own copy in the export.


func _initialize() -> void:
	var bank: GDScript = load("res://src/presentation/sfx_bank.gd")
	for id in bank.LOOPED:
		var loop: AudioStreamWAV = bank.loop_stream(id)
		print("PROBE loop %s %.3f s" % [id, float(loop.loop_end) / loop.mix_rate])
	for id in bank.FILE_SOUNDS.keys() + bank.EVENT_CUES + bank.STINGER_BEATS.keys():
		print("PROBE sound %s %d samples" % [id, bank.samples(id).size()])
	quit()
