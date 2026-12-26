extends SceneTree
# How fast this computer runs plain script and a physics sweep: three fixed jobs, the best of nine each, in ms.


func _best(job: Callable) -> float:
	var best := INF
	for i in 9:
		var t := Time.get_ticks_usec()
		job.call()
		best = minf(best, (Time.get_ticks_usec() - t) / 1000.0)
	return best


func _initialize() -> void:
	print("script loop    %.1f" % _best(func():
		var _x := 0.0
		for i in 1000000: _x += sin(i) * 0.5))
	print("small calls    %.1f" % _best(func():
		var d := {}
		for i in 200000: d[i % 97] = _small(Vector3(i, 1, 2), d)))
	print("arrays         %.1f" % _best(func():
		var a := []
		for i in 200000: a.append(Vector3(i % 13, 0, i))
		a.sort_custom(func(p, q): return p.x < q.x)))
	print(OS.get_processor_name(), ", ", OS.get_processor_count(), " threads")
	quit()


func _small(v: Vector3, d: Dictionary) -> float:
	return v.length() + d.size()
