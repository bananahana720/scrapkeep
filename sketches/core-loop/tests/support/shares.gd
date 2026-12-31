extends RefCounted

# One long test told over several files, so that each stays under the runner's limit. The first file holds the test and
# names them all; every other extends it, says its own limit and nothing else. Which file runs decides the share.
const TESTS := "res://tests/"


# The name a test's verdict goes by: its own file's, not that of the file it extends.
static func suite(test: Object) -> String:
	return (test.get_script() as Script).resource_path.get_file().get_basename()


static func mine(test: Object, files: Array) -> int:
	return files.find(suite(test))


# The shares nobody runs. A file that went missing takes its checks along without a word.
static func missing(files: Array) -> Array:
	return files.filter(func(file: String) -> bool: return not FileAccess.file_exists(TESTS + file + ".gd"))
