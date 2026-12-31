extends RefCounted
# A photograph of one room as it stands on the deck, for the card of a room the player designed: its own shape, door and
# furniture. Taken by the ship's own builders (scripts/ship3d.gd) in a little world of its own, so nobody and nothing else is in it.

const Ship3D = preload("res://scripts/ship3d.gd")
const Iso = preload("res://scripts/iso.gd")

const CEILING := 1.5      # nothing in a room stands taller than this, in squares

static var studio: SubViewport      # the last one taken: only one card is ever open
static var taken := 0


static func take(ship: Ship3D, album: Node, r, size: Vector2i) -> Texture2D:
	# The same picture until the room is changed. ship is null under --headless, where there is nobody to look.
	if ship == null:
		return null
	var key: int = [r.type, r.rect, r.door, r.gap, r.kit, size, ship.low].hash()
	if is_instance_valid(studio) and key == taken:
		return studio.get_texture()
	if is_instance_valid(studio):
		studio.queue_free()
	taken = key
	studio = SubViewport.new()
	studio.size = size
	studio.transparent_bg = true
	studio.own_world_3d = true
	studio.msaa_3d = Viewport.MSAA_4X
	studio.render_target_update_mode = SubViewport.UPDATE_ONCE
	album.add_child(studio)
	ship.pose(studio, r)
	var lamp := DirectionalLight3D.new()
	lamp.rotation = ship.sun.rotation
	lamp.light_color = ship.sun.light_color
	lamp.light_energy = 1.15
	studio.add_child(lamp)
	studio.add_child(camera(r, Vector2(size)))
	return studio.get_texture()


static func camera(r, size: Vector2) -> Camera3D:
	# Looking the way the player does, close enough for the room to fill the picture.
	var iso := Iso.new()
	iso.zoom = 1.0
	var seen := Rect2(iso.see(Ship3D.corner(r.rect.position)), Vector2.ZERO)
	for x in [0, r.rect.size.x]:
		for z in [0, r.rect.size.y]:
			for up in [0.0, CEILING if x > 0 and z == 0 else 0.0]:      # only the far corner is tall
				seen = seen.expand(iso.see(Ship3D.corner(r.rect.position) + Vector3(x, up, z)))
	seen = seen.grow(0.25)
	iso.zoom = minf(size.x / seen.size.x, size.y / seen.size.y)
	iso.origin = size * 0.5 - (seen.get_center() - Vector2(100, 420)) * iso.zoom
	var cam := Camera3D.new()
	iso.aim(cam, size)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("d3d3f0")
	e.ambient_light_energy = 0.36
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	cam.environment = e
	return cam
