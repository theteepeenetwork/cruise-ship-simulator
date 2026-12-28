extends SceneTree
# Headless test for scripts/roster.gd: the applicants, their portraits, spare names and pace.
# Run:  godot --headless --path . -s tests/test_roster.gd

const Roster = preload("res://scripts/roster.gd")

var failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func _init() -> void:
	var c: Array = Roster.candidates()
	check(c.size() == 40, "40 applicants on the quay (%d)" % c.size())
	check(c.filter(func(a): return a["job"] == "steward").size() == 25, "25 of them stewards")
	check(c.filter(func(a): return a["job"] == "cleaner").size() == 15, "15 of them cleaners")
	var seen := {}
	var faces := 0
	var pace_sum := 0
	for a in c:
		seen[a["name"]] = true
		pace_sum += int(a["pace"])
		if FileAccess.file_exists("res://assets/portraits/%s.png" % a["face"]):
			faces += 1
	check(seen.size() == 40, "every applicant has a different name")
	check(faces == 40, "every applicant has a portrait file (%d)" % faces)
	check(pace_sum >= 100 and pace_sum <= 140, "average pace is near the middle (total %d of 40 x 3 = 120)" % pace_sum)
	var clash := 0
	for i in 120:
		var n: String = Roster.spare_name(i)
		if seen.has(n):
			clash += 1
		seen[n] = true
	check(clash == 0 and seen.size() == 160, "120 spare names, all different from each other and the applicants")
	for i in 60:
		var nc: Dictionary = Roster.newcomer(i, "steward")
		if seen.has(nc["name"]):
			clash += 1
		seen[nc["name"]] = true
	check(clash == 0, "60 newcomers have names nobody else has")
	check(Roster.pace_from_speed(66.0) == 2 and Roster.pace_from_speed(72.0) == 3 and Roster.pace_from_speed(78.0) == 4, "old walking speeds map to 2, 3 and 4 shoes")
	var mean := 0.0
	for s in Roster.PACE_SPEED:
		mean += s / 5.0
	check(is_equal_approx(mean, 72.0), "the five paces average the old speed, 72")
	var wages := {"steward": 60.0, "cleaner": 45.0}
	check(Roster.clean("junk", wages).is_empty() and Roster.clean({"job": "pirate"}, wages).is_empty(), "rubbish in a save file is refused")
	var ok: Dictionary = Roster.clean({"name": "A B", "job": "cleaner", "pace": 99.0, "face": "../x"}, wages)
	check(ok["pace"] == 5 and Roster.portrait(str(ok["face"])) == null, "a silly pace is clamped and an odd face path opens nothing")
	print("ROSTER: %s" % ("PASS" if failed == 0 else "FAIL (%d)" % failed))
	quit()
