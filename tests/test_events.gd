extends SceneTree
# Headless checks for scripts/events.gd and scripts/event_popup.gd.
# Run:  godot --headless --path . -s tests/test_events.gd

const Events = preload("res://scripts/events.gd")
const EventPopup = preload("res://scripts/event_popup.gd")

const ALL_ROOMS := ["buffet", "toilet", "bar", "theatre", "shop", "pool"]
const MAX_COST := 4000.0
const MAX_HAPPY := 25.0

var fails := 0
var got_choice: Array = []
var got_dismiss := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func make_ctx(day_type: String = "sea", region: String = "tropics", day: int = 1, total: int = 3) -> Dictionary:
	return {"day_type": day_type, "region": region, "day": day, "total_days": total, "avg_dirt": 25.0, "avg_happy": 60.0,
		"pax": 40, "reputation": 60.0, "money": 10000.0, "fired": [], "rooms": ALL_ROOMS.duplicate()}


# "" if the effect is a valid concrete effect, else what is wrong with it.
# template=true also allows the table's {"type": "money", "per_pax": X} form.
func effect_problem(e: Dictionary, template: bool) -> String:
	if not e.has("type") or not Events.EFFECT_SPEC.has(e["type"]):
		return "unknown type %s" % str(e.get("type", "?"))
	var type: String = e["type"]
	var spec: Dictionary = Events.EFFECT_SPEC[type].duplicate()
	if template and type == "money" and e.has("per_pax"):
		spec = {"per_pax": "float"}
	if e.size() != spec.size() + 1:
		return "%s has the wrong number of parameters: %s" % [type, str(e)]
	for k in spec:
		var key: String = k
		if not e.has(key):
			return "%s is missing %s" % [type, key]
		var want: String = spec[key]
		var t := typeof(e[key])
		if want == "float" and t != TYPE_FLOAT:
			return "%s.%s must be a float" % [type, key]
		if want == "string" and (t != TYPE_STRING or str(e[key]) == ""):
			return "%s.%s must be a non-empty string" % [type, key]
	if e.has("need") and not Events.NEEDS.has(e["need"]):
		return "unknown need %s" % str(e["need"])
	if e.has("room") and not Events.ROOMS.has(e["room"]):
		return "unknown room %s" % str(e["room"])
	if type == "ill" and (float(e["fraction"]) <= 0.0 or float(e["fraction"]) > 1.0):
		return "ill fraction out of range"
	if (type == "close_room" or type == "delay") and (float(e["seconds"]) <= 0.0 or float(e["seconds"]) > 80.0):
		return "%s seconds out of range" % type
	if type == "need_cap" and (float(e["value"]) < 0.0 or float(e["value"]) > 100.0):
		return "need_cap value out of range"
	return ""


# The branches of a choice: [[name, effects, text], ...]
func branches(c: Dictionary) -> Array:
	if c.has("win"):
		var w: Dictionary = c["win"]
		var l: Dictionary = c["lose"]
		return [["win", w.get("effects", null), w.get("text", "")], ["lose", l.get("effects", null), l.get("text", "")]]
	return [["sure", c.get("effects", null), c.get("text", "")]]


func _init() -> void:
	var ids: Array = Events.ids()

	# ---------------------------------------------------------------- table sanity
	check(ids.size() >= 12 and ids.size() <= 16, "12-16 events (%d)" % ids.size())
	var seen := {}
	var unique := true
	var names := {}
	for id in ids:
		if seen.has(id):
			unique = false
		seen[id] = true
		names[Events.get_event(id)["name"]] = true
	check(unique and names.size() == ids.size(), "ids and names are unique")
	check(Events.get_event("kraken").is_empty(), "unknown event gives {}")
	check(Events.EFFECT_SPEC.size() >= 8 and Events.EFFECT_SPEC.size() <= 12, "8-12 effect types (%d)" % Events.EFFECT_SPEC.size())

	var problems: Array = []
	var used_types := {}
	var gambles := 0
	var kinds := {"sea": 0, "port": 0, "": 0}
	var regional := 0
	for id in ids:
		var e: Dictionary = Events.get_event(id)
		for f in ["id", "name", "text", "tannoy", "day_type", "regions", "needs_room", "weight", "weight_per", "region_mult", "choices"]:
			if not e.has(f):
				problems.append("%s: missing field %s" % [id, f])
		if problems.size() > 0:
			continue
		if str(e["name"]).length() < 3 or str(e["text"]).length() < 40 or str(e["text"]).length() > 330 or str(e["tannoy"]).length() < 10:
			problems.append("%s: name/text/tannoy too short or text too long (%d)" % [id, str(e["text"]).length()])
		if not ["sea", "port", ""].has(e["day_type"]):
			problems.append("%s: bad day_type" % id)
		else:
			kinds[e["day_type"]] += 1
		var regions: Array = e["regions"]
		if not regions.is_empty():
			regional += 1
		for r in regions:
			if not Events.REGIONS.has(r):
				problems.append("%s: bad region %s" % [id, r])
		for r in e["region_mult"]:
			if not Events.REGIONS.has(r):
				problems.append("%s: bad region_mult %s" % [id, r])
		if e["needs_room"] != "" and not Events.ROOMS.has(e["needs_room"]):
			problems.append("%s: bad needs_room" % id)
		if typeof(e["weight"]) != TYPE_FLOAT or float(e["weight"]) <= 0.0:
			problems.append("%s: weight must be a positive float" % id)
		var choices: Array = e["choices"]
		if choices.size() < 2 or choices.size() > 3:
			problems.append("%s: %d choices" % [id, choices.size()])
		var free := 0
		var labels := {}
		for i in choices.size():
			var c: Dictionary = choices[i]
			if not c.has("label") or not c.has("cost") or str(c.get("label", "")).length() > 40:
				problems.append("%s[%d]: needs a short label and a cost" % [id, i])
				continue
			labels[c["label"]] = true
			if float(c["cost"]) <= 0.0:
				free += 1
			if c.has("win") != c.has("lose") or c.has("win") == c.has("effects"):
				problems.append("%s[%d]: must be either effects+text or win+lose" % [id, i])
				continue
			if c.has("win"):
				gambles += 1
				if c.has("chance") == c.has("chance_by"):
					problems.append("%s[%d]: gamble needs exactly one of chance / chance_by" % [id, i])
				if c.has("chance") and (float(c["chance"]) < 0.2 or float(c["chance"]) > 0.8):
					problems.append("%s[%d]: fixed chance should be 0.2-0.8" % [id, i])
			for b in branches(c):
				if typeof(b[1]) != TYPE_ARRAY or str(b[2]).length() < 20 or str(b[2]).length() > 260:
					problems.append("%s[%d].%s: needs effects and a result text of sensible length" % [id, i, b[0]])
					continue
				var fx: Array = b[1]
				for f in fx:
					var p := effect_problem(f, true)
					if p != "":
						problems.append("%s[%d].%s: %s" % [id, i, b[0], p])
					else:
						used_types[f["type"]] = true
		if free == 0:
			problems.append("%s: no free choice (a broke captain would be stuck)" % id)
		if labels.size() != choices.size():
			problems.append("%s: duplicate choice labels" % id)
	for p in problems:
		print("      ", p)
	check(problems.is_empty(), "every event is well formed (%d problems)" % problems.size())
	check(used_types.size() == Events.EFFECT_SPEC.size(), "every documented effect type is used (%d of %d)" % [used_types.size(), Events.EFFECT_SPEC.size()])
	check(gambles >= 6, "plenty of gambles (%d)" % gambles)
	check(kinds["sea"] >= 3 and kinds["port"] >= 2 and kinds[""] >= 3 and regional >= 2,
		"mix of sea-only (%d), port-only (%d), any-day (%d) and regional (%d) events" % [kinds["sea"], kinds["port"], kinds[""], regional])

	# ---------------------------------------------------------------- conditions
	var cond_ok := true
	var reachable := {}
	for day_type in ["sea", "port"]:
		for region in Events.REGIONS:
			for rooms in [ALL_ROOMS, ["buffet", "toilet"], []]:
				var ctx := make_ctx(day_type, region)
				ctx["rooms"] = rooms
				for k in 400:
					var ev: Dictionary = Events.pick_event(ctx, 0.0, (float(k) + 0.5) / 400.0)
					if ev.is_empty():
						cond_ok = false
						continue
					reachable[ev["id"]] = true
					if ev["day_type"] != "" and ev["day_type"] != day_type:
						cond_ok = false
					var regs: Array = ev["regions"]
					if not regs.is_empty() and not regs.has(region):
						cond_ok = false
					if ev["needs_room"] != "" and not rooms.has(ev["needs_room"]):
						cond_ok = false
	check(cond_ok, "day type, region and room conditions are always respected")
	check(reachable.size() == ids.size(), "every event can be picked somewhere (%d of %d)" % [reachable.size(), ids.size()])
	var none := make_ctx()
	none["pax"] = 0
	check(Events.pick_event(none, 0.0, 0.5).is_empty(), "no events on an empty ship")
	check(Events.pick_event(make_ctx(), 0.9999, 0.5).is_empty(), "a high fire roll means nothing happens")
	check(not Events.pick_event(make_ctx(), 0.0, 0.5).is_empty(), "a low fire roll means something happens")
	var a: Dictionary = Events.pick_event(make_ctx(), 0.01, 0.37)
	var b2: Dictionary = Events.pick_event(make_ctx(), 0.01, 0.37)
	check(a["id"] == b2["id"], "pick_event is deterministic for given rolls")

	# ---------------------------------------------------------------- no repeats
	var rep_ok := true
	var ctx_r := make_ctx("sea", "fjords")
	var fired: Array = []
	for n in 40:
		ctx_r["fired"] = fired
		var ev: Dictionary = Events.pick_event(ctx_r, 0.0, fmod(float(n) * 0.377, 1.0))
		if ev.is_empty():
			break
		if fired.has(ev["id"]):
			rep_ok = false
		fired.append(ev["id"])
	check(rep_ok and fired.size() >= 6, "no event repeats within a cruise (%d distinct, then nothing)" % fired.size())
	ctx_r["fired"] = ids
	check(Events.pick_event(ctx_r, 0.0, 0.5).is_empty(), "nothing left to fire once every event has happened")

	# ---------------------------------------------------------------- dirt and the stomach bug
	var share := {}
	for dirt in [5.0, 30.0, 70.0]:
		var ctx := make_ctx()
		ctx["avg_dirt"] = dirt
		var hits := 0
		for k in 2000:
			var ev: Dictionary = Events.pick_event(ctx, 0.0, (float(k) + 0.5) / 2000.0)
			if ev["id"] == "tummy_bug":
				hits += 1
		share[dirt] = float(hits) / 2000.0
	print("      stomach bug share of sea-day events: dirt 5 = %.1f%%, dirt 30 = %.1f%%, dirt 70 = %.1f%%" % [
		share[5.0] * 100.0, share[30.0] * 100.0, share[70.0] * 100.0])
	check(share[5.0] < share[30.0] and share[30.0] < share[70.0] and share[70.0] > 2.5 * share[5.0] and share[5.0] < 0.12,
		"a dirtier ship makes the stomach bug much more likely")
	var clean := make_ctx("port")
	clean["avg_dirt"] = 5.0
	var filthy := make_ctx("port")
	filthy["avg_dirt"] = 70.0
	check(Events.win_chance("inspection", 0, clean) > 0.8 and Events.win_chance("inspection", 0, filthy) < 0.2,
		"the inspection is easy to pass clean (%.2f) and hard filthy (%.2f)" % [Events.win_chance("inspection", 0, clean), Events.win_chance("inspection", 0, filthy)])

	# ---------------------------------------------------------------- fire chance
	var fc_ok := true
	for total in [2, 3, 5, 7, 10]:
		for day in range(1, total + 1):
			for n in 5:
				var ctx := make_ctx("sea", "tropics", day, total)
				var f: Array = []
				for i in n:
					f.append(ids[i])
				ctx["fired"] = f
				var p: float = Events.fire_chance(ctx)
				if p < 0.0 or p > 0.5:
					fc_ok = false
	check(fc_ok, "fire chance stays within 0 and 0.5")
	var late := make_ctx("sea", "tropics", 3, 3)
	var had := make_ctx("sea", "tropics", 3, 3)
	had["fired"] = ["storm"]
	check(Events.fire_chance(late) > Events.fire_chance(make_ctx()) and Events.fire_chance(had) < Events.fire_chance(late),
		"a quiet cruise gets likelier to have an event; one that has had one calms down")

	# ---------------------------------------------------------------- Monte Carlo
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261219
	var mean3 := monte_carlo(rng, 3, 4000)
	var mean7 := monte_carlo(rng, 7, 4000)
	check(mean3 >= 0.6 and mean3 <= 1.4, "3-day cruises average 0.6-1.4 events (%.2f)" % mean3)
	check(mean7 > mean3 and mean7 <= 3.5, "7-day cruises see more, but not a deluge (%.2f)" % mean7)

	# ---------------------------------------------------------------- resolve
	var res_ok := true
	var branch_ok := true
	var bound_ok := true
	var afford_ok := true
	var summary_ok := true
	var res_problems: Array = []
	for id in ids:
		var e: Dictionary = Events.get_event(id)
		var choices: Array = e["choices"]
		for i in choices.size():
			var c: Dictionary = choices[i]
			var cost := float(c["cost"])
			if Events.choice_cost(id, i) != cost:
				afford_ok = false
			if cost > 0.0 and (Events.can_afford(id, i, cost - 1.0) or not Events.can_afford(id, i, cost)):
				afford_ok = false
			if cost <= 0.0 and not Events.can_afford(id, i, -5000.0):
				afford_ok = false
			for pax in [8, 40, 400]:
				for dirt in [0.0, 50.0, 100.0]:
					var ctx := make_ctx(e["day_type"] if e["day_type"] != "" else "sea")
					ctx["pax"] = pax
					var scale: float = Events.money_scale(ctx)
					var paid: float = Events.choice_cost(id, i, ctx)
					if (cost > 0.0) != (paid > 0.0) or (pax == 40 and paid != cost):
						afford_ok = false
					if paid > 0.0 and (Events.can_afford(id, i, paid - 1.0, ctx) or not Events.can_afford(id, i, paid, ctx)):
						afford_ok = false
					ctx["avg_dirt"] = dirt
					ctx["avg_happy"] = 100.0 - dirt
					var summary: String = Events.choice_summary(id, i, ctx)
					if summary.length() < 8 or summary.length() > 170 or summary.contains("\n"):
						summary_ok = false
						res_problems.append("%s[%d]: summary length %d: %s" % [id, i, summary.length(), summary])
					if cost > 0.0 and not summary.contains("Costs %s." % Events.money_text(paid)):
						summary_ok = false
					if cost <= 0.0 and not summary.begins_with("Free."):
						summary_ok = false
					var chance: float = Events.win_chance(id, i, ctx)
					if Events.is_gamble(id, i):
						if chance < 0.05 or chance > 0.95 or not summary.contains("%d%%" % int(round(chance * 100.0))):
							branch_ok = false
					elif chance != -1.0:
						branch_ok = false
					var lo: Dictionary = Events.resolve(id, i, ctx, 0.0)
					var hi: Dictionary = Events.resolve(id, i, ctx, 0.9999)
					var again: Dictionary = Events.resolve(id, i, ctx, 0.0)
					if str(lo) != str(again):
						res_ok = false
					if Events.is_gamble(id, i):
						if not (lo["gamble"] and lo["won"] and hi["gamble"] and not hi["won"]) or lo["result_text"] == hi["result_text"]:
							branch_ok = false
						# the boundary: just under the chance wins, at the chance loses
						if not Events.resolve(id, i, ctx, chance - 0.001)["won"] or Events.resolve(id, i, ctx, chance)["won"]:
							branch_ok = false
					elif lo["gamble"] or str(lo) != str(hi):
						branch_ok = false
					for res in [lo, hi]:
						var fx: Array = res["effects"]
						var spent := 0.0
						var happy := 0.0
						for f in fx:
							var p := effect_problem(f, false)
							if p != "":
								res_ok = false
								res_problems.append("%s[%d]: %s" % [id, i, p])
								continue
							if f["type"] == "money" and float(f["amount"]) < 0.0:
								spent -= float(f["amount"])
							if f["type"] == "money" and float(f["amount"]) > MAX_COST * scale:
								bound_ok = false
							if f["type"] == "happy":
								happy += float(f["amount"])
							if f["type"] == "reputation" and absf(float(f["amount"])) > 8.0:
								bound_ok = false
						if cost > 0.0 and (fx.is_empty() or fx[0]["type"] != "money" or float(fx[0]["amount"]) != -paid):
							res_ok = false
						if spent > MAX_COST * scale or absf(happy) > MAX_HAPPY:
							bound_ok = false
							res_problems.append("%s[%d]: costs %d, happiness %d" % [id, i, int(spent), int(happy)])
						if str(res["result_text"]).length() < 20:
							res_ok = false
	for p in res_problems:
		print("      ", p)
	check(res_ok, "resolve() is deterministic and only returns documented, concrete effects")
	check(branch_ok, "both branches of every gamble are reachable, and the stated odds are the real odds")
	check(bound_ok, "no choice costs more than $%d (x the ship-size scale) or swings happiness by more than %d" % [int(MAX_COST), int(MAX_HAPPY)])
	check(afford_ok, "can_afford() follows the up-front cost; free choices are always available")
	check(summary_ok, "every choice summary is one line and states its cost")
	var bad: Dictionary = Events.resolve("kraken", 0, make_ctx(), 0.5)
	var bad2: Dictionary = Events.resolve("storm", 9, make_ctx(), 0.5)
	check(bad["effects"].is_empty() and bad2["effects"].is_empty() and not Events.can_afford("storm", 9, 1e9), "unknown events and choices resolve to nothing")
	var selfie: Dictionary = Events.resolve("celebrity", 2, make_ctx(), 0.5)
	check(float(selfie["effects"][0]["amount"]) == 360.0, "per-head income is turned into a plain amount (40 passengers x $9)")
	check(Events.money_text(1234567.0) == "$1,234,567" and Events.money_text(-900.0) == "-$900", "money_text formats dollars")
	print("      sample: ", Events.choice_summary("engine", 2, make_ctx()))
	print("      sample: ", Events.resolve("storm", 0, make_ctx(), 0.5)["result_text"].replace("\n\n", " | "))

	# ---------------------------------------------------------------- money scales with the ship
	var c16 := make_ctx()
	c16["pax"] = 16
	var c40 := make_ctx()
	var c80 := make_ctx()
	c80["pax"] = 80
	var s16: float = Events.money_scale(c16)
	var s80: float = Events.money_scale(c80)
	print("      money scale: 8 pax x%.2f, 16 x%.2f, 40 x%.2f, 80 x%.2f, 400 x%.2f" % [
		Events.money_scale({"pax": 8}), s16, Events.money_scale(c40), s80, Events.money_scale({"pax": 400})])
	check(Events.money_scale(c40) == 1.0 and Events.money_scale({}) == 1.0, "a 40-passenger ship (or a ctx with no pax) pays the table price")
	check(s16 >= 0.47 and s16 <= 0.55 and s80 >= 1.55 and s80 <= 1.7, "16 passengers pay about half (x%.2f), 80 about 1.6x (x%.2f)" % [s16, s80])
	check(Events.money_scale({"pax": 1}) == 0.45 and Events.money_scale({"pax": 0}) == 0.45 and Events.money_scale({"pax": 400}) == 2.0
		and Events.money_scale({"pax": 5000}) == 2.0, "the scale is clamped to 0.45-2.0")
	var smooth := true
	var prev: float = Events.money_scale({"pax": 1})
	for n in range(2, 301):
		var s: float = Events.money_scale({"pax": n})
		if s < prev or s - prev > 0.05:
			smooth = false
		prev = s
	check(smooth, "the scale never falls as the ship grows, and never jumps")
	check(Events.scale_money(900.0, c16) == 470.0 and Events.scale_money(-900.0, c16) == -470.0 and Events.scale_money(900.0, c80) == 1480.0
		and Events.scale_money(0.0, c80) == 0.0 and Events.scale_money(10.0, {"pax": 1}) == 10.0, "scale_money keeps the sign, rounds to $10 and never rounds a price away")
	var tidy := true
	var same40 := true
	var ordered := true
	for id in ids:
		var e: Dictionary = Events.get_event(id)
		var choices: Array = e["choices"]
		for i in choices.size():
			var by_size: Array = []
			for pax in [3, 16, 27, 40, 61, 80, 133, 400]:
				var ctx := make_ctx(e["day_type"] if e["day_type"] != "" else "sea")
				ctx["pax"] = pax
				var total := 0.0
				for roll in [0.0, 0.9999]:
					var res: Dictionary = Events.resolve(id, i, ctx, roll)
					var plain: Dictionary = Events.resolve(id, i, {"avg_dirt": 25.0, "avg_happy": 60.0}, roll)
					for k in res["effects"].size():
						var f: Dictionary = res["effects"][k]
						if f["type"] != "money":
							if str(f) != str(plain["effects"][k]):
								same40 = false      # only money may change with the size of the ship
							continue
						var amount: float = f["amount"]
						total += absf(amount)
						if fmod(absf(amount), 10.0) != 0.0 and not str(Events.get_event(id)).contains("per_pax"):
							tidy = false
						if pax == 40 and not str(e).contains("per_pax") and amount != float(plain["effects"][k]["amount"]):
							same40 = false
				by_size.append(total)
			for k in range(1, by_size.size()):
				if float(by_size[k]) < float(by_size[k - 1]):
					ordered = false
	check(tidy, "every scaled cost, fine and windfall is a multiple of $10")
	check(same40, "at 40 passengers every amount is the table's; at any size only the money changes")
	check(ordered, "no choice gets cheaper on a bigger ship")
	var tug16: Dictionary = Events.resolve("engine", 0, c16, 0.5)
	var tug80: Dictionary = Events.resolve("engine", 0, c80, 0.5)
	check(float(tug16["effects"][0]["amount"]) == -780.0 and float(Events.resolve("engine", 0, c40, 0.5)["effects"][0]["amount"]) == -1500.0
		and float(tug80["effects"][0]["amount"]) == -2470.0, "the $1,500 tug costs $780 for 16 passengers and $2,470 for 80")
	check(Events.choice_cost("engine", 0) == 1500.0 and Events.choice_cost("engine", 0, c16) == 780.0 and Events.choice_cost("engine", 1, c80) == 0.0,
		"choice_cost() gives the table price without a ctx and the ship's price with one; free stays free")
	check(Events.can_afford("engine", 0, 800.0, c16) and not Events.can_afford("engine", 0, 800.0) and not Events.can_afford("engine", 0, 2000.0, c80)
		and Events.can_afford("engine", 0, 2000.0), "can_afford() with a ctx follows the scaled price")
	check(Events.choice_summary("engine", 0, c16).begins_with("Costs $780.") and Events.choice_summary("engine", 0, c80).begins_with("Costs $2,470."),
		"the choice summary quotes the scaled cost")
	check(str(tug16["result_text"]).contains("Outcome: -$780") and str(tug80["result_text"]).contains("Outcome: -$2,470"), "the result text quotes the scaled cost")
	var fine16: Dictionary = Events.resolve("inspection", 2, c16, 0.9999)
	check(float(fine16["effects"][0]["amount"]) == -520.0 and float(fine16["effects"][1]["amount"]) == -1290.0
		and str(fine16["result_text"]).contains("-$1,810") and Events.choice_summary("inspection", 2, c16).contains("otherwise -$1,290"),
		"fines scale too ($1,000 bribe + $2,500 fine is $520 + $1,290 for 16 passengers) and the text says so")
	var gary16: Dictionary = Events.resolve("stowaway", 1, c16, 0.5)
	var gary80: Dictionary = Events.resolve("stowaway", 1, c80, 0.5)
	check(float(gary16["effects"][0]["amount"]) == 180.0 and float(gary80["effects"][0]["amount"]) == 580.0
		and Events.choice_summary("stowaway", 1, c80).contains("+$580"), "windfalls scale as well (Gary's $350 ticket: $180 / $580)")
	check(float(Events.resolve("celebrity", 2, c16, 0.5)["effects"][0]["amount"]) == 144.0 and float(Events.resolve("celebrity", 2, c80, 0.5)["effects"][0]["amount"]) == 720.0,
		"per-head income already follows the passenger count and is not scaled twice")

	# ---------------------------------------------------------------- the popup
	var pop: Control = EventPopup.new()
	root.add_child(pop)
	pop.choice_made.connect(func(id: String, i: int) -> void: got_choice = [id, i])
	pop.dismissed.connect(func() -> void: got_dismiss += 1)
	check(not pop.visible and pop.mouse_filter == Control.MOUSE_FILTER_STOP, "popup hidden until shown, and it stops the mouse")
	var poor := make_ctx()
	poor["money"] = 500.0
	pop.show_event(Events.get_event("storm"), poor)
	check(pop.visible and pop.choice_buttons.size() == 3, "show_event shows one button per choice")
	check(not pop.choice_buttons[0].disabled and pop.choice_buttons[1].disabled and not pop.choice_buttons[2].disabled,
		"with $500: free and $450 choices enabled, the $900 one disabled")
	pop.choice_buttons[2].pressed.emit()
	check(got_choice == ["storm", 2], "pressing a choice emits choice_made(id, index)")
	got_choice = []
	pop.choice_buttons[0].pressed.emit()
	check(got_choice.is_empty(), "a second press is ignored")
	pop.show_result("It rained.")
	check(pop.visible and pop.box_result.visible and not pop.box_choices.visible and pop.lbl_result.text == "It rained."
		and pop.lbl_chosen.text.contains("brandy"), "show_result swaps the choices for the outcome")
	pop.btn_continue.pressed.emit()
	check(got_dismiss == 1 and not pop.visible, "Continue emits dismissed and hides the popup")
	pop.show_event(Events.get_event("overboard"), make_ctx())
	check(pop.choice_buttons.size() == 2 and pop.box_choices.visible and not pop.box_result.visible, "the popup can be reused for the next event")

	print("")
	print("EVENTS TESTS: " + ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit()


# Simulate cruises of a given length with two checks a day; print the spread; return mean events per cruise.
func monte_carlo(rng: RandomNumberGenerator, days: int, cruises: int) -> float:
	var ids: Array = Events.ids()
	var dist := {}
	var freq := {}
	for id in ids:
		freq[id] = 0
	var total := 0
	var repeats := 0
	for n in cruises:
		var region: String = Events.REGIONS[rng.randi() % 3]
		var dirt := rng.randf_range(5.0, 55.0)
		var fired: Array = []
		for day in range(1, days + 1):
			# a typical itinerary: port calls on some of the middle days, sea either side
			var day_type := "sea"
			if day > 1 and day < days and (days <= 3 or day % 2 == 0):
				day_type = "port"
			for c in 2:
				var ctx := {"day_type": day_type, "region": region, "day": day, "total_days": days, "avg_dirt": dirt,
					"avg_happy": rng.randf_range(40.0, 80.0), "pax": 40, "reputation": 60.0, "money": 8000.0,
					"fired": fired, "rooms": ALL_ROOMS}
				var ev: Dictionary = Events.pick_event(ctx, rng.randf(), rng.randf())
				if ev.is_empty():
					continue
				if fired.has(ev["id"]):
					repeats += 1
				fired.append(ev["id"])
				freq[ev["id"]] += 1
		dist[fired.size()] = int(dist.get(fired.size(), 0)) + 1
		total += fired.size()
	var mean := float(total) / float(cruises)
	print("")
	print("      MONTE CARLO: %d cruises of %d days, two checks a day: mean %.2f events per cruise" % [cruises, days, mean])
	var counts: Array = dist.keys()
	counts.sort()
	for k in counts:
		print("        %d events: %5.1f%%" % [k, 100.0 * float(dist[k]) / float(cruises)])
	var line := "        per 100 cruises:"
	for id in ids:
		line += "  %s %.1f" % [id, 100.0 * float(freq[id]) / float(cruises)]
	print(line)
	check(repeats == 0, "no repeats in %d simulated %d-day cruises" % [cruises, days])
	if days == 3:
		var one := float(dist.get(1, 0)) / float(cruises)
		var zero := float(dist.get(0, 0)) / float(cruises)
		var two := float(dist.get(2, 0)) / float(cruises)
		var more := 1.0 - one - zero - two
		check(one > zero and one > two and one >= 0.45 and zero >= 0.05 and two >= 0.05 and more < 0.06,
			"3-day cruises typically see 1 event, sometimes 0 or 2, almost never more")
	return mean
