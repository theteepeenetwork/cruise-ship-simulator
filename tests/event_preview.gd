extends Control
# Stand-alone preview of the event popup with sample state.
# Run:   godot --path . res://tests/event_preview.tscn
# Shot:  godot --path . res://tests/event_preview.tscn -- --shot            (saves res://event_shot.png and quits)
#        add --result to choose the first option and show the result state,
#        --event=<id> to show a particular event, --poor to see unaffordable choices,
#        --out=<file.png> to save the shot under another name.

const Events = preload("res://scripts/events.gd")
const EventPopup = preload("res://scripts/event_popup.gd")

var popup: Control
var ctx := {"day_type": "sea", "region": "tropics", "day": 2, "total_days": 3, "avg_dirt": 35.0, "avg_happy": 62.0,
	"pax": 32, "reputation": 60.0, "money": 6400.0, "fired": [], "rooms": ["buffet", "toilet", "bar", "theatre", "shop", "pool"]}


func _ready() -> void:
	# A stand-in for the game underneath, so the dimming is visible.
	var sea := ColorRect.new()
	sea.color = Color(0.10, 0.33, 0.50)
	sea.size = Vector2(1280, 764)
	add_child(sea)
	var args := OS.get_cmdline_user_args()
	var id := "storm"
	var out := "event_shot.png"
	for a in args:
		var arg: String = a
		if arg.begins_with("--event="):
			id = arg.substr(8)
		if arg.begins_with("--out="):
			out = arg.substr(6)
	if args.has("--poor"):
		ctx["money"] = 300.0
	var event: Dictionary = Events.get_event(id)
	if event.is_empty():
		event = Events.get_event("storm")
	if event["day_type"] == "port":
		ctx["day_type"] = "port"
	popup = EventPopup.new()
	add_child(popup)
	popup.choice_made.connect(_on_choice)
	popup.dismissed.connect(func() -> void: print("DISMISSED"))
	popup.show_event(event, ctx)
	if args.has("--result"):
		popup.choice_buttons[0].pressed.emit()
	if args.has("--shot"):
		await get_tree().create_timer(1.5).timeout
		var path := ProjectSettings.globalize_path("res://" + out)
		get_viewport().get_texture().get_image().save_png(path)
		print("SHOT SAVED ", path)
		get_tree().quit()


# Stand-in for the game: resolve the choice and show what happened.
func _on_choice(event_id: String, choice_index: int) -> void:
	var res: Dictionary = Events.resolve(event_id, choice_index, ctx, randf())
	print("CHOSE ", event_id, " ", choice_index, " -> ", res["effects"])
	popup.show_result(res["result_text"])
