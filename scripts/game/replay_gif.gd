class_name ReplayGif
extends RefCounted
## Puts an encoded GIF where the player can find it: a download in the browser,
## a file in the user's data folder on PC and Android.


## Returns the path (or the file name, on Web) that was written, or "".
static func save(bytes: PackedByteArray, file_name: String) -> String:
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(bytes, file_name, "image/gif")
		return file_name
	var dir := "user://exports"
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(file_name)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_buffer(bytes)
	f.close()
	return ProjectSettings.globalize_path(path)
