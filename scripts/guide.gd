extends Control
# The first-voyage tour: one short prompt at a time, in a speech bubble that points at
# the thing to click. It never blocks the screen: the root ignores the mouse and only
# the bubble's two buttons take clicks.
#
# The game owns this node and calls tick() every frame with a snapshot of its state and
# the screen rectangles of the things worth pointing at. Steps advance when the state
# shows the player did the thing. Nothing here touches the simulation or the global
# random generator.
#
#   var guide = Guide.new(); hud_layer.add_child(guide)
#   guide.finished.connect(func(skipped): ...)     # remember it, so it never comes back
#   guide.start()
#   guide.tick(real_delta, state, targets)         # every frame, with the unscaled delta
#
# State keys (all optional, read with defaults): phase, rooms, beds, stewards,
# stewards_needed, cleaners, money, tool, forecast_net, stocked, panel, voyage, speed, day.
# Target names: build:<room id>, hire_steward, hire_cleaner, provisions, board, speed,
# info, deck, gangway, tannoy, report, report_next, goals, menu, and (optional, inside
# the Provisions panel) provisions_auto and provisions_done.

signal finished(skipped: bool)

const SCREEN := Vector2(1280, 764)
const TOP_BAR := 40.0          # the HUD's top bar ends here
const BOTTOM_HUD := 704.0      # the HUD's bottom strip starts here
const MARGIN := 8.0
const GAP := 22.0              # between the bubble and its target: room for the pointer and ring
const TAIL := 13.0             # length of the pointer triangle
const PAD := 14.0
const WIDTH := 330.0
const WIDTH_NARROW := 290.0
const HINT_AFTER := 25.0       # seconds stuck on an action step before the extra hint
const AUTO_DISMISS := 12.0     # seconds an at-sea prompt stays up
const CABINS_WANTED := 4
const WORD_LIMIT := 30

const C_PAPER := Color("f6ecd2")
const C_INK := Color("14304a")
const C_BRASS := Color("e2b04a")
const C_CORAL := Color("e8604c")

# Where the Provisions panel keeps its two big buttons, used when the game does not
# pass "provisions_auto" / "provisions_done" targets.
const PROV_AUTO := Rect2(616, 634, 400, 56)
const PROV_DONE := Rect2(1032, 634, 216, 56)

const CHAPTERS := 13
# kind: "do" advances when the state says it is done; "info" has a button.
# auto: seconds before an info prompt dismisses itself (0 = wait for the button).
const STEPS := [
	{"id": "welcome", "chapter": 1, "kind": "info", "auto": 0.0},
	{"id": "checkin", "chapter": 2, "kind": "do", "auto": 0.0},
	{"id": "cabins", "chapter": 3, "kind": "do", "auto": 0.0},
	{"id": "buffet", "chapter": 4, "kind": "do", "auto": 0.0},
	{"id": "toilet", "chapter": 5, "kind": "do", "auto": 0.0},
	{"id": "bar", "chapter": 6, "kind": "do", "auto": 0.0},
	{"id": "stewards", "chapter": 7, "kind": "do", "auto": 0.0},
	{"id": "cleaner", "chapter": 8, "kind": "do", "auto": 0.0},
	{"id": "provisions", "chapter": 9, "kind": "do", "auto": 0.0},
	{"id": "forecast", "chapter": 10, "kind": "info", "auto": 0.0},
	{"id": "board", "chapter": 11, "kind": "do", "auto": 0.0},
	{"id": "sea_boarding", "chapter": 12, "kind": "info", "auto": AUTO_DISMISS},
	{"id": "sea_speed", "chapter": 12, "kind": "info", "auto": AUTO_DISMISS},
	{"id": "sea_minds", "chapter": 12, "kind": "info", "auto": AUTO_DISMISS},
	{"id": "report_stars", "chapter": 13, "kind": "info", "auto": 0.0},
	{"id": "report_money", "chapter": 13, "kind": "info", "auto": 0.0},
	{"id": "report_wear", "chapter": 13, "kind": "info", "auto": 0.0},
	{"id": "report_decks", "chapter": 13, "kind": "info", "auto": 0.0},
	{"id": "farewell", "chapter": 13, "kind": "info", "auto": 0.0},
]

# Every line the tour can say. %d slots are filled from the state.
const COPY := {
	"welcome": "BING BONG. Welcome aboard, Captain. One empty ship, one full bank account. Your job: fill the first without emptying the second.",
	"checkin_pick": "Nobody boards without paperwork. Click Check-in, down here.",
	"checkin_place": "Now click the deck near the gangway. R turns the door. Right-click cancels.",
	"cabins_pick": "Passengers insist on beds. Build FOUR Cabin Blocks: with fewer, this ship cannot pay its way.",
	"cabins_place": "Click the deck for each one. Four blocks is sixteen beds, and beds are what you sell.",
	"buffet_pick": "People eat. Constantly. Build a Buffet before they start eyeing the lifeboat rations.",
	"buffet_place": "Somewhere central. It will be busy. It is always busy.",
	"toilet_pick": "People eat; consequences follow. Build Toilets.",
	"toilet_place": "Near the Buffet is traditional. Click the deck.",
	"bar_pick": "Bored passengers demand refunds, and a ship with nothing to do is a floating waiting room. Build a Bar.",
	"bar_place": "Anywhere with elbow room. The Bar is your fun and your best earner.",
	"stewards": "Any room that serves people needs a steward, or it stays CLOSED. Hire %d more.",
	"cleaner": "Now a cleaner. One will do. The Toilets do not clean themselves; we have checked.",
	"provisions_open": "The hold is empty. Passengers notice that sort of thing by lunchtime. Open Provisions.",
	"provisions_fill": "Press the big Auto-fill button. It buys food, drink and gifts for the whole trip.",
	"provisions_close": "Fully stocked. Press Done and we can get on.",
	"forecast_good": "This is the forecast for the coming cruise. Yours says a profit of $%d. Looking smug is permitted.",
	"forecast_bad": "The forecast beside BOARD says Loss. Build another Cabin Block: more beds, more tickets.",
	"forecast_bad_place": "Click a clear patch of deck. The forecast beside BOARD will tell you when the sums come right.",
	"forecast_tool": "Right-click to put your tool away, and we will look at the forecast beside BOARD.",
	"board": "Shipshape. Press BOARD to let the public in. After that it is too late to change your mind.",
	"sea_boarding": "Here they come. This is the tannoy. It tells you what is going wrong, promptly and with relish.",
	"sea_speed": "We are at sea. These set the pace: pause, 1x, 2x and 4x. Space also pauses, for a quiet think.",
	"sea_minds": "Click any passenger to read their mind. Queues grow from the door arrows: a long one means build another room.",
	"report_stars": "The cruise report. Stars are how happy they went home. Happier ships sell more beds, at dearer tickets.",
	"report_money": "Profit is tickets and spending, less everything else. Top complaints tell you what to fix first.",
	"report_wear": "One warning. Busy rooms wear out, and by the third cruise something will say OUT OF ORDER. An engineer from the Purser's Office prevents it.",
	"report_one_deck": "One for later. This deck is all the Duchess has: the paddles are in the way of another. When it is full, make every room on it earn its place.",
	"report_decks_fitted": "One for later. She came with an upper deck and two lifts. The Tab key swaps between the floors, and Stairs from Build add another way up.",
	"report_decks": "One for later. When this deck is full, View sells an upper deck. Stairs or a lift from Build join the two, and the Tab key swaps between them.",
	"farewell": "That's the tour. The ship is yours, Captain.",
}

# One extra line for a player who has sat on a step for HINT_AFTER seconds.
const HINTS := {
	"checkin": "Stuck? Press Build, bottom left, then Check-in, then any empty patch of deck.",
	"cabins": "Each block is $1,500 and sleeps four. You can afford it.",
	"buffet": "Build, then Buffet, then a clear patch of deck four tiles by three.",
	"toilet": "Build, then Toilets, then a gap two tiles by two.",
	"bar": "Build, then Bar, then a clear patch of deck. $1,800 well spent.",
	"stewards": "Press Crew, then the big Hire button. $60 a day each.",
	"cleaner": "Press Crew, pick Cleaner, then Hire. $45 a day.",
	"provisions": "Short of cash? Buy what you can, then press BOARD anyway.",
	"board": "BOARD may grumble first. Read the tannoy, then press it again.",
}

const BUTTONS := {
	"welcome": "Show me the ropes",
	"farewell": "Aye aye",
}

var active := false
var idx := 0
var clock := 0.0               # animation time
var step_t := 0.0              # seconds the current prompt has been on screen
var gap_t := 0.0               # seconds since the last prompt went away
var showing := false           # false while waiting for the moment a prompt belongs to

var bubble := Rect2()
var target := Rect2()
var has_target := false
var aim := Vector2.ZERO        # the spot on the target the pointer nods at
var side := ""                 # which side of the bubble the pointer leaves from
var cur_text := ""
var cur_hint := ""
var cur_progress := ""
var layout_key := ""

var holder: Control
var lbl_text: Label
var lbl_progress: Label
var lbl_hint: Label
var btn_main: Button
var btn_skip: Button
var sb_bubble: StyleBoxFlat
var sb_ring: StyleBoxFlat
var sb_pill: StyleBoxFlat
var counter_text := ""
var counter_rect := Rect2()


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 50
	visible = false
	holder = Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	lbl_text = _label(15, C_INK)
	lbl_progress = _label(14, C_CORAL)
	lbl_hint = _label(13, Color(C_INK, 0.78))
	btn_main = Button.new()
	btn_main.focus_mode = Control.FOCUS_NONE
	btn_main.add_theme_font_size_override("font_size", 14)
	btn_main.pressed.connect(_on_main)
	holder.add_child(btn_main)
	btn_skip = Button.new()
	btn_skip.text = "Skip tour"
	btn_skip.flat = true
	btn_skip.focus_mode = Control.FOCUS_NONE
	btn_skip.add_theme_font_size_override("font_size", 12)
	btn_skip.add_theme_color_override("font_color", Color(C_INK, 0.7))
	btn_skip.add_theme_color_override("font_hover_color", C_CORAL)
	btn_skip.add_theme_color_override("font_pressed_color", C_CORAL)
	btn_skip.pressed.connect(_on_skip)
	holder.add_child(btn_skip)
	sb_bubble = StyleBoxFlat.new()
	sb_bubble.bg_color = C_PAPER
	sb_bubble.border_color = C_INK
	sb_bubble.set_border_width_all(2)
	sb_bubble.set_corner_radius_all(12)
	sb_bubble.shadow_color = Color(0, 0, 0, 0.28)
	sb_bubble.shadow_size = 7
	sb_bubble.shadow_offset = Vector2(0, 4)
	sb_bubble.anti_aliasing = true
	sb_ring = StyleBoxFlat.new()
	sb_ring.draw_center = false
	sb_ring.set_corner_radius_all(9)
	sb_ring.anti_aliasing = true
	sb_pill = StyleBoxFlat.new()
	sb_pill.bg_color = C_INK
	sb_pill.set_corner_radius_all(9)
	sb_pill.anti_aliasing = true


func _label(font_size: int, colour: Color) -> Label:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", colour)
	l.add_theme_constant_override("line_spacing", 2)
	holder.add_child(l)
	return l


# ---------------------------------------------------------------- public API
func start() -> void:
	idx = 0
	clock = 0.0
	step_t = 0.0
	gap_t = 0.0
	showing = false
	layout_key = ""
	active = true
	visible = true
	holder.visible = false
	queue_redraw()


# Hide without telling anyone.
func stop() -> void:
	active = false
	showing = false
	visible = false


func is_active() -> bool:
	return active


func step_id() -> String:
	if not active or idx < 0 or idx >= STEPS.size():
		return ""
	return str(STEPS[idx]["id"])


# True while a prompt is actually on screen (false while it waits for its moment).
func is_showing() -> bool:
	return active and showing


func bubble_rect() -> Rect2:
	return bubble if is_showing() else Rect2()


func target_rect() -> Rect2:
	return target if is_showing() and has_target else Rect2()


func prompt_text() -> String:
	return cur_text if is_showing() else ""


func hint_text() -> String:
	return cur_hint if is_showing() else ""


func progress_text() -> String:
	return cur_progress if is_showing() else ""


func counter() -> String:
	return counter_text


# Jump straight to a step, for previews and screenshots. tick() will still move on
# from it if the state says it is already done.
func jump_to(id: String) -> void:
	for i in STEPS.size():
		if str(STEPS[i]["id"]) == id:
			if not active:
				start()
			idx = i
			showing = false
			step_t = 0.0
			gap_t = 999.0
			return


func tick(delta: float, s: Dictionary, targets: Dictionary) -> void:
	if not active:
		return
	clock += delta
	# Leave behind every step the player has already dealt with.
	var guard := 0
	while active and guard <= STEPS.size():
		guard += 1
		var sid := step_id()
		if _stale(sid, s) or (str(STEPS[idx]["kind"]) == "do" and _done(sid, s)):
			_advance()
		else:
			break
	if not active:
		return
	var id := step_id()
	if not _due(id, s) or _panel_in_the_way(id, s):
		if showing:
			showing = false
			holder.visible = false
			queue_redraw()
		gap_t += delta
		return
	if not showing:
		showing = true
		step_t = 0.0
		layout_key = ""
	step_t += delta
	var auto: float = STEPS[idx]["auto"]
	if auto > 0.0 and step_t > auto:
		_advance()
		if not active:
			return
		showing = false
		holder.visible = false
		queue_redraw()
		return
	_compose(id, s, targets)
	holder.visible = true
	modulate.a = clampf(step_t / 0.18, 0.0, 1.0)
	queue_redraw()


# ---------------------------------------------------------------- step rules
static func _rooms(s: Dictionary, type: String) -> int:
	var r = s.get("rooms", {})
	if r is Dictionary:
		return int(r.get(type, 0))
	return 0


static func _phase(s: Dictionary) -> int:
	return int(s.get("phase", 0))


# The player did the thing this step asks for.
func _done(id: String, s: Dictionary) -> bool:
	match id:
		"checkin":
			return _rooms(s, "checkin") >= 1
		"cabins":
			return _rooms(s, "cabins") >= CABINS_WANTED
		"buffet":
			return _rooms(s, "buffet") >= 1
		"toilet":
			return _rooms(s, "toilet") >= 1
		"bar":
			return _rooms(s, "bar") >= 1
		"stewards":
			return int(s.get("stewards", 0)) >= maxi(1, int(s.get("stewards_needed", 1)))
		"cleaner":
			return int(s.get("cleaners", 0)) >= 1
		"provisions":
			return bool(s.get("stocked", false)) and str(s.get("panel", "")) != "provisions"
		"board":
			return _phase(s) != 0
	return false


# The moment for this step has passed: drop it without showing it.
func _stale(id: String, s: Dictionary) -> bool:
	var ph := _phase(s)
	var home_again := ph == 0 and int(s.get("voyage", 0)) >= 1
	if id.begins_with("report") or id == "farewell":
		return home_again
	if id.begins_with("sea_"):
		return ph == 4 or home_again
	return ph != 0        # everything else is a job for port, before the first sailing


# Now is the time to show this step (the at-sea and report prompts wait their turn).
func _due(id: String, s: Dictionary) -> bool:
	var ph := _phase(s)
	match id:
		"sea_boarding":
			return ph >= 1
		"sea_speed":
			return ph == 2 and gap_t >= 3.0
		"sea_minds":
			return ph == 2 and (int(s.get("day", 0)) >= 2 or gap_t >= 45.0)
		"report_stars":
			return ph == 4
		"report_money", "report_wear", "report_decks", "farewell":
			return ph == 4 and gap_t >= 0.4
	return true


# Another overlay is open over the thing the prompt would point at: wait for it to close.
func _panel_in_the_way(id: String, s: Dictionary) -> bool:
	var panel := str(s.get("panel", ""))
	if panel == "" or panel == "report":
		return false
	if panel == "provisions" and id == "provisions":
		return false
	if panel == "crew":
		return false      # the Purser's Office leaves the menu bar in reach, and hiring happens inside it
	return true


# The words for this step in this state: {"text", "progress", "button"}.
func _words(id: String, s: Dictionary) -> Dictionary:
	var held := str(s.get("tool", ""))
	var out := {"text": str(COPY.get(id, "")), "progress": "", "button": ""}
	match id:
		"report_decks":
			out["text"] = COPY[str(s.get("decks", "report_decks"))]      # what another deck means on this hull (scripts/hulls.gd)
		"checkin", "buffet", "toilet", "bar":
			out["text"] = COPY[id + ("_place" if held == id else "_pick")]
		"cabins":
			out["text"] = COPY["cabins_place" if held == "cabins" else "cabins_pick"]
			out["progress"] = "Cabin Blocks: %d of %d" % [mini(_rooms(s, "cabins"), CABINS_WANTED), CABINS_WANTED]
		"stewards":
			var have := int(s.get("stewards", 0))
			var need := maxi(1, int(s.get("stewards_needed", 1)))
			out["text"] = str(COPY["stewards"]) % maxi(1, need - have)
			out["progress"] = "Stewards: %d of %d" % [mini(have, need), need]
		"provisions":
			if str(s.get("panel", "")) != "provisions":
				out["text"] = COPY["provisions_open"]
			elif bool(s.get("stocked", false)):
				out["text"] = COPY["provisions_close"]
			else:
				out["text"] = COPY["provisions_fill"]
		"forecast":
			var net := float(s.get("forecast_net", 0.0))
			if net < 0.0:
				out["text"] = COPY["forecast_bad_place" if held == "cabins" else "forecast_bad"]
				return out      # no button: the way on is to build
			elif held != "":
				out["text"] = COPY["forecast_tool"]
			else:
				out["text"] = str(COPY["forecast_good"]) % int(net)
	if str(STEPS[idx]["kind"]) == "info":
		out["button"] = str(BUTTONS.get(id, "Got it"))
	return out


# Names of the things this step would like to point at, best first.
func _wants(id: String, s: Dictionary) -> Array:
	var held := str(s.get("tool", ""))
	match id:
		"checkin":
			return ["deck", "gangway"] if held == "checkin" else ["build:checkin"]
		"cabins", "buffet", "toilet", "bar":
			return ["deck"] if held == id else ["build:" + id]
		"stewards":
			return ["hire_steward"]
		"cleaner":
			return ["hire_cleaner"]
		"provisions":
			if str(s.get("panel", "")) != "provisions":
				return ["provisions"]
			return ["provisions_done"] if bool(s.get("stocked", false)) else ["provisions_auto"]
		"forecast":
			if float(s.get("forecast_net", 0.0)) < 0.0:
				return ["deck"] if held == "cabins" else ["build:cabins"]
			return ["info"]
		"board":
			return ["board"]
		"sea_boarding":
			return ["tannoy"]
		"sea_speed":
			return ["speed"]
		"sea_minds":
			return ["deck"]
		"report_stars", "report_money", "report_wear", "report_decks":
			return ["report"]
		"farewell":
			return ["report_next", "report"]
	return []


# ---------------------------------------------------------------- layout
func _screen() -> Vector2:
	return size if size.x > 100.0 and size.y > 100.0 else SCREEN


func _compose(id: String, s: Dictionary, targets: Dictionary) -> void:
	var w := _words(id, s)
	cur_text = str(w["text"])
	cur_progress = str(w["progress"])
	cur_hint = ""
	if str(STEPS[idx]["kind"]) == "do" and step_t >= HINT_AFTER:
		cur_hint = str(HINTS.get(id, ""))
	counter_text = "%d of %d" % [int(STEPS[idx]["chapter"]), CHAPTERS]
	var in_panel := str(s.get("panel", "")) == "provisions"

	# What to point at.
	has_target = false
	target = Rect2()
	for nm in _wants(id, s):
		var r = targets.get(nm)
		if r == null and nm == "provisions_auto":
			r = PROV_AUTO
		if r == null and nm == "provisions_done":
			r = PROV_DONE
		if r is Rect2 and r.size.x > 0.0 and r.size.y > 0.0:
			var clipped: Rect2 = r.intersection(Rect2(Vector2.ZERO, _screen()))
			if clipped.size.x > 0.0 and clipped.size.y > 0.0:
				target = clipped
				has_target = true
				break

	# Lay the words out (only when they change) to learn how big the bubble is.
	var width := WIDTH_NARROW if (in_panel or id == "farewell" or id.begins_with("report")) else WIDTH
	var key := "%s|%s|%s|%s|%s|%d" % [id, cur_text, cur_progress, cur_hint, str(w["button"]), int(width)]
	if key != layout_key:
		layout_key = key
		_fit(width, str(w["button"]))

	# Things worth not sitting on, besides the target itself.
	var avoid: Array = []
	if id == "farewell" or id.begins_with("report"):
		var rep = targets.get("report")
		if rep is Rect2:
			avoid.append(rep)
	var prefer := ""
	if in_panel:
		prefer = "above" if bool(s.get("stocked", false)) else "left"
	aim = target.get_center()
	if has_target and target.size.x > 700.0:
		aim.x = target.position.x + 200.0      # a line of text: point at where it starts
	var placed := place(bubble.size, target, has_target, prefer, avoid, in_panel, aim.x if has_target else -1.0)
	bubble.position = placed["rect"].position
	side = str(placed["side"])
	holder.position = bubble.position


# Size the labels and buttons for a bubble `width` wide; sets bubble.size.
func _fit(width: float, button: String) -> void:
	var inner := width - PAD * 2.0
	var skip_size: Vector2 = btn_skip.get_combined_minimum_size()
	skip_size.x = maxf(skip_size.x, 64.0)
	btn_skip.size = Vector2(skip_size.x, 24.0)
	btn_skip.position = Vector2(width - PAD - skip_size.x + 6.0, 8.0)
	counter_rect = Rect2(PAD - 2.0, 10.0, 66.0, 20.0)
	var y := 38.0
	y = _fit_label(lbl_text, cur_text, inner, y, 0.0)
	y = _fit_label(lbl_progress, cur_progress, inner, y, 6.0)
	y = _fit_label(lbl_hint, cur_hint, inner, y, 6.0)
	btn_main.visible = button != ""
	if button != "":
		btn_main.text = button
		var bs: Vector2 = btn_main.get_combined_minimum_size()
		bs = Vector2(maxf(bs.x + 20.0, 92.0), maxf(bs.y, 30.0))
		btn_main.size = bs
		btn_main.position = Vector2(width - PAD - bs.x, y + 10.0)
		y += 10.0 + bs.y
	bubble.size = Vector2(width, y + PAD)


func _fit_label(l: Label, text: String, inner: float, y: float, gap: float) -> float:
	l.visible = text != ""
	if text == "":
		return y
	l.text = text
	l.position = Vector2(PAD, y + gap)
	l.size = Vector2(inner, 0.0)
	var font := l.get_theme_font("font")
	var fs := l.get_theme_font_size("font_size")
	var h := 0.0
	if font != null:
		var lines := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, inner, fs)
		var n := maxi(1, int(round(lines.y / maxf(1.0, font.get_height(fs)))))
		h = lines.y + float(n - 1) * 2.0
	h = maxf(h, l.get_minimum_size().y)
	l.size = Vector2(inner, h)
	return y + gap + h


# Where a bubble of `bsize` goes so that it points at `t` without covering it, stays on
# screen and keeps off the HUD bars where it can. Returns {"rect": Rect2, "side": String};
# side is the bubble edge the pointer leaves from ("" for none).
# `free` drops the HUD-bar rule, for when a full-screen panel is open over the HUD.
func place(bsize: Vector2, t: Rect2, pointed: bool, prefer: String = "", avoid: Array = [], free: bool = false, aim_x: float = -1.0) -> Dictionary:
	var scr := _screen()
	var lo := Vector2(MARGIN, MARGIN)
	var hi := Vector2(maxf(MARGIN, scr.x - bsize.x - MARGIN), maxf(MARGIN, scr.y - bsize.y - MARGIN))
	if not pointed:
		var deck_h := BOTTOM_HUD - TOP_BAR
		var p := Vector2((scr.x - bsize.x) * 0.5, TOP_BAR + (deck_h - bsize.y) * 0.42)
		return {"rect": Rect2(p.clamp(lo, hi), bsize), "side": ""}
	var keep := t.grow(1.0)
	var c := t.get_center()
	if aim_x >= 0.0:
		c.x = aim_x          # a long thin target: stand by the end that matters
	var best_side := ""
	var best_pos := Vector2.ZERO
	var best := INF
	var deck_lo := TOP_BAR + 4.0
	var deck_hi := maxf(deck_lo, BOTTOM_HUD - 4.0 - bsize.y)
	# Try each side of the target, then each side of anything else worth keeping clear of
	# (a pointer at a button inside the report should stand beside the report).
	var anchors: Array = [t]
	for a in avoid:
		if a is Rect2:
			anchors.append(a)
	for anchor in anchors:
		var ar: Rect2 = anchor
		var spots := {
			"above": Vector2(c.x - bsize.x * 0.5, ar.position.y - GAP - bsize.y),
			"below": Vector2(c.x - bsize.x * 0.5, ar.end.y + GAP),
			"left": Vector2(ar.position.x - GAP - bsize.x, c.y - bsize.y * 0.5),
			"right": Vector2(ar.end.x + GAP, c.y - bsize.y * 0.5),
		}
		for sd in ["above", "below", "right", "left"]:
			var want: Vector2 = spots[sd]
			# Each side is tried where it falls and again slid into the deck area, off the HUD bars.
			var tries: Array = [want]
			if not free:
				tries.append(Vector2(want.x, clampf(want.y, deck_lo, deck_hi)))
			for w in tries:
				var pos: Vector2 = (w as Vector2).clamp(lo, hi)
				var cand := Rect2(pos, bsize)
				if cand.intersects(keep):
					continue
				var cost := _cost(cand, t, avoid, free)
				if sd == prefer:
					cost -= 400.0
				if cost < best:
					best = cost
					best_side = sd
					best_pos = pos
	if best_side == "":
		# A huge or awkward target: try a coarse grid and take the least bad free spot.
		var gy := lo.y
		while gy <= hi.y:
			var gx := lo.x
			while gx <= hi.x:
				var cell := Rect2(Vector2(gx, gy), bsize)
				if not cell.intersects(keep):
					var cell_cost := _cost(cell, t, avoid, free)
					if cell_cost < best:
						best = cell_cost
						best_pos = cell.position
						best_side = "grid"
				gx += 24.0
			gy += 24.0
	if best_side == "":
		return {"rect": Rect2(hi, bsize), "side": ""}      # nowhere is clear
	# Which way the pointer goes depends on where the bubble ended up, not which try won.
	var got := Rect2(best_pos, bsize)
	var dx := maxf(keep.position.x - got.end.x, got.position.x - keep.end.x)      # sideways gap
	var dy := maxf(keep.position.y - got.end.y, got.position.y - keep.end.y)      # up-and-down gap
	if dy >= dx:
		best_side = "above" if got.end.y <= keep.position.y else "below"
	else:
		best_side = "left" if got.end.x <= keep.position.x else "right"
	# "above" means the bubble sits above the target, so its pointer leaves the bottom edge.
	var edge: String = {"above": "bottom", "below": "top", "left": "right", "right": "left"}[best_side]
	return {"rect": Rect2(best_pos, bsize), "side": edge}


func _cost(r: Rect2, t: Rect2, avoid: Array, free: bool) -> float:
	var cost := r.get_center().distance_to(t.get_center()) * 0.5
	cost += _overlap(r, t.grow(GAP - 4.0)) * 0.5      # too close to leave room for the pointer
	if not free:
		var scr := _screen()
		cost += _overlap(r, Rect2(0, 0, scr.x, TOP_BAR)) * 0.05
		cost += _overlap(r, Rect2(0, BOTTOM_HUD, scr.x, scr.y - BOTTOM_HUD)) * 0.05
	for a in avoid:
		if a is Rect2:
			cost += _overlap(r, a) * 0.05
	return cost


static func _overlap(a: Rect2, b: Rect2) -> float:
	var i := a.intersection(b)
	return maxf(0.0, i.size.x) * maxf(0.0, i.size.y)


# ---------------------------------------------------------------- drawing
func _draw() -> void:
	if not is_showing():
		return
	if has_target:
		_draw_ring()
	draw_style_box(sb_bubble, bubble)
	if has_target and side != "":
		_draw_tail()
	# The step counter: brass on a navy pill.
	var pill := Rect2(bubble.position + counter_rect.position, counter_rect.size)
	draw_style_box(sb_pill, pill)
	var font := get_theme_default_font()
	if font != null:
		draw_string(font, pill.position + Vector2(0, 15), counter_text, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 12, C_BRASS)


func _draw_ring() -> void:
	var pulse := 0.5 + 0.5 * sin(clock * 5.0)
	# A ripple that swells and fades, then the steady ring on top.
	var ripple := fmod(clock * 0.9, 1.0)
	sb_ring.set_border_width_all(2)
	sb_ring.border_color = Color(C_CORAL, 0.55 * (1.0 - ripple))
	draw_style_box(sb_ring, _on_screen(target.grow(5.0 + 14.0 * ripple)))
	sb_ring.set_border_width_all(3)
	sb_ring.border_color = C_BRASS.lerp(C_CORAL, pulse * 0.6)
	draw_style_box(sb_ring, _on_screen(target.grow(3.0 + 2.5 * pulse)))


func _on_screen(r: Rect2) -> Rect2:
	return r.intersection(Rect2(Vector2(1, 1), _screen() - Vector2(2, 2)))


# The little triangle on the bubble's edge, nodding towards the target.
func _draw_tail() -> void:
	var c := aim
	var inset := 24.0
	var base := Vector2.ZERO
	var out := Vector2.ZERO
	match side:
		"bottom":
			base = Vector2(clampf(c.x, bubble.position.x + inset, bubble.end.x - inset), bubble.end.y)
			out = Vector2.DOWN
		"top":
			base = Vector2(clampf(c.x, bubble.position.x + inset, bubble.end.x - inset), bubble.position.y)
			out = Vector2.UP
		"left":
			base = Vector2(bubble.position.x, clampf(c.y, bubble.position.y + inset, bubble.end.y - inset))
			out = Vector2.LEFT
		"right":
			base = Vector2(bubble.end.x, clampf(c.y, bubble.position.y + inset, bubble.end.y - inset))
			out = Vector2.RIGHT
		_:
			return
	var along := Vector2(out.y, out.x).abs()
	var bob := 2.0 * sin(clock * 5.0)
	var a := base - along * 10.0 - out * 3.0
	var b := base + along * 10.0 - out * 3.0
	var tip := base + out * (TAIL + bob)
	draw_colored_polygon(PackedVector2Array([a, b, tip]), C_PAPER)
	var a_edge := base - along * 10.0 - out * 1.0
	var b_edge := base + along * 10.0 - out * 1.0
	draw_polyline(PackedVector2Array([a_edge, tip, b_edge]), C_INK, 2.0, true)
	# When the bubble has had to stand well back, a second arrow bounces right at the target.
	var ring := target.grow(10.0)
	var near := Vector2(clampf(tip.x, ring.position.x, ring.end.x), clampf(tip.y, ring.position.y, ring.end.y))
	if tip.distance_to(near) > 40.0:
		var dir := (near - tip).normalized()
		var across := Vector2(-dir.y, dir.x)
		var head := near - dir * (2.0 + 5.0 * (0.5 + 0.5 * sin(clock * 6.0)))
		var pts := PackedVector2Array([head, head - dir * 14.0 + across * 8.0, head - dir * 14.0 - across * 8.0])
		draw_colored_polygon(pts, C_CORAL)
		pts.append(head)
		draw_polyline(pts, C_INK, 2.0, true)


# ---------------------------------------------------------------- flow
func _advance() -> void:
	idx += 1
	step_t = 0.0
	gap_t = 0.0
	layout_key = ""
	if idx >= STEPS.size():
		_finish(false)


func _finish(skipped: bool) -> void:
	if not active:
		return
	active = false
	showing = false
	visible = false
	finished.emit(skipped)


func _on_main() -> void:
	if not is_showing() or str(STEPS[idx]["kind"]) != "info":
		return
	showing = false
	holder.visible = false
	_advance()
	queue_redraw()


func _on_skip() -> void:
	_finish(true)
