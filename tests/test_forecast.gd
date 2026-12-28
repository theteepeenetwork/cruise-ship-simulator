extends SceneTree
# Headless test for the forecast helpers in scripts/events.gd: how many events to expect
# and what to set aside for them. Run:  godot --headless --path . -s tests/test_forecast.gd
# To mark the whole forecast against real cruises, run tests/forecast_check.sh.

const Events = preload("res://scripts/events.gd")

var failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func ctx(n: int, day_type: String) -> Dictionary:
	return {"day_type": day_type, "region": "tropics", "day": 1, "total_days": 3, "avg_dirt": 20.0, "avg_happy": 60.0,
		"pax": n, "reputation": 60.0, "money": 99999.0, "fired": [], "rooms": ["buffet", "theatre", "bar", "pool"]}


func _init() -> void:
	var c3: float = Events.expected_count(3)
	var c7: float = Events.expected_count(7)
	check(c3 > 0.8 and c3 < 1.1, "a 3-day cruise expects about one event (%.2f)" % c3)
	check(c7 > c3 and c7 < Events.MAX_TARGET, "a 7-day cruise expects more, but under the cap (%.2f)" % c7)
	check(Events.expected_count(0) > 0.0, "a silly length does not break it")
	# A sure thing: storm, "Sail round it" costs its price and nothing else.
	var k: Dictionary = ctx(24, "sea")
	check(is_equal_approx(Events.expected_money("storm", 1, k), -Events.choice_cost("storm", 1, k)), "a plain paid choice costs exactly its price")
	check(is_equal_approx(Events.expected_money("storm", 0, k), 0.0), "a free choice with no money in it costs nothing")
	# A gamble sits between its two outcomes.
	var worst := 0.0
	var best := -1e9
	var seen_gamble := false
	for id in Events.ids():
		var e: Dictionary = Events.get_event(id)
		for i in e["choices"].size():
			if not Events.is_gamble(id, i):
				continue
			seen_gamble = true
			var lo: float = 1e9
			var hi: float = -1e9
			for roll in [0.0, 0.999]:
				var got := 0.0
				for fx in Events.resolve(id, i, k, roll)["effects"]:
					if fx["type"] == "money":
						got += float(fx["amount"])
				lo = minf(lo, got)
				hi = maxf(hi, got)
			var m: float = Events.expected_money(id, i, k)
			if m < lo - 0.01 or m > hi + 0.01:
				worst += 1.0
			best = maxf(best, m)
	check(seen_gamble and worst == 0.0, "every gamble's average lies between winning and losing")
	check(Events.expected_money("no_such_event", 0, k) == 0.0, "an unknown event costs nothing")
	var small: float = Events.typical_cost(ctx(13, "sea"))
	var big: float = Events.typical_cost(ctx(70, "sea"))
	check(small > 100.0 and big > small, "the allowance grows with the ship ($%.0f for 13, $%.0f for 70)" % [small, big])
	check(Events.typical_cost(ctx(0, "sea")) == 0.0, "no passengers, no events, no allowance")
	print("FORECAST: %s" % ("PASS" if failed == 0 else "FAIL (%d)" % failed))
	quit()
