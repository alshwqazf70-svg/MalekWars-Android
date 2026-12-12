class_name SaveData
extends RefCounted

const VERSION := 1
const PATH := "user://malek_wars_save.json"


static func write_dict(data: Dictionary) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


static func read_dict() -> Dictionary:
	if not FileAccess.file_exists(PATH):
		return {}
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(PATH)) != OK:
		return {}
	var parsed: Variant = j.data
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed
