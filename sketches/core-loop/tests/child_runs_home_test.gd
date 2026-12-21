extends SceneTree

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")


func _initialize() -> void:
	if OS.get_cmdline_user_args().has("--child"):
		print("CHILD_UDATA=" + OS.get_user_data_dir())
		quit(0)
		return
	var t := T.new("child_runs_home_test")
	var sample := "/tmp/child-runs-home-sample"
	var env := ChildRuns.home_env(sample)
	var dict := ChildRuns.home_env_dict(sample)
	if OS.get_name() == "macOS":
		t.check("home_env includes HOME on macOS", env.has("HOME=" + sample.path_join("data")), str(env))
		t.eq("home_env_dict includes HOME on macOS", dict.get("HOME", ""), sample.path_join("data"))
	else:
		t.check("home_env sets XDG_DATA_HOME", env.has("XDG_DATA_HOME=" + sample.path_join("data")), str(env))
		t.eq("home_env_dict sets XDG_DATA_HOME", dict.get("XDG_DATA_HOME", ""), sample.path_join("data"))
	var parent_udata := OS.get_user_data_dir()
	var results := ChildRuns.run([{"script": "res://tests/child_runs_home_test.gd", "args": ["--child"]}], 30.0)
	var result: Dictionary = results[0]
	var child_udata := ""
	for line in String(result["log"]).split("\n"):
		if line.begins_with("CHILD_UDATA="):
			child_udata = line.trim_prefix("CHILD_UDATA=").strip_edges()
	t.check("unnamed ChildRuns job ran clean", result["code"] == 0 and not result["timed_out"], "code=%s timeout=%s" % [result["code"], result["timed_out"]])
	t.check("unnamed ChildRuns job gets an isolated user data dir", child_udata != "" and child_udata != parent_udata,
		"parent=%s child=%s" % [parent_udata, child_udata])
	var gb := 1024 * 1024 * 1024
	t.eq("children take at most half of the free memory", [ChildRuns.memory_ceiling(48 * gb), ChildRuns.memory_ceiling(13 * gb)], [24, 6])
	t.eq("a full machine still runs two children, and an unreadable one runs eight",
		[ChildRuns.memory_ceiling(gb), ChildRuns.memory_ceiling(-1)], [2, 8])
	var physical := int(OS.get_memory_info()["physical"])
	var free_b := ChildRuns.free_memory_b()
	t.check("free memory never counts swap", free_b > 0 and free_b <= physical, "%d of %d" % [free_b, physical])
	t.check("a crowd of jobs never takes more than half of the machine", ChildRuns.at_once(200) <= maxi(2, physical / 2 / gb),
		str(ChildRuns.at_once(200)))
	var temp_dir := parent_udata.path_join("tree-children-%d" % OS.get_process_id())
	t.check("tree-children temp dir is cleaned up", not DirAccess.dir_exists_absolute(temp_dir), temp_dir)
	var exact_sibling := parent_udata.rstrip("/") + "-sibling"
	DirAccess.make_dir_recursive_absolute(exact_sibling)
	var sibling_marker := exact_sibling.path_join("keep.txt")
	var f := FileAccess.open(sibling_marker, FileAccess.WRITE)
	if f != null:
		f.store_string("stay")
		f.close()
	ChildRuns.remove_tree(exact_sibling)
	t.check("remove_tree preserves sibling-prefix dir and marker",
		DirAccess.dir_exists_absolute(exact_sibling) and FileAccess.file_exists(sibling_marker), exact_sibling)
	DirAccess.remove_absolute(sibling_marker)
	DirAccess.remove_absolute(exact_sibling)

	DirAccess.make_dir_recursive_absolute(parent_udata)
	var root_marker := parent_udata.path_join("root-keep-%d.txt" % OS.get_process_id())
	var rf := FileAccess.open(root_marker, FileAccess.WRITE)
	if rf != null:
		rf.store_string("root")
		rf.close()
	ChildRuns.remove_tree(parent_udata)
	ChildRuns.remove_tree(parent_udata.rstrip("/") + "/")
	t.check("remove_tree preserves user_data_dir itself",
		DirAccess.dir_exists_absolute(parent_udata) and FileAccess.file_exists(root_marker), parent_udata)
	DirAccess.remove_absolute(root_marker)

	var valid_sub := parent_udata.path_join("rm-tree-valid-%d" % OS.get_process_id())
	var nested := valid_sub.path_join("nested")
	DirAccess.make_dir_recursive_absolute(nested)
	var nested_file := nested.path_join("item.txt")
	var nf := FileAccess.open(nested_file, FileAccess.WRITE)
	if nf != null:
		nf.store_string("gone")
		nf.close()
	ChildRuns.remove_tree(valid_sub)
	t.check("remove_tree removes valid subdirectory inside user_data_dir",
		not DirAccess.dir_exists_absolute(valid_sub), valid_sub)

	var ext_target := parent_udata.path_join("rm-tree-ext-%d" % OS.get_process_id())
	var ext_keep := ext_target.path_join("keep.txt")
	var host_dir := parent_udata.path_join("rm-tree-host-%d" % OS.get_process_id())
	var direct_link := parent_udata.path_join("rm-tree-link-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(ext_target)
	DirAccess.make_dir_recursive_absolute(host_dir)
	var ef := FileAccess.open(ext_keep, FileAccess.WRITE)
	if ef != null:
		ef.store_string("ext")
		ef.close()
	var ln_out := []
	if OS.execute("ln", ["-s", ext_target, host_dir.path_join("sub_link")], ln_out, true) == 0:
		ChildRuns.remove_tree(host_dir)
		t.check("remove_tree does not traverse symlinked subdir into external target",
			not DirAccess.dir_exists_absolute(host_dir) and FileAccess.file_exists(ext_keep), host_dir)
	if OS.execute("ln", ["-s", ext_target, direct_link], ln_out, true) == 0:
		ChildRuns.remove_tree(direct_link)
		t.check("remove_tree does not traverse direct symlink into external target",
			not DirAccess.dir_exists_absolute(direct_link) and FileAccess.file_exists(ext_keep), direct_link)
	ChildRuns.remove_tree(ext_target)
	quit(t.verdict())
