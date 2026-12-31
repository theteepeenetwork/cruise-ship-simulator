extends SceneTree
# Headless test for the parts of The Next Ship that need no ship: the table of hulls (scripts/hulls.gd), the files the
# copies go in (scripts/savegame.gd), what the Hall makes of a file full of rubbish (scripts/hall.gd), and that every hull
# has colours of her own (scripts/hull_art.gd). The rest is in the game's own self-tests ("HULL TEST", "HANDOVER TEST" and
# "HALL TEST", --autotest --savetest: scripts/hall_tests.gd).
# Run:  godot --headless --path . -s tests/test_hulls.gd

const Hulls = preload("res://scripts/hulls.gd")
const Hall = preload("res://scripts/hall.gd")
const HullArt = preload("res://scripts/hull_art.gd")
const Refit = preload("res://scripts/refit.gd")
const SaveGame = preload("res://scripts/savegame.gd")

const FOLDER := "user://hullsuite"

var failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func sweep() -> void:
	var dir := DirAccess.open(FOLDER)
	if dir != null:
		for f in dir.get_files():
			dir.remove(f)


func _init() -> void:
	# ---------------------------------------------------------------- the table
	var plain: Dictionary = Hulls.find("")
	var same := true
	for k in Hulls.PLAIN:
		same = same and plain[k] == Hulls.PLAIN[k]
	check(same and Hulls.FOR_SALE.size() == 3 and not Hulls.FOR_SALE.has(""), "the first ship is plain in everything, and is not for sale")
	for id in Hulls.FOR_SALE:
		var h: Dictionary = Hulls.find(id)
		var known := true
		for k in Hulls.TABLE[id]:
			known = known and (Hulls.PLAIN.has(k) or ["name", "kind", "gives", "takes", "line", "no_deck"].has(k))
		check(known and h["name"] != "" and h["line"] != "" and (h["gives"] as Array).size() == 2 and (h["takes"] as Array).size() >= 2 and (h["takes"] as Array).size() <= 3, "%s: two things given, two or three taken, and no key the game does not know" % h["name"])
		check(HullArt.PAINT.has(id) and HullArt.PAINT[id].size() == 5 and h["rep"] >= 60.0 and bool(h["second_deck"]) != h.has("no_deck"), "%s has her colours, and words for a deck she cannot have" % h["name"])
	check(Hulls.known("titanic") == "" and Hulls.known(7) == "" and Hulls.known(null) == "" and Hulls.title("titanic") == "Adequate" and Hulls.known("grimsby") == "grimsby", "a hull nobody knows is the first ship")
	var r = Refit.new()
	var top: int = r.max_level("lifeboats")
	Hulls.fit(r, "duchess")
	check(r.max_level("lifeboats") == 3 and r.value_at("lifeboats", r.max_level("lifeboats")) == 110.0 and not r.capped("lifeboats"), "the Duchess's lifeboats stop at 110 seats")
	r.max_all()
	check(r.level("lifeboats") == 3 and r.capped("lifeboats") and r.next_cost("lifeboats") == -1.0 and not r.capped("engines"), "and fully fitted she is capped there and nowhere else")
	Hulls.fit(r, "")
	check(r.max_level("lifeboats") == top and not r.is_maxed("lifeboats"), "the first ship's do not")
	check(Hulls.draw_of("reluctant", ["sangria_sands"]) == 0.75 and Hulls.draw_of("reluctant", ["toga_major"]) == 1.0 and is_equal_approx(Hulls.draw_of("reluctant", ["sangria_sands", "toga_major"]), 0.875) and Hulls.draw_of("", ["sangria_sands"]) == 1.0, "tropical calls count for their share of the calls, and only against the icebreaker")
	check(Hulls.port_note("reluctant", "fjords") != "" and Hulls.port_note("reluctant", "tropics") != "" and Hulls.port_note("reluctant", "ruins") == "" and Hulls.port_note("", "fjords") == "" and Hulls.port_note("", "") == "", "the planner's note, where there is one")

	# ---------------------------------------------------------------- the files the copies go in
	var stem: String = SaveGame.stem
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))
	SaveGame.stem = FOLDER + "/save_"
	sweep()
	check(SaveGame.kept().is_empty(), "no copies to begin with")
	var a: int = SaveGame.write_kept({"money": 1.5, "ship": ["a", 2]})
	var b: int = SaveGame.write_kept({"money": 2.0})
	check(a == SaveGame.KEPT and b == a + 1 and SaveGame.path(a) == FOLDER + "/retired_1.json" and SaveGame.kept() == [a, b], "each goes to the next number")
	check(not SaveGame.write(a, {"money": 9.0}) and float(SaveGame.read(a)["money"]) == 1.5, "and nothing is written over one")
	SaveGame.remove(a)
	check(SaveGame.write_kept({"money": 3.0}) == b + 1 and SaveGame.kept() == [b, b + 1], "a number is not used again while a later one is there")
	for odd in ["retired_x.json", "retired_0.json", "retired_-3.json", "retired_4.txt"]:
		var f := FileAccess.open(FOLDER + "/" + odd, FileAccess.WRITE)
		f.store_string("{}")
		f.close()
	check(SaveGame.kept() == [b, b + 1], "files that are not copies are not listed")
	for odd in ["retired_07.json", "retired_+8.json", "retired_9 .json"]:
		var f := FileAccess.open(FOLDER + "/" + odd, FileAccess.WRITE)
		f.store_string("{}")
		f.close()
	check(SaveGame.kept() == [b, b + 1], "nor is a number written in some other way: nothing could load it")
	SaveGame.remove(b + 1)
	check(SaveGame.write_kept({"money": 3.0}, b + 1) == b + 2, "a deleted copy's number is not given away while the Hall remembers it")
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(SaveGame.path(b + 3)))
	check(SaveGame.write_kept({"money": 3.0}) == b + 4, "a folder in the way is stepped over")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path(b + 3)))
	var last := FileAccess.open(FOLDER + "/retired_999.json", FileAccess.WRITE)
	last.store_string("{}")
	last.close()
	check(SaveGame.write_kept({"money": 3.0}) == SaveGame.KEPT, "and past the last number the first gap is used")
	check(SaveGame.write(1, {"money": 4.0}) and SaveGame.write(1, {"money": 5.0}) and float(SaveGame.read(1)["money"]) == 5.0, "the ordinary slots are as they were")
	SaveGame.stem = FOLDER + "/nowhere/at/all/save_"
	check(SaveGame.write_kept({"money": 1.0}) == -1, "a folder that is not there: no copy, and it says so")
	SaveGame.stem = FOLDER + "/save_"
	sweep()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FOLDER))
	SaveGame.stem = stem

	# ---------------------------------------------------------------- the Hall
	var hall = Hall.new()
	for junk in [{}, {"ships": 4, "best": [], "most": "x", "gift": "yes", "had": {}}, {"ships": [1, null, "she"], "most": 900, "best": -50}]:
		hall.load_state(junk)
		check(hall.ships.is_empty() and hall.best == -1.0 and hall.most >= 1 and hall.most <= 5 and not hall.gift and hall.had.is_empty(), "rubbish leaves an empty Hall: %s" % str(junk))
	hall.load_state({"ships": [{"hull": "duchess", "rating": 91.5, "stars": 5, "cruises": 30, "seats": 110, "pennants": ["net", 3], "copy": 1000}], "best": 70.0, "most": 3, "gift": false, "had": ["net"]})
	var again = Hall.new()
	again.load_state(JSON.parse_string(JSON.stringify(hall.save_state())))
	check(JSON.stringify(again.save_state()) == JSON.stringify(hall.save_state()) and again.ships[0]["pennants"] == ["net"], "what is saved comes back the same")
	check(again.owed() and again.start_rep("duchess") == 75.0 and again.start_rep("grimsby") == 65.0, "five stars in the Hall: five points for the next")
	again.gift = true
	check(not again.owed() and again.start_rep("duchess") == 70.0, "once")
	check(Hall.money(750000.0) == "$750,000" and Hall.money(0.2) == "$1" and Hall.money(-1234.0) == "-$1,234", "money, rounded so that nobody is told they are $0 short")

	print("HULLS: PASS" if failed == 0 else "HULLS: FAIL (%d)" % failed)
	quit(0 if failed == 0 else 1)
