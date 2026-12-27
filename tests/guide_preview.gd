extends Control
# Stand-alone preview of the first-voyage tour over a mock-up of the game screen.
# Run:   godot --path . res://tests/guide_preview.tscn -- --step=cabins
#        saves res://guide_shot_cabins.png after a second and quits. Needs a real window.
#        -- --stay       keep the window open and play with it instead
#        -- --hint       show the step as it looks after 25 seconds stuck
# Steps: welcome checkin checkin_place cabins cabins_place buffet toilet stewards cleaner
#        provisions provisions_fill provisions_close forecast forecast_bad board
#        sea_boarding sea_speed sea_minds report_stars report_money farewell

const Guide = preload("res://scripts/guide.gd")

const ORDER := ["checkin", "cabins", "buffet", "toilet", "bar", "theatre", "shop", "pool", "mess", "desk", "boutique", "casino"]
const NAMES := ["Check-in\n$800", "Cabin Block\n$1500", "Buffet\n$2500", "Toilets\n$600", "Bar\n$1800", "Theatre\n$5000", "Gift Shop\n$2000", "Pool\n$3000", "Crew Mess\n$1200", "Tour Desk\n$1200", "Duty Free\n$3000", "Casino\n$6000"]
const C_BAR := Color(0.11, 0.16, 0.22)
const C_BTN := Color(0.17, 0.23, 0.31)
const C_TEXT := Color(0.9, 0.93, 0.96)

# name -> [step id, state overrides, rooms]
const BUILT := {"checkin": 1, "cabins": 3, "buffet": 1, "toilet": 1}
const CREWED := {"stewards": 2, "stewards_needed": 2, "cleaners": 1}
var presets := {
	"welcome": ["welcome", {}, {}],
	"checkin": ["checkin", {}, {}],
	"checkin_place": ["checkin", {"tool": "checkin"}, {}],
	"cabins": ["cabins", {}, {"checkin": 1, "cabins": 1}],
	"cabins_place": ["cabins", {"tool": "cabins"}, {"checkin": 1, "cabins": 2}],
	"buffet": ["buffet", {}, {"checkin": 1, "cabins": 3}],
	"toilet": ["toilet", {}, {"checkin": 1, "cabins": 3, "buffet": 1}],
	"stewards": ["stewards", {"stewards": 1, "stewards_needed": 2}, BUILT],
	"cleaner": ["cleaner", {"stewards": 2, "stewards_needed": 2}, BUILT],
	"provisions": ["provisions", CREWED, BUILT],
	"provisions_fill": ["provisions", CREWED.merged({"panel": "provisions"}), BUILT],
	"provisions_close": ["provisions", CREWED.merged({"panel": "provisions", "stocked": true}), BUILT],
	"forecast": ["forecast", CREWED.merged({"stocked": true, "forecast_net": 412.0}), BUILT],
	"forecast_bad": ["forecast", CREWED.merged({"stocked": true, "forecast_net": -380.0}), {"checkin": 1, "cabins": 3, "buffet": 1, "toilet": 1, "bar": 1}],
	"board": ["board", CREWED.merged({"stocked": true, "forecast_net": 412.0}), BUILT],
	"sea_boarding": ["sea_boarding", CREWED.merged({"phase": 1, "voyage": 1}), BUILT],
	"sea_speed": ["sea_speed", CREWED.merged({"phase": 2, "voyage": 1, "day": 1}), BUILT],
	"sea_minds": ["sea_minds", CREWED.merged({"phase": 2, "voyage": 1, "day": 2}), BUILT],
	"report_stars": ["report_stars", CREWED.merged({"phase": 4, "voyage": 1, "panel": "report"}), BUILT],
	"report_money": ["report_money", CREWED.merged({"phase": 4, "voyage": 1, "panel": "report"}), BUILT],
	"farewell": ["farewell", CREWED.merged({"phase": 4, "voyage": 1, "panel": "report"}), BUILT],
}

var guide: Control
var state := {}
var targets := {}
var boxes: Array = []          # [Rect2, text] mock buttons


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var which := "welcome"
	for a in args:
		if a.begins_with("--step="):
			which = a.substr(7)
	if not presets.has(which):
		print("Unknown step '%s'. Try one of: %s" % [which, ", ".join(presets.keys())])
		get_tree().quit(1)
		return
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var p: Array = presets[which]
	state = {"phase": 0, "rooms": {}, "stewards": 0, "stewards_needed": 0, "cleaners": 0, "money": 20000.0,
		"tool": "", "forecast_net": 0.0, "stocked": false, "panel": "", "voyage": 0, "speed": 1, "day": 0}
	for k in p[1]:
		state[k] = p[1][k]
	state["rooms"] = (p[2] as Dictionary).duplicate()
	_mock_hud()
	guide = Guide.new()
	add_child(guide)
	guide.finished.connect(func(skipped: bool) -> void: print("FINISHED skipped=%s" % skipped))
	guide.start()
	guide.jump_to(str(p[0]))
	if args.has("--hint"):
		guide.tick(0.01, state, targets)
		guide.step_t = Guide.HINT_AFTER
	if not args.has("--stay"):
		await get_tree().create_timer(1.0).timeout
		print("STEP %s  bubble %s  target %s" % [guide.step_id(), guide.bubble_rect(), guide.target_rect()])
		var path := ProjectSettings.globalize_path("res://guide_shot_%s.png" % which)
		get_viewport().get_texture().get_image().save_png(path)
		print("SHOT SAVED ", path)
		get_tree().quit()


func _process(delta: float) -> void:
	if guide != null:
		guide.tick(delta, state, targets)


func _mock_hud() -> void:
	for i in ORDER.size():
		var r := Rect2(8.0 + 81.0 * i, 650, 79, 44)
		targets["build:" + str(ORDER[i])] = r
		boxes.append([r, NAMES[i]])
	targets["hire_steward"] = Rect2(262, 706, 96, 32)
	targets["hire_cleaner"] = Rect2(406, 706, 96, 32)
	targets["provisions"] = Rect2(680, 706, 82, 32)
	targets["board"] = Rect2(1132, 706, 138, 32)
	targets["speed"] = Rect2(1096, 4, 177, 32)
	targets["info"] = Rect2(10, 742, 1260, 20)
	targets["deck"] = Rect2(70, 254, 180, 120)
	targets["gangway"] = Rect2(10, 344, 30, 30)
	targets["tannoy"] = Rect2(620, 10, 315, 24)
	targets["report"] = Rect2(340, 44, 600, 714)
	targets["report_next"] = Rect2(550, 716, 180, 36)
	targets["goals"] = Rect2(944, 4, 70, 32)
	targets["menu"] = Rect2(1018, 4, 70, 32)
	boxes.append([targets["hire_steward"], "Hire steward"])
	boxes.append([Rect2(360, 706, 40, 32), "Fire"])
	boxes.append([targets["hire_cleaner"], "Hire cleaner"])
	boxes.append([Rect2(504, 706, 40, 32), "Fire"])
	boxes.append([Rect2(556, 706, 62, 32), "Voyage"])
	boxes.append([Rect2(622, 706, 54, 32), "Tours"])
	boxes.append([targets["provisions"], "Provisions"])
	boxes.append([Rect2(978, 706, 68, 32), "Jam map"])
	boxes.append([Rect2(1050, 706, 78, 32), "Add deck"])
	boxes.append([targets["board"], "BOARD"])
	boxes.append([targets["goals"], "Goals"])
	boxes.append([targets["menu"], "Menu"])
	var sx := 1096.0
	for s in ["II", "1x", "2x", "4x"]:
		boxes.append([Rect2(sx, 4, 42, 32), s])
		sx += 45.0


func _box(r: Rect2, text: String, font: Font, size: int = 11) -> void:
	draw_rect(r, C_BTN)
	var lines := text.split("\n")
	var y := r.position.y + r.size.y * 0.5 - float(lines.size()) * 7.0 + 11.0
	for l in lines:
		draw_string(font, Vector2(r.position.x, y), l, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, size, C_TEXT)
		y += 15.0


func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(0, 0, 1280, 764), Color(0.13, 0.38, 0.56))
	draw_rect(Rect2(10, 44, 630, 600), Color(0.72, 0.62, 0.42))
	draw_colored_polygon(PackedVector2Array([Vector2(640, 44), Vector2(850, 254), Vector2(850, 434), Vector2(640, 644)]), Color(0.72, 0.62, 0.42))
	draw_rect(targets["gangway"], Color(0.3, 0.3, 0.34))
	draw_string(font, Vector2(12, 340), "GANGWAY", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color.WHITE)
	draw_rect(Rect2(0, 0, 1280, 40), C_BAR)
	draw_rect(Rect2(0, 646, 1280, 118), C_BAR)
	draw_string(font, Vector2(12, 26), "$20000   |   In port   |   Aboard 0 / 12 beds   |   Mood -", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, C_TEXT)
	draw_string(font, Vector2(620, 27), "BING BONG: Welcome, Captain. Build a check-i", HORIZONTAL_ALIGNMENT_LEFT, 315, 14, Color(1.0, 0.9, 0.5))
	draw_string(font, Vector2(10, 727), "Crew: 2 stewards, 1 cleaners  $165/day", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, C_TEXT)
	draw_string(font, Vector2(10, 757), "Forecast: 9 passengers, about $2100 in, $1688 out = +$412.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_TEXT)
	for b in boxes:
		_box(b[0], b[1], font)
	var panel := str(state.get("panel", ""))
	if panel == "provisions":
		draw_rect(Rect2(0, 0, 1280, 764), Color(0.04, 0.09, 0.14, 0.96))
		draw_string(font, Vector2(16, 28), "PROVISIONS  -  Port Sunburn", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1.0, 0.9, 0.5))
		for x in [16.0, 437.0, 858.0]:
			draw_rect(Rect2(x, 58, 406, 462), C_BAR)
		draw_rect(Rect2(16, 530, 1248, 222), C_BAR)
		draw_string(font, Vector2(32, 556), "THE HOLD", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.9, 0.5))
		draw_rect(Rect2(32, 570, 1216, 24), Color(0.08, 0.12, 0.16))
		draw_string(font, Vector2(32, 650), "Spent this visit: $0", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, C_TEXT)
		draw_string(font, Vector2(32, 678), "Funds left: $9200", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.6, 0.95, 0.65))
		_box(Guide.PROV_AUTO, "Auto-fill to recommended\n212 units for $640", font, 14)
		_box(Guide.PROV_DONE, "Done", font, 16)
	elif panel == "report":
		draw_rect(targets["report"], Color(0.09, 0.12, 0.17, 0.98))
		draw_rect(targets["report"], Color(0.95, 0.85, 0.5), false, 2.0)
		var lines := ["CRUISE 1 REPORT", "", "Passengers: 9      Rating: *** (63%)", "Ticket sales:   $1782", "Onboard spend:  $410", "Crew wages:    -$660", "Profit:         $388", "", "Top complaints:", "  3x  The queue for the buffet", "  1x  Nothing to do"]
		var y := 76.0
		for l in lines:
			draw_string(font, Vector2(364, y), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, C_TEXT)
			y += 22.0
		_box(targets["report_next"], "Back to port", font, 14)
