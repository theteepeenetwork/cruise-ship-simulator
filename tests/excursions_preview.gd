extends Control
# Stand-alone preview of the excursion planning panel with sample state.
# Run:   godot --path . res://tests/excursions_preview.tscn
#        saves res://excursions_shot.png and quits.
#        -- --stay       keep the window open to click around instead
#        -- --four       a 10-day itinerary with 4 different ports (one visited twice)
#        -- --desk       pretend the ship has an Excursion Desk
#        -- --out=NAME   save the screenshot as res://NAME.png instead

const Excursions = preload("res://scripts/excursions.gd")
const ExcPanel = preload("res://scripts/excursions_panel.gd")

var panel: Control
var exc


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := "excursions_shot"
	for a in args:
		if a.begins_with("--out="):
			out = a.substr(6)
	var stops: Array = ["flipflop_cay", "sangria_sands", "lilo_lagoon"]
	if args.has("--four"):
		stops = ["flipflop_cay", "sangria_sands", "lilo_lagoon", "flipflop_cay", "port_sunburn"]
	exc = Excursions.new()
	exc.set_level("flipflop_cay", "Banana Boat of Regret", 2)
	exc.set_coach("flipflop_cay", "Banana Boat of Regret", "banger")
	exc.set_offered("flipflop_cay", "Glass-ish Bottom Boat", false)
	exc.set_level("sangria_sands", "Authentic Market (Fridge Magnets)", 0)
	exc.set_coach("sangria_sands", "Bottomless Bucket Brunch", "luxury")
	exc.set_coach("lilo_lagoon", "Drifting Out To Sea On A Lilo", "banger")
	exc.set_level("lilo_lagoon", "Swim With Indifferent Turtles", 2)
	panel = ExcPanel.new()
	add_child(panel)
	panel.changed.connect(func() -> void:
		print("CHANGED  ", exc.plan))
	panel.closed.connect(func() -> void:
		print("CLOSED  ", exc.plan)
		get_tree().quit())
	panel.open(exc, stops, 48, args.has("--desk"))
	if not args.has("--stay"):
		await get_tree().create_timer(1.5).timeout
		var path := ProjectSettings.globalize_path("res://%s.png" % out)
		get_viewport().get_texture().get_image().save_png(path)
		print("SHOT SAVED ", path)
		get_tree().quit()
