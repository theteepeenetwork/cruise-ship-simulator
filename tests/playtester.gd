extends Node
# Cruise Shipulator - a first-time player made of code.
#
# Run in a real window:   godot --path . -- --playtest --silent
#
# It plays a new game to the first cruise report using only what is on screen: it reads
# the tour's prompt, moves the mouse to whatever the prompt points at and clicks, and
# presses the button on a prompt or popup that has one. Every click is a real mouse
# event sent through Input.parse_input_event(), so a covered or dead button stops it.
# It never calls the game's own functions. Screenshots go to docs/shots/tour/.

var g                          # game.gd, read only: used to see what a player would see
var t := 0.0
var wait := 1.5
var last_step := ""
var step_t := 0.0
var clicks := 0
var shot_n := 0
var sailed := false
var done := false
var log_lines: Array = []
var pending_shot := ""
var shot_wait := 0.0
var fast := false
var forecast_line := "(never shown)"
var parked := false


func say(line: String) -> void:
	print("PLAY %6.1fs  %s" % [t, line])


func click_at(p: Vector2, what: String) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = p
	mv.global_position = p
	Input.parse_input_event(mv)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = p
		ev.global_position = p
		Input.parse_input_event(ev)
	clicks += 1
	say("click (%d, %d)  %s" % [int(p.x), int(p.y), what])


func shot(name: String) -> void:
	shot_n += 1
	var img: Image = get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/shots/tour"))
	img.save_png(ProjectSettings.globalize_path("res://docs/shots/tour/%02d_%s.png" % [shot_n, name]))


func visible_buttons(n: Node, out: Array) -> void:
	for ch in n.get_children():
		if ch is CanvasItem and not ch.visible:
			continue
		if ch is Button and not ch.disabled and ch.is_visible_in_tree():
			out.append(ch)
		visible_buttons(ch, out)


func finish(ok: bool, why: String) -> void:
	done = true
	shot("end")
	print("PLAYTEST: %s  (%s; %d clicks, %.0f seconds)" % ["PASS" if ok else "FAIL", why, clicks, t])
	get_tree().quit(0 if ok else 1)


func _process(delta: float) -> void:
	if done:
		return
	if not parked:
		# The info box hops to whichever side the real pointer is not on, and no made-up event moves the real pointer.
		# Left resting at the top right (where the weather playtest reads the glass's tooltip) it sent the box over the
		# gangway and this player clicked the box for two minutes. So the real pointer starts in the middle of the deck.
		parked = true
		Input.warp_mouse(Vector2(640.0, 400.0))
	t += delta
	step_t += delta
	if pending_shot != "":
		shot_wait -= delta
		if shot_wait <= 0.0:
			shot(pending_shot)
			pending_shot = ""
	wait -= delta
	if wait > 0.0:
		return
	wait = 0.45
	var guide = g.guide
	if g.phase == 0 and g.lbl_info.text.begins_with("Forecast"):
		forecast_line = g.lbl_info.text.get_slice("   ", 0)
	# What is on screen?
	if not sailed and g.phase != 0:
		sailed = true
		say("SAILED with %d beds and $%d. Forecast line last on screen: %s" % [g.total_beds(), int(g.money), forecast_line])
		if not forecast_line.contains("= +"):
			finish(false, "sailed without a profit forecast on screen")
			return
	var sid: String = guide.step_id() if guide.is_active() else "(tour over)"
	if sid != last_step:
		last_step = sid
		step_t = 0.0
	if g.event_popup.visible:
		var bs: Array = []
		visible_buttons(g.event_popup, bs)
		if not bs.is_empty():
			pending_shot = "event"
			shot_wait = 0.0
			click_at(bs[0].global_position + bs[0].size / 2.0, "event popup button: " + bs[0].text.get_slice("\n", 0))
			wait = 1.0
		return
	if guide.is_active() and guide.is_showing():
		var words: String = guide.prompt_text()
		if step_t < 0.5:
			say("PROMPT [%s] %s" % [sid, words])
			pending_shot = sid
			shot_wait = 0.3
			wait = 0.9      # a moment to read it
			step_t = 0.5
			return
		if sid == "sea_speed" and not fast:
			var sr: Rect2 = guide.target_rect()
			click_at(Vector2(sr.end.x - 20.0, sr.position.y + sr.size.y / 2.0), "the last speed button, which the prompt says is 4x")
			fast = true
			return
		if guide.btn_main.visible:
			click_at(guide.btn_main.global_position + guide.btn_main.size / 2.0, "prompt button: " + guide.btn_main.text)
			return
		if guide.has_target:
			var r: Rect2 = guide.target_rect()
			var p: Vector2 = r.position + r.size / 2.0
			click_at(p, "where the prompt points")
			wait = 0.7
	elif g.phase == 4 and not guide.is_active():
		var ok: bool = g.report_panel.visible
		say("REPORT on screen: " + g.last_report.get_slice("\n", 0) + " | " + g.last_report.get_slice("\n", 2))
		say("Profit line: " + str(g.v_profit))
		finish(ok, "reached the first cruise report")
		return
	elif g.phase == 2 and not fast and step_t > 20.0:
		# Nothing asked of us and we were told what the speed buttons do: fast forward.
		var b = g.speed_buttons[g.speed_buttons.size() - 1][1]
		click_at(b.global_position + b.size / 2.0, "4x speed")
		fast = true
	if step_t > 150.0 and g.phase == 0:
		finish(false, "stuck on step %s: %s" % [sid, guide.prompt_text()])
	if t > 900.0:
		finish(false, "ran out of time in phase %d" % g.phase)
