extends Node

const PATH := "user://malek_wars_save.json"
const PATH_TMP := "user://malek_wars_save.tmp"
const PATH_BAK := "user://malek_wars_save.bak"
const SAVE_DEBOUNCE_SECONDS := 0.5
var _autosave_acc := 0.0
var _save_dirty := false
var _save_debounce := 0.0
# Non-empty only when loading would destroy unreadable or newer progress.
var load_error := ""


func _process(delta: float) -> void:
	if load_error != "":
		return
	GameState.tick(delta)
	_autosave_acc += delta
	if _autosave_acc >= 30.0:
		_autosave_acc = 0.0
		save_game()
	if _save_dirty:
		_save_debounce = maxf(0.0, _save_debounce - delta)
		if _save_debounce <= 0.0 and not GameState._offline_processing:
			save_game()


func request_save(immediate := false) -> void:
	_save_dirty = true
	_save_debounce = SAVE_DEBOUNCE_SECONDS
	if immediate and not GameState._offline_processing:
		save_game()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_CLOSE_REQUEST]:
		if load_error == "" and not GameState._offline_processing:
			save_game()


func load_game() -> void:
	load_error = ""
	var data: Variant = _read_json(PATH)
	var recovered_from_backup := false
	# A newer release may legitimately have a schema this build cannot parse.
	# Detect its version before structural validation or backup recovery could
	# replace the newer primary with an older (but otherwise valid) backup.
	if _is_newer_save(data):
		_block_newer_save()
		return
	if not _is_loadable_data(data):
		data = _read_json(PATH_BAK)
		if _is_newer_save(data):
			_block_newer_save()
			return
		if _is_loadable_data(data):
			recovered_from_backup = true
			push_warning("ملف الحفظ الأساسي غير صالح؛ جارٍ الاستعادة من النسخة الاحتياطية.")
		else:
			if FileAccess.file_exists(PATH) or FileAccess.file_exists(PATH_BAK):
				load_error = "تعذر قراءة الحفظ والنسخة الاحتياطية. حُفظت الملفات دون تغيير؛ استعد نسخة سليمة ثم أعد تشغيل اللعبة."
				push_warning(load_error)
				return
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


func _is_newer_save(data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var version: Variant = data.get("version", 1)
	return typeof(version) in [TYPE_INT, TYPE_FLOAT] and float(version) > float(GameState.SAVE_VERSION)


func _block_newer_save() -> void:
	load_error = "هذا الحفظ من إصدار أحدث. لم تُغيّر ملفاته؛ حدّث اللعبة قبل المتابعة."
	push_warning(load_error)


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


func _is_loadable_data(data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	# Older saves can omit fields, but present collections must have the types
	# expected by apply_save. A syntactically valid JSON object can still be
	# damaged; reject it before replacing a known-good backup.
	for key in ["resources", "buildings", "army", "wounded", "training", "heroes_state", "research_lv", "researching", "campaign_stars", "occupied", "army_away", "settings", "prod_frac", "quest_claimed", "daily_claimed", "world_resource_stock", "world_bounty_next_at", "ai_diplomacy", "world_raid", "building_layout", "kingdom_nodes_state"]:
		if data.has(key) and typeof(data[key]) != TYPE_DICTIONARY:
			return false
	for key in ["selected_heroes", "inventory", "marches"]:
		if data.has(key) and typeof(data[key]) != TYPE_ARRAY:
			return false
	for key in ["farm_state", "mine_progress", "worker_stock", "worker_cargo"]:
		if data.has(key) and typeof(data[key]) != TYPE_DICTIONARY:
			return false
	for key in ["planted_at", "grow_seconds"]:
		if data.get("farm_state", {}).has(key) and typeof(data["farm_state"][key]) not in [TYPE_INT, TYPE_FLOAT]:
			return false
	for value in data.get("mine_progress", {}).values():
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
			return false
	for key in ["worker_stock", "worker_cargo"]:
		for value in data.get(key, {}).values():
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or float(value) < 0:
				return false
	for key in ["buildings", "heroes_state"]:
		for id in data.get(key, {}):
			if typeof(data[key][id]) != TYPE_DICTIONARY:
				return false
	# A moved building is a plain {"x", "z"} pair; anything else is corruption.
	if data.has("bridges"):
		if not data.bridges is Dictionary or BridgeRules.clean(data.bridges).size() != data.bridges.size():
			return false
	for id in data.get("building_layout", {}):
		var placed: Variant = data["building_layout"][id]
		if typeof(placed) != TYPE_DICTIONARY:
			return false
		for axis in ["x", "z", "yaw"]:
			if placed.has(axis) and typeof(placed[axis]) not in [TYPE_INT, TYPE_FLOAT]:
				return false
	# A harvested node is a {"state", "regrow_at"} pair with a real stamp.
	for id in data.get("kingdom_nodes_state", {}):
		var node: Variant = data["kingdom_nodes_state"][id]
		if typeof(node) != TYPE_DICTIONARY:
			return false
		var stamp: Variant = (node as Dictionary).get("regrow_at", 0.0)
		if typeof(stamp) not in [TYPE_INT, TYPE_FLOAT]:
			return false
		for axis in ["x", "z", "cycle"]:
			if node.has(axis) and (typeof(node[axis]) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(node[axis]))):
				return false
	for id in data.get("heroes_state", {}):
		var hero: Dictionary = data["heroes_state"][id]
		if hero.has("gear") and typeof(hero["gear"]) != TYPE_DICTIONARY:
			return false
	if data.has("world_raid_next_at") and typeof(data["world_raid_next_at"]) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	if data.has("world_raid_sequence") and (typeof(data["world_raid_sequence"]) not in [TYPE_INT, TYPE_FLOAT] or float(data["world_raid_sequence"]) < 0.0 or float(data["world_raid_sequence"]) != floor(float(data["world_raid_sequence"]))):
		return false
	for deadline in data.get("world_bounty_next_at", {}).values():
		if typeof(deadline) not in [TYPE_INT, TYPE_FLOAT] or float(deadline) < 0.0:
			return false
	var raid: Dictionary = data.get("world_raid", {})
	for key in ["enemy", "reward"]:
		if raid.has(key) and typeof(raid[key]) != TYPE_DICTIONARY:
			return false
	for key in ["arrive"]:
		if raid.has(key) and typeof(raid[key]) not in [TYPE_INT, TYPE_FLOAT]:
			return false
	var diplomacy: Dictionary = data.get("ai_diplomacy", {})
	if diplomacy.has("partner") and typeof(diplomacy["partner"]) != TYPE_STRING:
		return false
	if diplomacy.has("next_trade") and typeof(diplomacy["next_trade"]) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	if diplomacy.has("trust"):
		if typeof(diplomacy["trust"]) != TYPE_DICTIONARY:
			return false
		for value in diplomacy["trust"].values():
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or float(value) < 0.0 or float(value) > 6.0:
				return false
	for stock in data.get("world_resource_stock", {}).values():
		if typeof(stock) != TYPE_DICTIONARY or (stock.has("remaining") and typeof(stock["remaining"]) != TYPE_DICTIONARY):
			return false
	for march in data.get("marches", []):
		if typeof(march) != TYPE_DICTIONARY:
			return false
		for key in ["army", "cargo"]:
			if march.has(key) and typeof(march[key]) != TYPE_DICTIONARY:
				return false
		if march.has("heroes") and typeof(march["heroes"]) != TYPE_ARRAY:
			return false
		var status := str(march.get("status", ""))
		if status in ["gathering", "returning"]:
			if not march.has("cargo") or typeof(march["cargo"]) != TYPE_DICTIONARY:
				return false
			for key in ["return_depart", "return_arrive"]:
				if not march.has(key) or typeof(march[key]) not in [TYPE_INT, TYPE_FLOAT]:
					return false
			if status == "gathering" and (not march.has("gather_finish") or typeof(march["gather_finish"]) not in [TYPE_INT, TYPE_FLOAT]):
				return false
	return true


func _is_valid_save_file(p: String) -> bool:
	return _is_loadable_data(_read_json(p))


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
	if load_error != "" or GameState._offline_processing:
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
		return
	_save_dirty = false


func wipe() -> void:
	# Remove every generation so an old backup cannot silently resurrect wiped progress.
	var removed := _remove_if_exists(PATH)
	removed = _remove_if_exists(PATH_TMP) and removed
	removed = _remove_if_exists(PATH_BAK) and removed
	if not removed:
		push_error("تعذر مسح جميع ملفات الحفظ؛ أُلغي إنشاء حفظ جديد لتجنب استعادة بيانات قديمة.")
		return
	load_error = ""
	GameState.reset_new_game()
	save_game()
