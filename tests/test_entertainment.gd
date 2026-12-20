extends SceneTree
# Headless test for scripts/entertainment.gd.
# Run:  godot --headless --path . -s tests/test_entertainment.gd

const Entertainment = preload("res://scripts/entertainment.gd")

var failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.006


# A crowd that is 60% one taste, with the rest spread evenly over all six.
func crowd(tag: String) -> Dictionary:
	var mix := {}
	for t in Entertainment.TASTES:
		mix[t] = 0.4 / float(Entertainment.TASTES.size())
	mix[tag] = float(mix[tag]) + 0.6
	return mix


func extreme_tag(act: Dictionary, best: bool) -> String:
	var w: Dictionary = act["tastes"]
	var pick := ""
	for t in Entertainment.TASTES:
		if pick == "" or (best and float(w[t]) > float(w[pick])) or (not best and float(w[t]) < float(w[pick])):
			pick = t
	return pick


func _init() -> void:
	var E = Entertainment
	var all: Array = E.acts()

	# ---------------------------------------------------------------- act data
	check(all.size() >= 10 and all.size() <= 14, "the roster has 10-14 acts (%d)" % all.size())
	check(E.TASTES.size() == 6 and E.TASTE_NAMES.size() == 6, "six taste tags, each with a display name")
	var ok := true
	var ids := {}
	var free_n := 0
	var rep_n := 0
	var sign_n := 0
	for a in all:
		var d: Dictionary = a
		for k in ["id", "name", "short", "desc", "fee", "quality", "joy", "gain", "price", "tastes",
				"noshow", "flop", "stale", "rep", "signing", "on_line", "flop_line", "noshow_line"]:
			if not d.has(k):
				ok = false
				print("      %s is missing %s" % [d.get("id", "?"), k])
		var id: String = d["id"]
		if ids.has(id) or id == "":
			ok = false
		ids[id] = true
		var w: Dictionary = d["tastes"]
		for t in E.TASTES:
			if not w.has(t) or float(w[t]) < 0.2 or float(w[t]) > 2.0:
				ok = false
				print("      %s has a bad weight for %s" % [id, t])
		if w.size() != E.TASTES.size():
			ok = false
		if str(d["name"]).length() > 30 or str(d["short"]).length() > 16 or str(d["desc"]).length() > 90:
			ok = false
			print("      %s has text too long for the panel" % id)
		for k in ["on_line", "flop_line", "noshow_line", "desc", "name"]:
			if str(d[k]).strip_edges() == "":
				ok = false
		var fee: float = d["fee"]
		var price: float = d["price"]
		var joy: float = d["joy"]
		var fail: float = float(d["noshow"]) + float(d["flop"])
		var stale: float = d["stale"]
		if fee <= 0.0 or price <= float(E.HOUSE["price"]) or joy <= float(E.HOUSE["joy"]):
			ok = false
			print("      %s is no better than the house band" % id)
		if fail <= 0.0 or fail > 0.3 or stale <= 0.0 or stale >= 1.0:
			ok = false
			print("      %s has odd reliability or staleness" % id)
		if float(d["rep"]) <= 0.0 and float(d["signing"]) <= 0.0:
			free_n += 1
		if float(d["rep"]) > 0.0:
			rep_n += 1
		if float(d["signing"]) > 0.0:
			sign_n += 1
	check(ok, "every act has all its keys, sane numbers, a weight for every taste and text that fits")
	check(free_n >= 5 and rep_n >= 2 and sign_n >= 2, "progression: %d acts free from the start, %d need reputation, %d need signing" % [free_n, rep_n, sign_n])
	check(E.get_act("bingo")["name"] == "Big Barry's Bingo Bonanza" and E.get_act("nope").is_empty(), "get_act finds acts by id and returns {} for strangers")
	check(E.act_ids().size() == all.size() and E.best_tastes("foam", 1) == ["party"], "act_ids lists them all; the foam party is for party people")
	check(float(E.HOUSE["joy"]) < 5.0 and float(E.HOUSE["price"]) < 18.0 and float(E.HOUSE["gain"]) < 1.0, "the house band is worse than today's theatre (joy 5, $18)")

	# ---------------------------------------------------------------- booking, clearing, fees
	var e = E.new()
	e.set_days(3)
	check(e.days == 3 and e.booked(1, 0) == "" and near(e.total_fees(), 0.0) and e.booked_count() == 0, "a new 3-day sheet is all house band and costs nothing")
	e.book(1, 0, "bingo")
	e.book(1, 1, "tribute")
	e.book(3, 1, "magic")
	check(e.booked(1, 0) == "bingo" and e.booked(1, 1) == "tribute" and e.booked(3, 1) == "magic" and e.booked(2, 0) == "", "book puts acts in slots (days are 1-based)")
	check(near(e.total_fees(), 30.0 + 85.0 + 75.0) and e.booked_count() == 3, "total_fees adds up the three fees ($%.0f)" % e.total_fees())
	check(near(e.fees_from(2), 75.0) and near(e.fees_from(1, 1), 160.0), "fees_from counts only the shows still to come")
	e.book(1, 1, "")
	check(e.booked(1, 1) == "" and near(e.total_fees(), 105.0), "an empty id clears a slot and its fee")
	e.book(2, 0, "not_an_act")
	e.book(0, 0, "bingo")
	e.book(4, 0, "bingo")
	e.book(1, 2, "bingo")
	check(e.booked(2, 0) == "" and e.booked(0, 0) == "" and e.booked(4, 0) == "" and near(e.total_fees(), 105.0), "unknown acts and out-of-range days or slots book nothing")
	e.set_days(5)
	check(e.booked(1, 0) == "bingo" and e.booked(5, 1) == "" and e.days == 5, "making the cruise longer keeps the bookings")
	e.set_days(2)
	check(near(e.total_fees(), 30.0), "making it shorter drops the days that no longer exist")
	e.clear_all()
	check(e.booked_count() == 0, "clear_all empties the sheet")

	# ---------------------------------------------------------------- slot windows
	check(E.SLOTS.size() == 2, "two show slots a day")
	var m: Dictionary = E.SLOTS[0]
	var ev: Dictionary = E.SLOTS[1]
	check(float(m["start"]) < float(m["end"]) and float(m["end"]) < float(ev["start"]) and float(ev["end"]) < 1.0, "matinee then evening, not overlapping, over before midnight")
	check(E.slot_at(0.0) == -1 and E.slot_at(0.25) == -1 and E.slot_at(0.26) == 0 and E.slot_at(0.53) == 0 and E.slot_at(0.54) == -1,
		"slot_at: the matinee is %.2f to %.2f" % [float(m["start"]), float(m["end"])])
	check(E.slot_at(0.6) == -1 and E.slot_at(0.64) == 1 and E.slot_at(0.94) == 1 and E.slot_at(0.95) == -1 and E.slot_at(1.2) == -1,
		"slot_at: the evening show is %.2f to %.2f, and overtime is no show" % [float(ev["start"]), float(ev["end"])])

	# ---------------------------------------------------------------- what a visit gives
	var even := E.normalise_mix({})
	e = E.new()
	e.set_days(3)
	e.book(1, 0, "tribute")
	var c: Dictionary = e.current(1, 0.1)
	check(c["act"] == "" and c["slot"] == -1 and near(c["joy"], E.HOUSE["joy"]) and near(c["price"], E.HOUSE["price"]) and near(c["attraction"], 0.0),
		"between shows it is the house band (joy %.1f, $%.0f)" % [float(c["joy"]), float(c["price"])])
	c = e.current(1, 0.4)
	check(c["act"] == "tribute" and c["slot"] == 0 and near(c["joy"], 5.5) and near(c["price"], 22.0) and float(c["attraction"]) > 0.0 and c["status"] == "ok",
		"during the matinee the booked act is on (joy %.1f, $%.0f)" % [float(c["joy"]), float(c["price"])])
	var tastes: Dictionary = c["tastes"]
	check(tastes.size() == 6 and near(tastes["party"], 1.5) and near(tastes["culture"], 0.4), "current() carries the per-taste table")
	c = e.current(1, 0.8)
	check(c["act"] == "" and c["slot"] == 1 and near(c["joy"], E.HOUSE["joy"]), "an empty evening slot is the house band too")
	var fan: Dictionary = e.visit(1, 0.4, "party")
	var snob: Dictionary = e.visit(1, 0.4, "culture")
	var anyone: Dictionary = e.visit(1, 0.4, "")
	check(float(fan["joy"]) > float(anyone["joy"]) and float(anyone["joy"]) > float(snob["joy"]) and near(fan["joy"], 5.5 * 1.5),
		"a party animal enjoys the tribute band more than a culture vulture (%.2f vs %.2f)" % [float(fan["joy"]), float(snob["joy"])])
	check(float(fan["attraction"]) > 0.0 and float(snob["attraction"]) < 0.0 and float(fan["draw"]) > 0.0 and near(snob["draw"], 0.0),
		"and is drawn to it while the culture vulture is put off (attraction %+.1f vs %+.1f)" % [float(fan["attraction"]), float(snob["attraction"])])
	check(near(fan["price"], snob["price"]), "everyone pays the same ticket price")
	check(near(E.taste_mult("tribute", {"party": 1.0, "culture": 1.0}), 0.95) and near(E.taste_mult("", "party"), 1.0) and near(E.taste_mult("tribute", "golf"), 1.0),
		"taste_mult takes a tag or a weighted mix; house band and unknown tastes are neutral")
	var house_fan: Dictionary = e.visit(2, 0.4, "party")
	check(near(house_fan["joy"], E.HOUSE["joy"]) and near(house_fan["draw"], 0.0) and near(house_fan["gain_mult"], E.HOUSE["gain"]), "nobody is a fan of the house band")
	var mixed := E.mix_from_types({"pensioner": 20, "party_animal": 10, "stowaway": 10})
	var mixed_sum := 0.0
	for t in E.TASTES:
		mixed_sum += float(mixed[t])
	check(near(mixed_sum, 1.0) and float(mixed["nostalgia"]) > float(mixed["party"]) and float(mixed["party"]) > float(mixed["culture"]),
		"mix_from_types turns passenger types into a taste mix that adds up to 1")

	# ---------------------------------------------------------------- staleness
	e = E.new()
	e.set_days(3)
	e.book(1, 1, "hypno")
	e.book(2, 1, "hypno")
	e.book(3, 1, "hypno")
	check(e.repeats_before(1, 1) == 0 and e.repeats_before(2, 1) == 1 and e.repeats_before(3, 1) == 2, "repeats are counted in show order")
	var j1: float = e.current(1, 0.8)["joy"]
	var j2: float = e.current(2, 0.8)["joy"]
	var j3: float = e.current(3, 0.8)["joy"]
	check(j1 > j2 and j2 > j3 and near(j2, 6.0 * 0.6), "a repeated act gives less joy each time (%.2f, %.2f, %.2f)" % [j1, j2, j3])
	var f1: Dictionary = e.expected(1, 1, even)
	var f2: Dictionary = e.expected(2, 1, even)
	check(float(f2["visits"]) < float(f1["visits"]) and float(f2["net"]) < float(f1["net"]) and near(f1["fee"], f2["fee"]),
		"and sells fewer seats for the same fee (%.1f then %.1f)" % [float(f1["visits"]), float(f2["visits"])])
	check(float(e.visit(2, 0.8, "party")["attraction"]) < float(e.visit(1, 0.8, "party")["attraction"]), "and pulls its fans less strongly")
	check(near(E.stale_mult("hypno", 9), E.STALE_FLOOR) and near(E.stale_mult("hypno", 0), 1.0), "staleness bottoms out at %.0f%%" % (E.STALE_FLOOR * 100.0))
	check(E.stale_mult("bingo", 3) > E.stale_mult("knots", 1), "bingo three times is still fresher than the knots lecture twice")
	e.book(2, 1, "tribute")
	check(e.repeats_before(3, 1) == 1 and near(e.staleness(2, 1), 1.0), "changing the sheet changes who is stale")

	# ---------------------------------------------------------------- reliability
	var lance: Dictionary = E.get_act("crooner")
	var p_no: float = lance["noshow"]
	var p_flop: float = lance["flop"]
	e = E.new()
	e.set_days(3)
	for d in range(1, 4):
		e.book(d, 1, "crooner")
	var r_no: Dictionary = e.begin_show(1, 1, p_no * 0.5)
	var r_flop: Dictionary = e.begin_show(2, 1, p_no + p_flop * 0.5)
	var r_ok: Dictionary = e.begin_show(3, 1, p_no + p_flop + 0.01)
	check(r_no["status"] == "noshow" and r_no["noshow"] == true and near(r_no["fee"], 0.0) and r_no["line"] == lance["noshow_line"],
		"a low roll is a no-show, with no fee: %s" % r_no["line"])
	check(r_flop["status"] == "flop" and r_flop["flopped"] == true and near(r_flop["fee"], lance["fee"]) and r_flop["line"] == lance["flop_line"],
		"the next band of rolls is a flop, fee still due: %s" % r_flop["line"])
	check(r_ok["status"] == "ok" and near(r_ok["fee"], lance["fee"]) and r_ok["line"] == lance["on_line"] and r_ok["first"] == true,
		"any higher roll goes on fine: %s" % r_ok["line"])
	var twin = E.new()
	twin.set_days(3)
	twin.book(2, 1, "crooner")
	check(twin.begin_show(2, 1, p_no + p_flop * 0.5)["status"] == "flop", "the same roll gives the same outcome")
	var again: Dictionary = e.begin_show(3, 1, 0.0)
	check(again["status"] == "ok" and again["first"] == false and near(again["fee"], 0.0), "a show is only resolved once: asking again changes nothing and charges nothing")
	c = e.current(1, 0.8)
	check(c["act"] == "" and c["status"] == "noshow" and near(c["joy"], E.HOUSE["joy"]) and near(c["price"], E.HOUSE["price"]), "after a no-show the house band covers")
	c = e.current(2, 0.8)
	check(c["act"] == "crooner" and c["flopped"] == true and near(c["joy"], E.FLOP_JOY) and near(c["price"], lance["price"]) and float(c["gain_mult"]) < 1.0,
		"a flop still charges full price but makes people less happy")
	check(near(e.visit(2, 0.8, "glamour")["joy"], E.FLOP_JOY) and float(e.visit(2, 0.8, "glamour")["attraction"]) < 0.0, "even the fans hate a flop")
	var hb: Dictionary = e.begin_show(1, 0, 0.0)
	check(hb["status"] == "house" and near(hb["fee"], 0.0) and hb["line"] == "", "an empty slot resolves to the house band, silently")
	var outcomes := {}
	var act_any: Dictionary = E.get_act("comic")
	for i in 100:
		var one = E.new()
		one.set_days(1)
		one.book(1, 0, "comic")
		var st: String = one.begin_show(1, 0, (float(i) + 0.5) / 100.0)["status"]
		outcomes[st] = int(outcomes.get(st, 0)) + 1
	check(int(outcomes.get("noshow", 0)) == int(round(float(act_any["noshow"]) * 100.0)) and int(outcomes.get("flop", 0)) == int(round(float(act_any["flop"]) * 100.0)),
		"over 100 evenly spread rolls the comedian fails as often as his card says (%s)" % str(outcomes))
	var tk = E.new()
	tk.set_days(2)
	tk.book(1, 0, "bingo")
	var t0: Dictionary = tk.tick(1, 0.1, 0.9)
	var t1: Dictionary = tk.tick(1, 0.31, 0.9)
	var t2: Dictionary = tk.tick(1, 0.35, 0.9)
	var t3: Dictionary = tk.tick(1, 0.7, 0.9)
	check(t0.is_empty() and t1.get("act", "") == "bingo" and near(t1["fee"], 30.0) and t2.is_empty() and t3.get("status", "") == "house",
		"tick() reports each show exactly once, as its window opens")

	# ---------------------------------------------------------------- locks
	var none: Array = []
	var start: Array = E.available_acts(60.0, none)
	var start_ids: Array = []
	for a in start:
		var d: Dictionary = a
		start_ids.append(d["id"])
	check(start.size() == free_n and not start_ids.has("comic") and not start_ids.has("foam") and not start_ids.has("cirque"),
		"at 60%% reputation with nothing signed only the %d free acts are available" % free_n)
	check(E.lock_reason("comic", 60.0, none) == "rep" and E.lock_reason("comic", 65.0, none) == "", "the comedian wants 65% reputation")
	check(E.lock_reason("foam", 10.0, none) == "sign" and E.lock_reason("foam", 10.0, ["foam"]) == "", "the foam party just wants its signing fee")
	check(E.lock_reason("cirque", 80.0, ["cirque"]) == "rep" and E.lock_reason("cirque", 90.0, none) == "sign" and E.lock_reason("cirque", 90.0, ["cirque"]) == "",
		"the circus wants reputation first and then a signing fee")
	check(E.available_acts(100.0, E.act_ids()).size() == all.size() and E.available_acts(0.0, none).size() == free_n, "everything unlocks eventually; the free acts never lock")
	var dropper = E.new()
	dropper.set_days(1)
	dropper.book(1, 0, "cirque")
	dropper.book(1, 1, "bingo")
	check(dropper.drop_unavailable(60.0, none) == 1 and dropper.booked(1, 0) == "" and dropper.booked(1, 1) == "bingo", "drop_unavailable clears acts you can no longer book")

	# ---------------------------------------------------------------- auto-book
	var typical := E.normalise_mix({"nostalgia": 0.25, "family": 0.2, "party": 0.2, "glamour": 0.1, "culture": 0.1, "bargain": 0.15})
	var ab = E.new()
	ab.auto_book(3, 2000.0, 60.0, none, typical)
	var filled: int = ab.booked_count()
	var distinct := {}
	var legal := true
	for d in range(1, 4):
		for s in 2:
			var id: String = ab.booked(d, s)
			if id != "":
				distinct[id] = true
				if not start_ids.has(id):
					legal = false
	print("    auto-book, typical crowd, 3 days, $2,000 budget: %s  fees $%.0f" % [str(ab.sheet), ab.total_fees()])
	check(filled == 6 and legal, "auto-book fills all six slots of a 3-day cruise using only unlocked acts")
	check(distinct.size() >= 4, "and does not just repeat one act (%d different acts)" % distinct.size())
	var tight = E.new()
	tight.auto_book(3, 200.0, 60.0, none, typical)
	print("    auto-book with $200: %s  fees $%.0f" % [str(tight.sheet), tight.total_fees()])
	check(tight.total_fees() <= 200.0 and tight.booked_count() >= 1 and tight.booked_count() < 6, "with $200 it books what it can afford and leaves the rest to the house band")
	var broke = E.new()
	broke.auto_book(3, 0.0, 60.0, none, typical)
	check(broke.booked_count() == 0, "with no budget it books nothing")
	var keep = E.new()
	keep.set_days(3)
	keep.book(1, 0, "knots")
	keep.auto_book(3, 400.0, 60.0, none, typical)
	check(keep.booked(1, 0) == "knots" and keep.total_fees() <= 400.0 and keep.booked_count() > 1, "it keeps what the player already booked and counts it against the budget")
	var party = E.new()
	party.auto_book(3, 2000.0, 60.0, none, crowd("party"))
	var arts = E.new()
	arts.auto_book(3, 2000.0, 60.0, none, crowd("culture"))
	print("    auto-book for party animals:    %s" % str(party.sheet))
	print("    auto-book for culture vultures: %s" % str(arts.sheet))
	var party_ids := {}
	var arts_ids := {}
	var party_fit := 0.0
	var arts_fit := 0.0
	for d in range(1, 4):
		for s in 2:
			party_ids[party.booked(d, s)] = true
			arts_ids[arts.booked(d, s)] = true
			party_fit += E.taste_mult(party.booked(d, s), "party") - E.taste_mult(arts.booked(d, s), "party")
			arts_fit += E.taste_mult(arts.booked(d, s), "culture") - E.taste_mult(party.booked(d, s), "culture")
	check(party_ids.has("karaoke") and party_ids.has("tribute") and not party_ids.has("knots") and not party_ids.has("quartet"),
		"a party crowd gets karaoke and the tribute band, not knots or the quartet")
	check(arts_ids.has("quartet") and arts_ids.has("knots") and not arts_ids.has("karaoke"), "a cultured crowd gets the quartet and the knots lecture, not karaoke")
	check(party_fit > 0.0 and arts_fit > 0.0, "each programme suits its own crowd better than the other's")
	var ported = E.new()
	ported.set_day_kinds([{"type": "sea"}, {"type": "port", "port": "flipflop_cay"}, {"type": "sea"}])
	check(near(ported.attendance(2, 0), float(m["port"])) and near(ported.attendance(1, 0), 1.0) and ported.attendance(2, 1) > ported.attendance(2, 0),
		"a port-day matinee expects a thin crowd (%.0f%%)" % (float(m["port"]) * 100.0))
	ported.auto_book(3, 250.0, 60.0, none, typical)
	check(ported.booked(2, 0) == "" and ported.booked_count() >= 1, "so a tight budget is not wasted on it")

	# ---------------------------------------------------------------- sales and the report
	var rp = E.new()
	rp.set_days(2)
	check(rp.report_text() == "", "no sales and no shows: nothing to report")
	rp.book(1, 0, "tribute")
	rp.book(1, 1, "knots")
	rp.book(2, 1, "crooner")
	rp.begin_show(1, 0, 0.99)
	for i in 14:
		rp.record_sale(1, 0, 22.0)
	for i in 3:
		rp.record_sale(1, -1, 12.0)
	rp.begin_show(1, 1, 0.05)       # the knots lecture flops
	for i in 2:
		rp.record_sale(1, 1, 15.0)
	rp.begin_show(2, 1, 0.0)        # Lance does not turn up
	for i in 5:
		rp.record_sale(2, 1, 12.0)
	var sm: Dictionary = rp.summary()
	check(near(sm["fees"], 115.0) and int(sm["shows"]) == 2 and int(sm["flops"]) == 1 and int(sm["noshows"]) == 1, "summary: two shows went on, $115 in fees, one flop, one no-show")
	check(int(sm["tickets"]) == 24 and near(sm["income"], 14 * 22.0 + 8 * 12.0 + 2 * 15.0) and int(sm["house_tickets"]) == 8,
		"tickets are credited to whoever was on stage; a no-show's go to the house band")
	check(sm["hit"] == "tribute" and sm["flop"] == "knots", "the hit and the flop of the cruise are named")
	var text: String = rp.report_text()
	print(text.indent("    "))
	var widest := 0
	for line in text.split("\n"):
		widest = maxi(widest, line.length())
	check(text.contains("Hit: Beat-Alls") and text.contains("Flop: Knots Lecture") and text.contains("Lance Velour did not turn up") and widest <= 64,
		"the report says so in lines that fit the report panel (longest %d characters)" % widest)
	rp.reset_stats()
	check(rp.report_text() == "" and rp.booked(1, 0) == "tribute" and rp.begin_show(1, 0, 0.99)["first"] == true, "reset_stats forgets the results but keeps the sheet")
	var hb_only = E.new()
	hb_only.set_days(1)
	hb_only.record_sale(1, 0, 12.0)
	check(hb_only.report_text().begins_with("Theatre: house band all cruise"), "a cruise with no acts gets a one-line report")

	# ---------------------------------------------------------------- paper economy
	print("")
	print("    PAPER ECONOMY: 40 passengers, 3 days, about %d theatre visits per show window." % int(E.BASE_VISITS))
	print("    The house band takes $%.0f a window ($%.0f over six windows; today's theatre makes about $900 a cruise)." % [
		E.BASE_VISITS * float(E.HOUSE["price"]), 6.0 * E.BASE_VISITS * float(E.HOUSE["price"])])
	print("    'suits' = a crowd that is 60% the act's favourite taste, 'wrong' = 60% its least favourite. Net is after")
	print("    the fee and after what the house band would have taken; 'avg' allows for flops and no-shows.")
	print("    %-30s %5s %6s | %5s %7s %6s %6s | %5s %7s %6s" % ["act", "fee", "ticket", "seats", "tickets", "net", "avg", "seats", "tickets", "avg"])
	var suited_ok := true
	var unsuited_ok := true
	var even_pos := 0
	var best_net := 0.0
	for a in all:
		var d: Dictionary = a
		var id: String = d["id"]
		var good: Dictionary = E.forecast(id, crowd(extreme_tag(d, true)))
		var bad: Dictionary = E.forecast(id, crowd(extreme_tag(d, false)))
		var flat: Dictionary = E.forecast(id, even)
		print("    %-30s %5d %6d | %5.1f %7d %+6d %+6d | %5.1f %7d %+6d   %s / %s" % [d["name"], int(d["fee"]), int(d["price"]),
			float(good["good_visits"]), int(good["good_income"]), int(good["good_net"]), int(good["net"]),
			float(bad["good_visits"]), int(bad["good_income"]), int(bad["net"]),
			extreme_tag(d, true), extreme_tag(d, false)])
		if float(good["net"]) <= 0.0 or float(good["net"]) > 320.0 or float(good["good_net"]) > 380.0:
			suited_ok = false
		if float(bad["net"]) >= 0.0:
			unsuited_ok = false
		if float(flat["value"]) > 0.0:
			even_pos += 1
		best_net = maxf(best_net, float(good["net"]))
	check(suited_ok, "every act in front of the crowd it suits makes a modest profit over the house band ($1 to $200 a show, best $%.0f)" % best_net)
	check(unsuited_ok, "every act in front of the wrong crowd loses money, even on a good night")
	check(even_pos >= 6, "for a perfectly mixed crowd at least six acts are still worth a booking once happiness is counted (%d)" % even_pos)
	var fees_start: float = ab.total_fees()
	var rich = E.new()
	rich.auto_book(3, 99999.0, 100.0, E.act_ids(), typical)
	var fees_rich: float = rich.total_fees()
	var exp_income := 0.0
	var exp_net := 0.0
	for d in range(1, 4):
		for s in 2:
			var f: Dictionary = ab.expected(d, s, typical)
			exp_income += float(f["income"])
			exp_net += float(f["net"])
	print("    auto-booked 3-day cruise, starter acts: fees $%.0f, expected tickets $%.0f (house band $%.0f), expected gain $%+.0f" % [
		fees_start, exp_income, 6.0 * E.BASE_VISITS * float(E.HOUSE["price"]), exp_net])
	print("    auto-booked 3-day cruise, everything unlocked: %s fees $%.0f" % [str(rich.sheet), fees_rich])
	check(fees_start >= 300.0 and fees_start <= 1500.0, "a fully auto-booked 3-day cruise with starter acts costs $300-$1,500 in fees ($%.0f)" % fees_start)
	check(fees_rich >= 300.0 and fees_rich <= 1500.0 and fees_rich > fees_start, "and still does with every act unlocked ($%.0f)" % fees_rich)
	check(exp_net > 0.0 and exp_income > 6.0 * E.BASE_VISITS * float(E.HOUSE["price"]), "the auto-booked programme is expected to beat the house band after fees")
	var ten = E.new()
	var t_start := Time.get_ticks_msec()
	ten.auto_book(10, 99999.0, 100.0, E.act_ids(), typical)
	var took := Time.get_ticks_msec() - t_start
	print("    auto-booked 10-day cruise, everything unlocked: %d of 20 slots, fees $%.0f, took %d ms" % [ten.booked_count(), ten.total_fees(), took])
	check(ten.booked_count() >= 8 and took < 1500, "auto-book copes with a 10-day cruise quickly (repeats go stale, so the house band fills in)")

	print("")
	print("ENTERTAINMENT TESTS: %s" % ("PASS" if failed == 0 else "FAIL (%d)" % failed))
	quit()
