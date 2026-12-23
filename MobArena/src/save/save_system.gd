extends Node
## Crash-safe JSON persistence: write to a temp file, keep the previous good
## file as a backup, verify a checksum on load and fall back to the backup.

var path := "user://save.json"

func save_data(data: Dictionary) -> bool:
	var body := JSON.stringify(data)
	var wrapper := JSON.stringify({"v": 1, "sum": body.sha256_text(), "data": body})
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("Save failed: %s" % error_string(FileAccess.get_open_error()))
		return false
	f.store_string(wrapper)
	f.flush()
	f.close()
	# Only promote a good primary to backup; never overwrite it with a corrupt one.
	if not _read(path).is_empty():
		DirAccess.copy_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(tmp, path) == OK

func load_data() -> Dictionary:
	for p in [path, path + ".bak"]:
		var d := _read(p)
		if not d.is_empty():
			return d
	return {}

func erase() -> void:
	for p in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)

func _read(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var wrapper = _parse(FileAccess.get_file_as_string(p))
	if not (wrapper is Dictionary) or not wrapper.has("data"):
		return {}
	var body := str(wrapper["data"])
	if body.sha256_text() != str(wrapper.get("sum", "")):
		return {}
	var data = _parse(body)
	return data if data is Dictionary else {}

## JSON.new().parse keeps corrupt files from spamming engine errors.
func _parse(text: String):
	var j := JSON.new()
	return j.data if j.parse(text) == OK else null
