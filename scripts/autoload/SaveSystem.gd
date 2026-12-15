extends Node

const PATH := "user://malek_wars_save.json"
const PATH_TMP := "user://malek_wars_save.tmp"
const PATH_BAK := "user://malek_wars_save.bak"
var _autosave_acc := 0.0


func _process(delta: float) -> void:
	GameState.tick(delta)
	_autosave_acc += delta
	if _autosave_acc >= 30.0:
		_autosave_acc = 0.0
		save_game()


func load_game() -> void:
	var data: Variant = _read_json(PATH)
	var recovered_from_backup := false
	if typeof(data) != TYPE_DICTIONARY:
		data = _read_json(PATH_BAK)
		if typeof(data) == TYPE_DICTIONARY:
			recovered_from_backup = true
			push_warning("ملف الحفظ الأساسي غير صالح؛ جارٍ الاستعادة من النسخة الاحتياطية.")
		else:
			GameState.reset_new_game()
			save_game()
			return
	GameState.apply_save(data)
	GameState.apply_offline_progress()
	if recovered_from_backup and FileAccess.file_exists(PATH):
		var remove_error := DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
		if remove_error != OK:
			push_warning("تعذر إزالة ملف الحفظ التالف قبل الاستعادة (رمز الخطأ %d)." % remove_error)
	save_game()


func _read_json(p: String) -> Variant:
	if not FileAccess.file_exists(p):
		return null
	# JSON.parse_string() logs malformed user data as an engine ERROR even when
	# corruption is expected and handled. Use the parser API so invalid saves
	# return null quietly and can fall back to the verified backup.
	var parser := JSON.new()
	var parse_error := parser.parse(FileAccess.get_file_as_string(p))
	if parse_error != OK:
		return null
	return parser.data


func _is_valid_save_file(p: String) -> bool:
	return typeof(_read_json(p)) == TYPE_DICTIONARY


func _remove_if_exists(p: String) -> bool:
	if not FileAccess.file_exists(p):
		return true
	var err := DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	if err != OK:
		push_warning("تعذر حذف الملف %s (رمز الخطأ %d)." % [p, err])
		return false
	return true


func save_game() -> void:
	# load_game saves once offline progress and its signals are fully applied.
	# A quest/tutorial callback must not write a partially processed window.
	if GameState._offline_processing:
		return
	GameState.last_tick_unix = GameState.now()
	GameState.settings["lang"] = "ar"
	var txt := JSON.stringify(GameState.to_save())
	var f := FileAccess.open(PATH_TMP, FileAccess.WRITE)
	if f == null:
		push_warning("تعذر فتح ملف الحفظ المؤقت: %s" % FileAccess.get_open_error())
		return
	f.store_string(txt)
	f.flush()
	var write_error := f.get_error()
	f.close()
	if write_error != OK:
		push_warning("فشلت كتابة ملف الحفظ المؤقت (رمز الخطأ %d)." % write_error)
		_remove_if_exists(PATH_TMP)
		return
	if not _is_valid_save_file(PATH_TMP):
		push_warning("ملف الحفظ المؤقت غير مكتمل أو غير صالح؛ تم إلغاء الاستبدال.")
		_remove_if_exists(PATH_TMP)
		return

	# Never replace a known-good backup with a corrupt primary save during recovery.
	if _is_valid_save_file(PATH):
		if not _remove_if_exists(PATH_BAK):
			push_warning("تعذر تجهيز النسخة الاحتياطية؛ تم الاحتفاظ بالحفظ الحالي.")
			_remove_if_exists(PATH_TMP)
			return
		var copy_error := DirAccess.copy_absolute(
			ProjectSettings.globalize_path(PATH),
			ProjectSettings.globalize_path(PATH_BAK)
		)
		if copy_error != OK or not _is_valid_save_file(PATH_BAK):
			push_warning("تعذر تأمين نسخة احتياطية صالحة؛ تم الاحتفاظ بالحفظ الحالي.")
			_remove_if_exists(PATH_TMP)
			return

	# The previous primary is now safely backed up (when valid), so remove it
	# before renaming. This avoids platform-specific rename-over-existing failures.
	if FileAccess.file_exists(PATH):
		var remove_primary_error := DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
		if remove_primary_error != OK:
			push_warning("تعذر استبدال ملف الحفظ الحالي (رمز الخطأ %d)." % remove_primary_error)
			_remove_if_exists(PATH_TMP)
			return

	var rename_error := DirAccess.rename_absolute(
		ProjectSettings.globalize_path(PATH_TMP),
		ProjectSettings.globalize_path(PATH)
	)
	if rename_error != OK:
		push_warning("تعذر اعتماد ملف الحفظ الجديد (رمز الخطأ %d)." % rename_error)
		_remove_if_exists(PATH_TMP)
		if not FileAccess.file_exists(PATH) and _is_valid_save_file(PATH_BAK):
			var restore_error := DirAccess.copy_absolute(
				ProjectSettings.globalize_path(PATH_BAK),
				ProjectSettings.globalize_path(PATH)
			)
			if restore_error != OK:
				push_error("تعذرت استعادة ملف الحفظ الاحتياطي (رمز الخطأ %d)." % restore_error)
		return
	if not _is_valid_save_file(PATH):
		push_error("فشل التحقق من ملف الحفظ بعد الاستبدال.")
		if _is_valid_save_file(PATH_BAK):
			_remove_if_exists(PATH)
			var restore_error := DirAccess.copy_absolute(
				ProjectSettings.globalize_path(PATH_BAK),
				ProjectSettings.globalize_path(PATH)
			)
			if restore_error != OK:
				push_error("تعذرت استعادة النسخة الاحتياطية بعد فشل التحقق (رمز الخطأ %d)." % restore_error)


func wipe() -> void:
	# Remove every generation so an old backup cannot silently resurrect wiped progress.
	var removed := _remove_if_exists(PATH)
	removed = _remove_if_exists(PATH_TMP) and removed
	removed = _remove_if_exists(PATH_BAK) and removed
	if not removed:
		push_error("تعذر مسح جميع ملفات الحفظ؛ أُلغي إنشاء حفظ جديد لتجنب استعادة بيانات قديمة.")
		return
	GameState.reset_new_game()
	save_game()
