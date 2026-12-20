extends Control
# Stand-alone preview of the entertainment booking panel with sample state.
# Run:   godot --path . res://tests/entertainment_preview.tscn
# Shot:  godot --path . res://tests/entertainment_preview.tscn -- --shot   (saves res://entertainment_shot.png and quits)
#        --ten        a 10-day cruise instead of the 7-day sample
#        --empty      start with nothing booked
#        --auto       press "Auto-book" before the screenshot
#        --rep=NN     reputation (default 72)
#        --poor       only $300 in the bank
#        --pick=ID    hold a different act (default tribute; "none" for nothing)
#        --mid        pretend it is the afternoon of day 3 (earlier shows are locked)
#        --out=NAME   save the screenshot as res://NAME.png instead

const Entertainment = preload("res://scripts/entertainment.gd")
const EntPanel = preload("res://scripts/entertainment_panel.gd")
const Ports = preload("res://scripts/ports.gd")

var panel: Control
var ent
var money := 7000.0
var reputation := 72.0
var signed: Array = ["foam"]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := "entertainment_shot"
	var pick := "tribute"
	for a in args:
		if a.begins_with("--rep="):
			reputation = float(a.substr(6))
		elif a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--pick="):
			pick = a.substr(7)
	if args.has("--poor"):
		money = 300.0
	# 7 days: sea, Flip-Flop Cay, sea, Sangria Sands, sea, Lilo Lagoon, sea.
	var days: Array = Ports.plan_days(["flipflop_cay", "sangria_sands", "lilo_lagoon"])
	if args.has("--ten"):
		days = Ports.plan_days(["flipflop_cay", "crumblios", "toga_major"])
		while days.size() < 10:
			days.append({"type": "sea"})
	var mix := {"nostalgia": 0.30, "family": 0.20, "party": 0.15, "glamour": 0.10, "culture": 0.10, "bargain": 0.15}
	ent = Entertainment.new()
	ent.set_day_kinds(days)
	if not args.has("--empty"):
		ent.book(1, 1, "tribute")
		ent.book(2, 1, "bingo")
		ent.book(3, 0, "magic")
		ent.book(3, 1, "ballroom")
		ent.book(4, 0, "karaoke")
		ent.book(5, 1, "tribute")
		ent.book(6, 1, "bingo")
		if args.has("--ten"):
			ent.book(8, 1, "foam")
			ent.book(9, 0, "bingo")
			ent.book(10, 1, "ballroom")
	panel = EntPanel.new()
	add_child(panel)
	panel.booking_changed.connect(func() -> void:
		print("SHEET  ", ent.sheet, "  fees $", ent.total_fees()))
	panel.sign_requested.connect(_on_sign)
	panel.closed.connect(func() -> void:
		print("CLOSED  ", ent.sheet)
		get_tree().quit())
	panel.open(ent, money, reputation, signed, days, mix)
	if pick != "none":
		panel.select_act(pick)
	if args.has("--mid"):
		panel.set_progress(3, 0.55)
	if args.has("--auto"):
		panel.btn_auto.pressed.emit()
	if args.has("--shot"):
		await get_tree().create_timer(1.5).timeout
		var path := ProjectSettings.globalize_path("res://%s.png" % out)
		get_viewport().get_texture().get_image().save_png(path)
		print("SHOT SAVED ", path)
		get_tree().quit()


# Stand-in for the game: pay the signing fee if the money is there, then refresh the panel.
func _on_sign(act_id: String, cost: float) -> void:
	if cost <= money and not signed.has(act_id):
		money -= cost
		signed.append(act_id)
		print("SIGNED %s for $%d" % [act_id, int(cost)])
	panel.refresh(ent, money, signed)
