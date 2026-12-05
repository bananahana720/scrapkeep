extends RefCounted


static func wait(frame: Signal, count: int) -> void:
	for i in count:
		await frame
