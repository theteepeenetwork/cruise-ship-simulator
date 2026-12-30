extends Node
# Stage 1: the same small scene made two ways, to choose between. Not part of the game.
#   godot --path . res://prototypes/look/look.tscn -- --look=3d            (or 2d)
#   ... --people=200       fill the deck          ... --simple     the look for slower computers
#   ... --shot=file.png    take a picture and stop
#   ... --time             time 1500 frames with nothing holding them back, print, and stop
#   ... --check            prove that to_view and from_view undo each other, and agree with the 3D camera

const Iso = preload("iso.gd")
const Layout = preload("layout.gd")
const Bubbles = preload("bubbles.gd")

var iso := Iso.new()
var d := Layout.new()
var look
var shot := ""
var timing := false
var times := PackedFloat32Array()
var last := 0
var frame := 0


func arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.get_slice("=", 1)
	return fallback


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var which: String = arg("look", "3d")
	shot = arg("shot", "")
	timing = args.has("--time")
	d.fill(int(arg("people", "6")))
	iso.zoom = 50.0 * float(arg("zoom", "1"))
	iso.origin = Vector2(640, 382) - (iso.to_view(Vector2(Layout.LENGTH, Layout.BEAM) * 15.0, -0.75) - iso.origin)
	var began: int = Time.get_ticks_msec()
	look = load("res://prototypes/look/look%s.gd" % which).new()
	add_child(look)
	look.setup(d, iso, args.has("--simple"))
	var b := Bubbles.new()
	b.d = d
	b.iso = iso
	b.want = [[0, "swim"], [1, "food"], [3, "smile"]]
	add_child(b)
	print("LOOK %s: %d people, ready in %d ms" % [which, d.people.size(), Time.get_ticks_msec() - began])
	if args.has("--check"):
		check()
	if timing:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0


func check() -> void:
	var worst := 0.0
	var apart := 0.0
	var cam: Camera3D = get_viewport().get_camera_3d()
	for z in [0.35, 1.0, 2.7]:
		iso.zoom = 50.0 * z
		if cam != null:
			iso.aim(cam, Vector2(1280, 764))
		for i in 400:
			var p := Vector2((i * 37) % 1260, (i * 91) % 600)
			for up in [0.0, 1.1]:
				worst = maxf(worst, iso.from_view(iso.to_view(p, up), up).distance_to(p))
				if cam != null:
					apart = maxf(apart, cam.unproject_position(Vector3(p.x / 30.0, up, p.y / 30.0)).distance_to(iso.to_view(p, up)))
	print("CHECK there and back: worst %.4f flat pixels. Against the 3D camera: worst %.4f screen pixels" % [worst, apart])
	get_tree().quit()


func _process(dt: float) -> void:
	frame += 1
	d.step(0.0 if shot != "" else minf(dt, 0.05))
	look.show_people()
	if shot != "" and frame == 12:
		take()
	if timing:
		var now: int = Time.get_ticks_usec()
		if frame > 200:
			times.append((now - last) / 1000.0)
		last = now
		if times.size() >= 1500:
			timing = false
			times.sort()
			var sum := 0.0
			for t in times:
				sum += t
			print("TIME average %.2f ms, middle %.2f, 99 in 100 under %.2f, worst %.2f; %d draw calls, %d k triangles" % [sum / times.size(), times[750], times[1485], times[1499],
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
			get_tree().quit()


func take() -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot)
	get_tree().quit()
