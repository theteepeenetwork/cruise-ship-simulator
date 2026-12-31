extends RefCounted
# Cruise Shipulator - save games: one JSON file per slot in user://.
# Static helpers only; the game decides what goes in the Dictionary (each stateful module
# has save_state() / load_state() for its share). Everything written must be JSON-safe:
# String keys, and numbers, Strings, bools, Arrays and Dictionaries for values. JSON hands
# every number back as a float, so cast with int() on the way in. The cell helpers at the
# bottom turn Vector2i grid cells into [x, y] pairs and back.
# Use it with:  const SaveGame = preload("res://scripts/savegame.gd")

const VERSION := 1


static var stem := "user://save_"      # the voyage playtest points this at a folder of its own, so it never touches a real save


# Slots from KEPT up are the copies made when a ship is retired (scripts/hall.gd): retired_1.json, retired_2.json and so
# on, beside the saves. Nothing writes to one twice: write_kept() takes the next number that has never been used, and
# write() will not go over one that is there.
const KEPT := 1000
const KEPT_MOST := 999


static func path(slot: int) -> String:
	if slot >= KEPT:
		return "%sretired_%d.json" % [stem.trim_suffix("save_"), slot - KEPT + 1]
	return "%s%d.json" % [stem, slot]


# The copies there are, oldest first, as slot numbers.
static func kept() -> Array:
	var out: Array = []
	var dir := DirAccess.open(path(KEPT).get_base_dir())
	if dir == null:
		return out
	for f in dir.get_files():
		var n: String = f.trim_prefix("retired_").trim_suffix(".json")
		if f == "retired_%d.json" % int(n) and int(n) >= 1 and int(n) <= KEPT_MOST:      # not retired_07.json, which nothing here would find again
			out.append(KEPT + int(n) - 1)
	out.sort()
	return out


# Is there anything at all of that name, a folder included?
static func taken(slot: int) -> bool:
	return exists(slot) or DirAccess.dir_exists_absolute(path(slot))


# Writes a copy to a file of its own and reads it back. The slot it went to, or -1 if there is no copy to rely on.
# after: the last slot the Hall of Ships knows of, so that a number whose file has been deleted is not given to another ship.
static func write_kept(data: Dictionary, after: int = 0) -> int:
	var have: Array = kept()
	var slot: int = maxi(KEPT, maxi(after, KEPT - 1 if have.is_empty() else int(have[-1])) + 1)
	while slot < KEPT + KEPT_MOST and taken(slot):
		slot += 1
	if slot >= KEPT + KEPT_MOST:      # somebody has been numbering them by hand: the first gap will do
		slot = KEPT
		while slot < KEPT + KEPT_MOST and taken(slot):
			slot += 1
	if slot >= KEPT + KEPT_MOST or not write(slot, data):
		return -1
	var back: Dictionary = read(slot)
	back.erase("version")
	back.erase("saved_at")
	var meant = JSON.parse_string(JSON.stringify(data))
	if meant is Dictionary and JSON.stringify(back) == JSON.stringify(meant):
		return slot
	remove(slot)      # what this wrote a moment ago is not what it was given: no use to anybody
	return -1


# Where write() puts the new save before it replaces the old one.
static func _tmp_path(slot: int) -> String:
	return path(slot) + ".tmp"


# Writes a copy of `data` plus "version" and "saved_at" ("2026-12-19 14:02:33").
# False if the file could not be written.
# Atomic: the text goes to a temporary file beside the save, which is renamed over the save
# only once it is complete, so a crash or a full disk part-way cannot spoil the save that
# is already there.
static func write(slot: int, data: Dictionary) -> bool:
	if slot >= KEPT and exists(slot):
		return false
	var out: Dictionary = data.duplicate(true)
	out["version"] = VERSION
	out["saved_at"] = Time.get_datetime_string_from_system(false, true)
	var text: String = JSON.stringify(out, "\t")
	var tmp: String = _tmp_path(slot)
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	var ok: bool = f.store_string(text)
	f.flush()
	if f.get_error() != OK:
		ok = false
	f.close()
	if ok:
		ok = DirAccess.rename_absolute(tmp, path(slot)) == OK
	if not ok and FileAccess.file_exists(tmp):
		DirAccess.remove_absolute(tmp)
	return ok


# The saved Dictionary, or {} if there is no file, it is not JSON, it is not a Dictionary, or
# its "version" is missing, not a number, or newer than this game understands (> VERSION).
static func read(slot: int) -> Dictionary:
	if not exists(slot):
		return {}
	var f := FileAccess.open(path(slot), FileAccess.READ)
	if f == null:
		return {}
	var text: String = f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		return {}
	var v = json.data
	if v is Dictionary:
		var d: Dictionary = v
		var version = d.get("version")
		if not (version is float or version is int):
			return {}
		if float(version) > float(VERSION):
			return {}
		return d
	return {}


static func exists(slot: int) -> bool:
	return FileAccess.file_exists(path(slot))


static func remove(slot: int) -> void:
	if exists(slot):
		DirAccess.remove_absolute(path(slot))


static func _money(v: float) -> String:
	var s := str(int(round(absf(v))))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-$" if v < -0.5 else "$") + s + out


# One short line for a menu, from the optional keys "voyage", "money" and "saved_at":
# "Cruise 7, $12,340, saved 2026-12-19 14:02". "Empty" when there is no save (or it cannot
# be read); "Saved game" when it has none of the three keys.
static func summary(slot: int) -> String:
	var d: Dictionary = read(slot)
	if d.is_empty():
		return "Unreadable (damaged, or from a newer version)" if exists(slot) else "Empty"
	var parts: Array = []
	var voyage = d.get("voyage")
	if voyage is float or voyage is int:
		parts.append("Cruise %d" % int(voyage))
	var money = d.get("money")
	if money is float or money is int:
		parts.append(_money(float(money)))
	var at = d.get("saved_at")
	if at is String and at != "":
		var when: String = at
		parts.append("saved " + when.substr(0, 16))      # drop the seconds
	if parts.is_empty():
		return "Saved game"
	return ", ".join(PackedStringArray(parts))


# ---------------------------------------------------------------- grid cells
static func cell_to(v: Vector2i) -> Array:
	return [v.x, v.y]


# [x, y] (ints or the floats JSON makes of them) back to a Vector2i. Anything else is (0, 0).
static func cell_from(a) -> Vector2i:
	if a is Vector2i:
		return a
	if not (a is Array) or a.size() < 2:
		return Vector2i.ZERO
	var x = a[0]
	var y = a[1]
	if not (x is float or x is int) or not (y is float or y is int):
		return Vector2i.ZERO
	return Vector2i(int(roundf(float(x))), int(roundf(float(y))))


# An Array of Vector2i (a Dictionary's keys(), say) as an Array of [x, y] pairs.
static func cells_to(keys: Array) -> Array:
	var out: Array = []
	for k in keys:
		var v: Vector2i = k
		out.append(cell_to(v))
	return out


# An Array of [x, y] pairs back to an Array of Vector2i.
static func cells_from(a: Array) -> Array:
	var out: Array = []
	for c in a:
		out.append(cell_from(c))
	return out
