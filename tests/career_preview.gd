extends Control
# Stand-alone preview of the career panel with a sample career.
# Run:   godot --path . res://tests/career_preview.tscn             (saves res://career_shot.png and quits)
#        -- --stay       keep the window open instead
#        -- --fresh      a brand new career, nothing done
#        -- --maxed      every goal done
#        -- --out=NAME   save the screenshot as res://NAME.png instead

const Career = preload("res://scripts/career.gd")
const CareerPanel = preload("res://scripts/career_panel.gd")

var panel: Control
var career


func sample(voyage: int, profit: float, rating: float, pax: int, furious: int, walkouts: int, ports: Array, extra: Dictionary = {}) -> Dictionary:
	var s := {
		"voyage": voyage, "money": 3000.0 + profit, "profit": profit, "rating": rating, "reputation": rating,
		"pax": pax, "furious": furious, "queue_walkouts": walkouts, "days": 4, "ports_this_cruise": ports,
		"unlocked_ports": 3, "beds": 20,
		"rooms": {"checkin": 1, "cabins": 5, "buffet": 1, "toilet": 1, "bar": 0, "theatre": 0, "shop": 0, "pool": 0, "mess": 0, "desk": 0, "boutique": 0, "casino": 0},
		"stewards": 2, "cleaners": 1, "refit_levels": 0, "refit_maxed": 0,
		"tours_sold": 0, "casino_income": 0.0, "shop_income": 0.0,
	}
	for k in extra:
		s[k] = extra[k]
	return s


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := "career_shot"
	for a in args:
		if a.begins_with("--out="):
			out = a.substr(6)
	career = Career.new()
	var stats := sample(0, 0.0, -1.0, 0, 0, 0, [])
	if args.has("--maxed"):
		for g in Career.GOALS:
			career.done[g["id"]] = true
	elif not args.has("--fresh"):
		# Seven cruises of a middling career: a small ship growing into a 48-bed one.
		var rooms := {"checkin": 1, "cabins": 12, "buffet": 1, "toilet": 2, "bar": 1, "theatre": 0, "shop": 1, "pool": 1, "mess": 1, "desk": 1, "boutique": 0, "casino": 1}
		var big := {"beds": 48, "rooms": rooms, "unlocked_ports": 5, "refit_levels": 4, "refit_maxed": 1}
		var log: Array = [
			sample(1, 1450.0, 64.0, 16, 1, 2, ["sangria_sands"]),
			sample(2, 1820.0, 68.0, 18, 0, 1, ["flipflop_cay", "sangria_sands"]),
			sample(3, -350.0, 55.0, 19, 3, 4, ["sangria_sands"], {"refit_levels": 1}),
			sample(4, 2600.0, 71.0, 31, 0, 2, ["lilo_lagoon"], {"beds": 40, "refit_levels": 2, "tours_sold": 6}),
			sample(5, 3900.0, 74.0, 42, 1, 3, ["scaffoldia", "sangria_sands"], big.merged({"tours_sold": 11, "casino_income": 320.0})),
			sample(6, 4350.0, 77.0, 46, 0, 2, ["lilo_lagoon", "flipflop_cay"], big.merged({"tours_sold": 16, "casino_income": 610.0})),
			sample(7, 4700.0, 79.0, 47, 2, 0, ["scaffoldia"], big.merged({"tours_sold": 9, "casino_income": 540.0})),
		]
		for s in log:
			var got: Array = career.record_cruise(s)
			if not got.is_empty():
				print(career.report_text(got))
		stats = log[log.size() - 1].duplicate()
		stats["profit"] = 0.0
		stats["rating"] = -1.0
		career.check(stats)
	panel = CareerPanel.new()
	add_child(panel)
	panel.closed.connect(func() -> void:
		print("CLOSED  ", career.rank_name())
		get_tree().quit())
	panel.open(career, stats)
	if not args.has("--stay"):
		await get_tree().create_timer(1.5).timeout
		var path := ProjectSettings.globalize_path("res://%s.png" % out)
		get_viewport().get_texture().get_image().save_png(path)
		print("SHOT SAVED ", path)
		get_tree().quit()
