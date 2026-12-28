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
	# Traits, stripes and pay rises.
	var jobs_ok := true
	var with_trait := 0
	for a in c:
		var tr: String = a["trait"]
		if tr != "":
			with_trait += 1
			jobs_ok = jobs_ok and Roster.TRAITS.has(tr) and str(Roster.TRAITS[tr].get("job", a["job"])) == a["job"]
		jobs_ok = jobs_ok and tr == Roster.trait_of(a["name"], a["job"])
	check(jobs_ok, "every trait suits the job and is the same each time it is asked for")
	check(with_trait >= 16 and with_trait <= 34, "roughly six in ten applicants have a trait (%d of 40)" % with_trait)
	var notes_ok := true
	for id in Roster.TRAITS:
		notes_ok = notes_ok and Roster.trait_name(id).length() <= 18 and Roster.trait_note(id).ends_with(".")
	check(notes_ok and Roster.trait_name("") == "Nothing to declare" and Roster.trait_note("nonsense") == "", "every trait has a short name and a note, and no trait reads sensibly")
	check(Roster.trait_num("tireless", "drain", 1.0) < 1.0 and Roster.trait_num("napper", "drain", 1.0) > 1.0 and Roster.trait_num("", "drain", 1.0) == 1.0 and Roster.trait_num("charmer", "drain", 1.0) == 1.0, "a trait changes only what it says it does")
	check(Roster.stripes_for(0) == 0 and Roster.stripes_for(2) == 0 and Roster.stripes_for(3) == 1 and Roster.stripes_for(8) == 2 and Roster.stripes_for(40) == 3, "a stripe every 3 cruises, 3 at most")
	check(Roster.raise_for(60.0) == 6.0 and Roster.raise_for(45.0) == 5.0, "a rise is a tenth of the starting wage: $6 and $5")
	var old: Dictionary = Roster.clean({"name": "Nigel Haddock", "job": "steward", "pace": 3, "face": "nigel_haddock"}, wages)
	check(old["trait"] == Roster.trait_of("Nigel Haddock", "steward") and old["wage"] == 60.0 and old["trips"] == 0 and old["ask"] == 0.0, "crew from an older save start on the basic wage with no service")
	var odd: Dictionary = Roster.clean({"name": "A B", "job": "steward", "trait": "scrubber", "wage": 9999, "ask": -4, "trips": "lots", "waited": 2}, wages)
	check(odd["trait"] != "scrubber" and odd["wage"] == 180.0 and odd["ask"] == 0.0 and odd["trips"] == 0 and odd["waited"] == 2, "a cleaner's trait on a steward, a silly wage and a silly rise are all put right")
	print("ROSTER: %s" % ("PASS" if failed == 0 else "FAIL (%d)" % failed))
	quit()
