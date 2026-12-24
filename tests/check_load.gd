extends SceneTree
## Fails if any script or scene does not load:
## godot --headless --path . -s tests/check_load.gd

var _fails := 0
var _count := 0


func _init() -> void:
	# Autoload names are unknown while this script compiles; scripts loaded
	# after the first process frame do see them.
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	_scan("res://scripts", "gd")
	_scan("res://scenes", "tscn")
	if _count == 0:
		print("LOAD CHECK FAILED: nothing to check")
		quit(1)
		return
	if _fails > 0:
		print("LOAD CHECK FAILED: %d of %d" % [_fails, _count])
	else:
		print("LOAD CHECK PASSED: %d files" % _count)
	quit(1 if _fails > 0 else 0)


func _scan(dir: String, ext: String) -> void:
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() == ext:
			_check(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		_scan(dir.path_join(sub), ext)


func _check(path: String) -> void:
	_count += 1
	var res := load(path)
	var ok := false
	if res is Script:
		ok = (res as Script).can_instantiate()
	elif res is PackedScene:
		ok = (res as PackedScene).can_instantiate()
	if not ok:
		print("  FAIL ", path)
		_fails += 1
