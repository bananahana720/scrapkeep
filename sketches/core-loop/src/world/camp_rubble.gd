extends "res://src/world/park/rubble.gd"

# The stones of Camp. They are read on a worker as soon as Camp is begun and hung up in one of its later pieces.


func read_ahead(map_id: String) -> void:
	set_process(false)
	var path := "res://assets/park/%s/rubble.bin" % map_id
	var into := _chunks
	_task = WorkerThreadPool.add_task(func() -> void: _read(path, into), false, "camp rubble")


func hang_up() -> void:
	name = "Rubble"
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	for chunk in _chunks:
		_hang(chunk)
	_chunks.clear()
