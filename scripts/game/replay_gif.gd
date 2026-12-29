class_name ReplayGif
extends RefCounted
## Puts an encoded GIF where the player can find it: a download in the browser,
## a file in the user's data folder on PC, the share sheet on Android (the data
## folder is closed to other apps there).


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


static func can_share() -> bool:
	return OS.has_feature("android") and Engine.has_singleton("AndroidRuntime")


## Opens Android's share sheet for the file at `path` (absolute). Godot's own
## FileProvider covers user://, so no plugin and no permission is needed.
static func share(path: String) -> bool:
	if not can_share():
		return false
	var activity = Engine.get_singleton("AndroidRuntime").getActivity()
	var file_class = JavaClassWrapper.wrap("java.io.File")
	var provider = JavaClassWrapper.wrap("androidx.core.content.FileProvider")
	var intent_class = JavaClassWrapper.wrap("android.content.Intent")
	if activity == null or file_class == null or provider == null or intent_class == null:
		return false
	var uri = provider.getUriForFile(activity, str(activity.getPackageName()) + ".fileprovider", file_class.File(path))
	if uri == null or JavaClassWrapper.get_exception() != null:
		return false
	var intent = intent_class.Intent()
	intent.setAction(intent_class.ACTION_SEND)
	intent.setType("image/gif")
	intent.putExtra(intent_class.EXTRA_STREAM, uri)
	intent.addFlags(intent_class.FLAG_GRANT_READ_URI_PERMISSION)
	activity.startActivity(intent_class.createChooser(intent, "OpenHole"))
	return JavaClassWrapper.get_exception() == null
