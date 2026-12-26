extends Control

signal merchant_clicked
## Top-down fishing stage. Everything lives in "scene space": the 1920x1080
## Blender render, scaled to cover the window. Fish (animated Quaternius
## sheets) swim under the water, seagulls fly over it, crabs walk the beach,
## and the captain sits on the boat's deck holding the line (gets up to cheer, idles with
## little gags in between). The shop is part of each backdrop; the shopkeeper stands on its deck.

const SCENE := Vector2(1920, 1080)          # the bay in the picture
## The sea is bigger than that: the coast goes on past the picture's sides (the shaders mirror it), and south of it lies open
## water with islands. Everything is in scene px; the camera follows the boat (_tick_camera).
const WORLD := Rect2(-680, 0, 2920, 2760)
const ISLES := [["a", Vector2(430, 1890)], ["b", Vector2(1610, 1560)], ["b", Vector2(1540, 2440)]]    # (every other biome has them the other way round)
const ATMOS := {"River": [1.0, 0.16], "Ocean": [1.0, 0.16], "Sky": [1.0, 0.09], "Volcanic": [1.5, 0.24],   # biome: water light, cloud shadows
	"Space": [0.8, 0.0], "Alien": [1.0, 0.0], "Abyss": [0.7, 0.0]}
const ART := "res://assets/vf/"
const FX := "res://assets/third_party/kenney_particles/"

var manifest := {}
var root: Control
var backdrop: TextureRect
var caustics: ColorRect
var life_layer: Control          # fish, whales, crabs
var boat: TextureRect
var boat_foam: TextureRect        # foam and shadow on the water around the hull (behind the boat, moves with it)
var boat_reflect: TextureRect     # the boat in the water (the same)
var fisher: TextureRect
var hat_layer: Control           # his hat (VF.hat), over him and the boat; it mirrors and bobs with the boat
var _hats_info: Dictionary = {}
var _hat_name := ""
var _hat_tex: Texture2D
var sky_layer: Control           # gulls
var over: Control                # line, bobber, ripples
var fx: Node2D
var atmos: ColorRect             # cloud shadows and the vignette
var _mask: Image
var _scene: Dictionary = {}
var _boat_info: Dictionary = {}
var _side_tex: Texture2D
var _side_pivot := Vector2.ZERO   # where the side view's pivot is (the captain and his rod are placed from it)
var _turn: Dictionary = {}        # the boat from other angles (tools/blender/vf_turn.py), {} if it has none
var _turn_atlas := AtlasTexture.new()
var _turn_keep: Array = []
var _turn_frame := 0
var _hulls := {}
var _fisher_info: Dictionary = {}
var _fisher_tex := {}
var _anim := "idle"
var _anim_t := 0.0
var _react := ""                  # reaction queued after the cast / reel (happy, dance, sad, shrug)
var _idle_wait := 5.0             # seconds until the next idle gag (yawn, doze...)
var _last_cheer := -100.0
var _biome := ""
var _rod_name := ""
var _rod_tex: Texture2D
var _rod_info := {}
var _boat := ""
var _species: Array = []          # [{tex, frames, cell}]
var _fish: Array = []
var _big: Array = []
var _gulls: Array = []
var _crabs: Array = []
var _ripples: Array = []
var _bobber := Vector2.ZERO
var _bobber_home := Vector2.ZERO
var _cast_t := -1.0
var _cast_from := Vector2.ZERO
var _cast_to := Vector2.ZERO
var aim := Vector2.INF            # where the player last tapped the water (scene px); INF = not aimed
const MAX_CAST := 820.0           # longest cast from the boat, in scene px
var _cast_done: Callable
var _dart: Dictionary = {}
# ---- the catch (show_catch): the float goes under, the rod bends, the fish flies to the boat
const ROD_BEND := 0.3             # how far the tip goes at full bend, of the rod's length
var _bobber_tex: Texture2D
var _star_tex: Texture2D
var _rod_bend := 0.0              # a spring: 0 straight, 1 bent under a fish, below 0 whipping back
var _rod_bend_v := 0.0
var _rod_pull := 0.0
var _line_tight := 0.0            # 0 slack .. 1 tight as a wire
var _tight_to := 0.0
var _dip := 0.0                   # the float: 0 afloat .. 1 gone under
var _dip_to := 0.0
var _catch: Dictionary = {}       # the catch under way, until the fish leaves the water
var _leapers: Array = []          # fish in the air
var _drops: Array = []            # water in the air
var _flashes: Array = []          # foam on the water where a fish came out
var _drop_col := Color.WHITE
var _shake := 0.0                 # the whole stage, after a big one
var _root_scale := 1.0
var cam := SCENE * 0.5            # what's in the middle of the screen, in scene px
var view := Rect2(Vector2.ZERO, SCENE)     # the part of the world on the screen
var _zoom := 1.0
var isles: Array = []             # [{rect, mid, flip, mask, top}]
var isle_layer: Control           # the islands
var isle_tops: Control            # what stands on them, over a boat that sails behind
var _last_big_show := -100.0
var _leap_wait := 6.0             # until a fish jumps by itself, out on the water
const MAX_ZOOM_FROM := 360.0      # the boat's speed where the view starts to widen
var _cam_boat := Vector2.INF
var _cam_lead := Vector2.ZERO
# ---- the world: the time of day, wind and reflections (Settings: scenery effects)
## a whole day, in seconds of play. 0 is dawn: morning .. day .. dusk at 0.56 .. night from 0.62 to 0.9 .. dawn again
const DAY_LEN := 780.0
## biome: the light at dusk and at night [land, water]; light multiplies everything, so 1 is what the render shows.
## Space and the Abyss have no sun: they stay as they are, with their lights always on.
const DAYLIGHT := {
	"River": {"dusk": [Color(1.0, 0.78, 0.58), Color(1.0, 0.74, 0.6)], "night": [Color(0.38, 0.43, 0.7), Color(0.36, 0.45, 0.74)], "low": Color(1.0, 0.72, 0.42), "moon": Color(0.8, 0.88, 1.0)},
	"Ocean": {"dusk": [Color(1.0, 0.76, 0.58), Color(1.0, 0.72, 0.62)], "night": [Color(0.38, 0.43, 0.7), Color(0.34, 0.45, 0.76)], "low": Color(1.0, 0.7, 0.44), "moon": Color(0.8, 0.88, 1.0)},
	"Sky": {"dusk": [Color(1.0, 0.76, 0.78), Color(1.0, 0.7, 0.78)], "night": [Color(0.46, 0.44, 0.82), Color(0.48, 0.44, 0.88)], "low": Color(1.0, 0.68, 0.72), "moon": Color(0.86, 0.86, 1.0)},
	"Volcanic": {"dusk": [Color(0.9, 0.68, 0.6), Color(1.0, 0.96, 0.9)], "night": [Color(0.5, 0.38, 0.46), Color(1.0, 0.92, 0.84)], "low": Color(1.0, 0.76, 0.4), "moon": Color(1.0, 0.8, 0.5)},
	"Alien": {"dusk": [Color(0.9, 0.7, 0.96), Color(0.86, 0.8, 1.0)], "night": [Color(0.42, 0.34, 0.7), Color(0.4, 0.6, 0.76)], "low": Color(0.8, 1.0, 0.8), "moon": Color(0.7, 1.0, 0.9)},
}
const NIGHT_MUSIC := ["River", "Ocean", "Sky"]     # (elsewhere the biome keeps its own music at night)
signal night_changed(night: bool)
var day_t := 0.08                 # the time of day, 0..1 (starts in the morning)
var night_amount := 0.0           # 0 by day .. 1 at night (the lights come on)
var _is_night := false
var _fx_on := true
var gust := 0.0                   # more wind in the trees: rain, a storm (vf_world.gd)
var lights_layer: Control
var _glow_tex: Texture2D
var _lights: Array = []
var _light_color := Color("#ffcf7a")
var _flies: Array = []
var _t := 0.0
var water_tint := Color(0.4, 0.8, 0.8)
var _ambient: CPUParticles2D
var _merchant_info := {}
var _merchant_tex := {}
var _merchant_anim := "idle"
var _merchant_t := 0.0
var merchant: TextureRect
var merchant_hit: Control
var merchant_tag: PanelContainer
var merchant_order: Label
var _smoke: CPUParticles2D
var _glints: CPUParticles2D
signal poked(kind: String, at: Vector2)     # you tapped a crab, a gull, a bottle, a duck, the thief or a find, "find:<id>" (vf_fun.gd)
const CRAB_HOP := 70.0
const FIND_LIFE := 60.0
const SCOOP_R := 95.0             # sail this close to something floating and it's yours
const DUCKLINGS_MAX := 12
const DUCK_GAP := 46.0
const DUCK_HOME := 330.0
var _ducklings: Array = []        # the ducks behind your boat
const FIND_REACH := 320.0         # a resident answers a tap when the boat is this close (scene px)
const TAP_MIN := 30.0             # on a touch screen nothing you can poke is smaller than this each way from its middle (layout units: a fingertip)
var _art_boxes := {}              # a picture (or a cell of a sheet) -> the part of it that's drawn, for tap areas
const FIND_SHOP_GAP := 240.0      # residents keep this far from the shop: they're a reason to sail
const FIND_ASHORE := ["capybara", "lava_crab"]    # on the sand, if the biome has a beach for it
const FIND_AIR := ["cloud_sheep", "kite", "paper_plane", "astro_cat", "satellite", "space_duck", "ufo"]    # hanging over the water (the rest are cut off at the waterline)
const FIND_EDGE := 100.0          # room around a resident on screen, so nothing covers it and it isn't cut off (scene px)
## how a find sits: how far it bobs, how far it rocks, how far below it its shadow falls
const FIND_SITS := {"water": {"bob": 3.0, "rock": 0.09, "shadow": 12.0}, "sand": {"bob": 0.0, "rock": 0.0, "shadow": 34.0}, "air": {"bob": 9.0, "rock": 0.05, "shadow": 96.0}}
const CARD_H := 230.0             # the catch card's usual height, for keeping clear of it while it's hidden
var _say_text := ""
var _say_t := 0.0
var _say_box := Rect2()                  # where the line's bubble was drawn, in the scene (say_rect)
var _floaters: Array = []
var _resident := {}               # the find out there now (spawn_resident): one at a time
var _thief := {}

# ---- sailing state (driven by vf_sail.gd; see the "sailing" section below)
signal scene_changed              # a new biome scene was set up (sea lanes need re-scanning)
signal boat_changed               # a different boat sprite (new hull)
signal cast_started
var boat_pos := Vector2(-1, -1)   # the boat's pivot point in scene px (moves when you sail)
var boat_yaw := 0.0               # where the bow points, in degrees: 0 right, 90 away from the camera, ±180 left, -90 toward it
var facing := 1.0                 # +1 the picture as it is, -1 mirrored (follows boat_yaw)
var boat_lean := 0.0              # how it leans into a turn
var boat_speed := 0.0             # scene px / s (the wake replaces the idle ripples while moving)
var reeled := false               # line reeled in while sailing: the bobber hangs at the rod tip
var _reel_t := -1.0
var _reel_from := Vector2.ZERO
var _home_ofs := Vector2(415, -161)   # authored bobber spot relative to the boat (from the manifest)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var f := FileAccess.open(ART + "manifest.json", FileAccess.READ)
	if f: manifest = JSON.parse_string(f.get_as_text())
	root = Control.new()
	root.size = SCENE
	add_child(root)
	backdrop = TextureRect.new()
	backdrop.size = SCENE
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_SCALE
	var bm := ShaderMaterial.new()
	bm.shader = load("res://shaders/vf_backdrop.gdshader")
	bm.set_shader_parameter("noise", _tex("fx/noise.png"))
	backdrop.material = bm
	root.add_child(backdrop)
	life_layer = _layer(_draw_life)
	caustics = ColorRect.new()
	caustics.size = SCENE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/vf_caustics.gdshader")
	mat.set_shader_parameter("noise", _tex("fx/noise.png"))
	caustics.material = mat
	root.add_child(caustics)
	isle_layer = Control.new()
	isle_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(isle_layer)
	fx = Node2D.new()
	boat = TextureRect.new()
	boat.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	boat.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(boat)
	fisher = TextureRect.new()
	fisher.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fisher.stretch_mode = TextureRect.STRETCH_SCALE
	boat.add_child(fisher)
	boat_reflect = _reflect_rect()
	boat.add_child(boat_reflect)
	boat_foam = _foam_rect()
	boat.add_child(boat_foam)
	hat_layer = Control.new()
	hat_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hat_layer.draw.connect(_draw_hat)
	boat.add_child(hat_layer)
	isle_tops = Control.new()
	isle_tops.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(isle_tops)
	over = _layer(_draw_over)
	root.add_child(fx)
	sky_layer = _layer(_draw_sky)
	atmos = ColorRect.new()
	atmos.size = SCENE
	atmos.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var am := ShaderMaterial.new()
	am.shader = load("res://shaders/vf_atmos.gdshader")
	am.set_shader_parameter("noise", _tex("fx/noise.png"))
	atmos.material = am
	root.add_child(atmos)
	_glow_tex = _tex("fx/glow.png")
	lights_layer = _layer(_draw_lights)
	var lm := CanvasItemMaterial.new()
	lm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	lights_layer.material = lm
	for c in [root, backdrop, caustics, boat, fisher]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_merchant()
	_fisher_info = manifest.get("fisher", {})
	_hats_info = manifest.get("hats", {})
	for k in _fisher_info:
		if _fisher_info[k] is Dictionary and _fisher_info[k].has("frames"):
			_fisher_tex[k] = _tex("fisher/%s.png" % k)
	_bobber_tex = _tex("fx/bobber.png")
	_star_tex = _tex(FX + "star_06.png")
	_glints = _particles("star_06", 3, 2.4, Color(1, 1, 1, 0.3), 0.03, 0.06)
	_glints.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_glints.emission_rect_extents = Vector2(SCENE.x * 0.5, SCENE.y * 0.27)     # (out on the water)
	_glints.gravity = Vector2.ZERO
	_glints.initial_velocity_max = 0.0
	_glints.emitting = true
	clip_contents = true                  # (the scene is scaled to cover this area: beside a docked phone the part that doesn't fit mustn't show)
	resized.connect(_fit)
	_fit()

## The one way to make a water ring. Rings never start under a boat's hull (they used to sit
## on the boat like a bubble), and they are drawn on the water layer, below every boat.
func _add_ripple(pos: Vector2, max_r: float, width: float, t0 := 0.0) -> void:
	if _over_hull(pos, max_r): return
	_ripples.append({"pos": pos, "t": t0, "max": max_r, "w": width})

func _over_hull(pos: Vector2, max_r := 0.0) -> bool:
	if boat == null or boat.texture == null: return false
	var c := boat.position + boat.pivot_offset
	var half := boat.size * absf(boat.scale.y) * 0.5
	var d := (pos - c).abs()
	return d.x < half.x * 0.55 + max_r * 0.25 and d.y < half.y * 0.3 + max_r * 0.25

func _layer(cb: Callable) -> Control:
	var c := Control.new()
	c.size = SCENE
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(cb)
	sea_wide(c)
	root.add_child(c)
	return c

## The engine leaves a Control out while its own box is off the screen, and takes that box anew at every draw. A layer that draws
## all over the sea needs the whole sea for a box, or its fish are gone wherever you can't see the bay.
func sea_wide(c: Control) -> void:
	c.draw.connect(func(): RenderingServer.canvas_item_set_custom_rect(c.get_canvas_item(), true, WORLD.grow(600.0)))

func _tex(path: String) -> Texture2D:
	var full := (path if path.begins_with("res://") else ART + path)
	if ResourceLoader.exists(full): return load(full)
	return null

func _fit() -> void:
	_root_scale = maxf(size.x / SCENE.x, size.y / SCENE.y)
	_frame_root()
	if _scene.is_empty() or _mask == null: return
	cam = _cam_in_world(_cam_for(boat_pos))               # (a phone turned while you play: the boat and the float stay in the picture)
	_frame_root()
	update_home()
	if _cast_t < 0.0 and not view.has_point(_bobber): _bobber = _bobber_home

## where the world sits in the window (it pushes in and shakes for a moment after a big catch)
func _frame_root() -> void:
	var s := _root_scale * _zoom * (1.0 + 0.018 * _shake)
	root.scale = Vector2(s, s)
	root.position = size * 0.5 - cam * s + Vector2(sin(_t * 47.0), cos(_t * 39.0)) * 7.0 * _shake * _shake * _root_scale
	view = Rect2(-root.position / s, size / s)
	for c in [backdrop, caustics, atmos]:                 # (these cover the screen, their shaders know where in the world it is)
		if c == null: continue
		c.position = view.position
		c.size = view.size
		(c.material as ShaderMaterial).set_shader_parameter("view", Vector4(view.position.x / SCENE.x, view.position.y / SCENE.y, view.size.x / SCENE.x, view.size.y / SCENE.y))

	for p in [_ambient, _glints] + _event_fx:
		if p != null and is_instance_valid(p): p.position = view.get_center()

## The boat has the middle of the screen to itself; when it leaves that, the view comes along, looking ahead. Fast boats see further.
func _tick_camera(delta: float) -> void:
	if _scene.is_empty(): return
	var lead := (boat_pos - _cam_boat) / maxf(delta, 0.001) if _cam_boat != Vector2.INF else Vector2.ZERO
	_cam_boat = boat_pos
	_cam_lead = _cam_lead.lerp(lead.limit_length(700.0) * 0.42, 1.0 - exp(-2.2 * delta))
	_zoom = lerpf(_zoom, 1.0 - 0.14 * smoothstep(MAX_ZOOM_FROM, MAX_ZOOM_FROM + 260.0, lead.length()), 1.0 - exp(-1.1 * delta))
	cam = cam.lerp(_cam_for(boat_pos + _cam_lead), 1.0 - exp(-4.5 * delta))
	cam = _cam_in_world(cam)
	_frame_root()

func _cam_for(p: Vector2) -> Vector2:
	var room := size / (_root_scale * _zoom) * 0.5 * Vector2(0.28, 0.27)
	return Vector2(clampf(cam.x, p.x - room.x, p.x + room.x), clampf(cam.y, p.y - room.y, p.y + room.y))

func _cam_in_world(c: Vector2) -> Vector2:
	var half := size / maxf(_root_scale * _zoom, 0.01) * 0.5
	var lo := WORLD.position + half
	var hi := WORLD.end - half
	return Vector2(clampf(c.x, lo.x, hi.x) if lo.x < hi.x else WORLD.get_center().x, clampf(c.y, lo.y, hi.y) if lo.y < hi.y else WORLD.get_center().y)

## look at the boat at once (a new bay, the boat put somewhere else)
func snap_camera() -> void:
	_cam_boat = Vector2.INF
	_cam_lead = Vector2.ZERO
	_zoom = 1.0
	cam = SCENE * 0.5
	cam = _cam_in_world(_cam_for(boat_pos))
	_frame_root()

# ---------------------------------------------------------------- islands
func _place_isles(slug: String) -> void:
	for l in [isle_layer, isle_tops]:
		for c in l.get_children(): c.queue_free()
	isles.clear()
	var other: bool = VFData.BIOME_ORDER.find(_biome) % 2 == 1
	for i in ISLES.size():
		var t := _tex("isles/%s_%s.png" % [slug, ISLES[i][0]])
		var mt := _tex("isles/%s_%s_mask.png" % [slug, ISLES[i][0]])
		if t == null or mt == null: continue
		var img := mt.get_image()
		if img.is_compressed(): img.decompress()
		var mid: Vector2 = ISLES[i][1]
		if other: mid.x = WORLD.position.x + WORLD.end.x - mid.x
		var flip: bool = i == 2
		var rect := Rect2(mid - t.get_size() * 0.5 - Vector2(0, 44), t.get_size())
		var parts := [t, _tex("isles/%s_%s_top.png" % [slug, ISLES[i][0]])]
		var nodes := []
		for k in 2:
			var r := TextureRect.new()
			r.texture = parts[k]
			r.position = rect.position
			r.flip_h = flip
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			(isle_tops if k == 1 else isle_layer).add_child(r)
			nodes.append(r)
		nodes[1].visible = false
		isles.append({"rect": rect, "mid": mid, "flip": flip, "mask": img, "top": nodes[1], "kind": ISLES[i][0]})

func to_screen(p: Vector2) -> Vector2:
	return global_position + root.position + p * root.scale.x

func to_scene(screen: Vector2) -> Vector2:
	return (screen - global_position - root.position) / root.scale.x

## Aim the next casts at a tapped screen point. The bobber only ever lands on open water:
## a tap on land, a dock or a boat moves to the nearest open water around the tap.
## Very long casts are shortened. Returns false if there's no open water nearby.
func set_aim(screen: Vector2) -> bool:
	var from := boat.position + boat.pivot_offset
	var p := to_scene(screen)
	if from.distance_to(p) > MAX_CAST:
		p = from + (p - from).normalized() * MAX_CAST
	var best := Vector2.INF
	if open_water(p):
		best = p
	else:
		# rings around the tap, nearest first
		for r in range(16, 200, 16):
			var n := maxi(8, int(TAU * r / 18.0))
			var found := Vector2.INF
			for i in n:
				var q := p + Vector2.from_angle(TAU * i / n) * r
				if open_water(q) and from.distance_to(q) <= MAX_CAST and (found == Vector2.INF or q.distance_to(p) < found.distance_to(p)):
					found = q
			if found != Vector2.INF:
				best = found
				break
	if best == Vector2.INF:
		return false
	aim = best
	_add_ripple(best, 26.0, 2.0, 0.0)
	return true

## water at p with a ring of water around it (not touching docks, boats, rocks or the shore),
## and not right under our own boat
func open_water(p: Vector2, margin := 30.0) -> bool:
	if not WORLD.grow(-20.0).has_point(p): return false
	if p.distance_to(boat.position + boat.pivot_offset) < 110.0: return false
	if not _in_water(p, 0.06): return false
	for i in 8:
		if not _in_water(p + Vector2.from_angle(TAU * i / 8.0) * margin, 0.03): return false
	return true

func bobber_screen() -> Vector2:
	return to_screen(_bobber_home if reeled else _bobber)     # reeled in: where the next cast goes

func boat_screen() -> Vector2:
	return to_screen(boat.position + boat.pivot_offset)

# ------------------------------------------------------------------ the fleet
## The crews you hired (VF.crews) fish around your boat: the newest boats, up to FLEET_SHOWN, bobbing on
## open water (spots picked per biome, so they don't move around), each trip a little splash by one of them.
const FLEET_SHOWN := 6
var fleet_layer: Control
var _fleet: Array = []            # [{node, home, ph}]
var _fleet_n := 0

func set_fleet(n: int) -> void:
	_fleet_n = n
	_place_fleet()

func _place_fleet() -> void:
	if fleet_layer == null:
		fleet_layer = Control.new()
		fleet_layer.size = SCENE
		fleet_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(fleet_layer)
		root.move_child(fleet_layer, boat.get_index())        # over the water, under your boat
	for f in _fleet: f.node.queue_free()
	_fleet.clear()
	if _fleet_n <= 0 or _scene.is_empty() or _mask == null: return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_biome + ":fleet")
	var spots := []
	for _i in 4000:
		if spots.size() >= mini(_fleet_n, FLEET_SHOWN): break
		var p := Vector2(rng.randf_range(240, SCENE.x - 300), rng.randf_range(150, SCENE.y - 180))   # (not in the sea lanes)
		if p.distance_to(boat_pos) < 340.0 or p.distance_to(_bobber_home) < 230.0 or not _in_water(p, 0.1): continue
		var ok := true
		for i in 8:
			if not _in_water(p + Vector2.from_angle(TAU * i / 8.0) * 95.0, 0.05): ok = false
		for q in spots:
			if p.distance_to(q) < 270.0: ok = false
		if ok: spots.append(p)
	for i in spots.size():
		var name: String = VFData.BOAT_ORDER[_fleet_n - 1 - i]       # the newest crews' boats
		var t := _tex("boats_top/%s.png" % VFData.slug(name))
		if t == null: continue
		var info: Dictionary = manifest.get("boats_top", {}).get(name, {"origin": [0.5, 0.6], "unit_px": 100.0})
		var r := TextureRect.new()
		r.texture = t
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_SCALE
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.size = t.get_size() * float(_scene.unit_px) / float(info.unit_px) * 0.8
		r.pivot_offset = Vector2(info.origin[0], info.origin[1]) * r.size
		r.flip_h = rng.randf() < 0.5
		fleet_layer.add_child(r)
		var mirror := _reflect_rect()
		r.add_child(mirror)
		_fit_reflect(mirror, name, info, r.size)
		mirror.flip_h = r.flip_h
		(mirror.material as ShaderMaterial).set_shader_parameter("seed", rng.randf() * 50.0)
		var foam := _foam_rect()
		r.add_child(foam)
		_fit_foam(foam, name, info, r.size)
		foam.flip_h = r.flip_h
		(foam.material as ShaderMaterial).set_shader_parameter("seed", rng.randf() * 50.0)
		_fleet.append({"node": r, "home": spots[i], "ph": rng.randf() * TAU})
	_fleet_tick()

func _fleet_tick() -> void:
	for f in _fleet:
		var n: TextureRect = f.node
		n.position = f.home - n.pivot_offset + Vector2(sin(_t * 0.45 + f.ph) * 7.0, sin(_t * 1.2 + f.ph) * 3.0)
		n.rotation = sin(_t * 0.8 + f.ph) * 0.03

## a crew trip came in: a little splash by one of the crew boats -> its screen position (INF if none shows)
func crew_splash() -> Vector2:
	var near := _fleet.filter(func(f): return view.has_point(f.home))
	if near.is_empty(): return Vector2.INF
	var f: Dictionary = near.pick_random()
	var at: Vector2 = f.home + Vector2(randf_range(-70.0, 70.0), randf_range(40.0, 80.0))
	_add_ripple(at, 34.0, 2.0)
	burst("splash", at)
	return to_screen(f.home)

# ------------------------------------------------------------- particles
func _particles(texname: String, amount: int, life: float, col: Color, s0: float, s1: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = _tex(FX + texname + ".png")
	p.amount = amount
	p.lifetime = life
	p.color = col
	p.scale_amount_min = s0
	p.scale_amount_max = s1
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0))
	grad.add_point(0.2, Color(1, 1, 1, 1))
	grad.set_color(grad.get_point_count() - 1, Color(1, 1, 1, 0))
	p.color_ramp = grad
	p.emitting = false
	p.local_coords = true                 # (a splash stays where it is when the view moves)
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = m
	fx.add_child(p)
	return p

func burst(kind: String, at: Vector2) -> void:
	var p: CPUParticles2D
	match kind:
		"splash":
			p = _particles("circle_05", 9, 0.45, Color(0.92, 0.98, 1.0, 0.75), 0.012, 0.026)
			p.direction = Vector2.UP
			p.spread = 55.0
			p.initial_velocity_min = 90.0
			p.initial_velocity_max = 170.0
			p.gravity = Vector2(0, 520)
			(p.material as CanvasItemMaterial).blend_mode = CanvasItemMaterial.BLEND_MODE_MIX
		"sparkle":
			p = _particles("star_06", 26, 1.1, Color(1.0, 0.85, 0.3), 0.08, 0.2)
			p.spread = 180.0
			p.initial_velocity_min = 60.0
			p.initial_velocity_max = 200.0
			p.gravity = Vector2(0, 80)
			p.angular_velocity_min = -180.0
			p.angular_velocity_max = 180.0
		"magic":
			p = _particles("twirl_02", 14, 1.4, Color(1.0, 0.5, 0.9), 0.15, 0.3)
			p.spread = 180.0
			p.initial_velocity_min = 40.0
			p.initial_velocity_max = 120.0
			p.gravity = Vector2(0, -40)
			p.angular_velocity_min = 90.0
			p.angular_velocity_max = 270.0
		"confetti":
			p = _particles("star_04", 60, 1.8, Color.WHITE, 0.06, 0.14)
			p.spread = 180.0
			p.initial_velocity_min = 150.0
			p.initial_velocity_max = 420.0
			p.gravity = Vector2(0, 260)
			p.color_initial_ramp = _rainbow()
			(p.material as CanvasItemMaterial).blend_mode = CanvasItemMaterial.BLEND_MODE_MIX
	p.position = at
	p.one_shot = true
	p.explosiveness = 0.9
	p.emitting = true
	p.finished.connect(p.queue_free)

func _rainbow() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color("#ff5a5a"))
	g.add_point(0.33, Color("#ffd23f"))
	g.add_point(0.66, Color("#4fd1ff"))
	g.set_color(g.get_point_count() - 1, Color("#7dff9a"))
	return g

func _set_ambient(biome: String) -> void:
	if _ambient: _ambient.queue_free()
	_ambient = null
	var cfg := {"Volcanic": ["spark_05", Color(1.0, 0.55, 0.2), Vector2(0, -40)],
		"Abyss": ["star_06", Color(0.45, 0.95, 1.0, 0.5), Vector2(0, -8)],
		"Alien": ["star_06", Color(0.6, 1.0, 0.75, 0.45), Vector2(0, -8)],
		"Space": ["star_06", Color(0.85, 0.8, 1.0, 0.8), Vector2(0, 0)]}
	if not cfg.has(biome): return
	var c: Array = cfg[biome]
	_ambient = _particles(c[0], 24, 5.0, c[1], 0.03, 0.09)
	_ambient.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_ambient.emission_rect_extents = SCENE * 0.5
	_ambient.position = view.get_center()
	_ambient.gravity = c[2]
	_ambient.initial_velocity_max = 20.0
	_ambient.spread = 180.0
	_ambient.preprocess = 5.0
	_ambient.emitting = true

var event_fx_id := ""
var _event_fx: Array = []

## the water during a 1.0 event (VFData.EVENTS): golden motes, fish dashing past, treasure glints, meteors,
## the boss's red bubbles. "" lets the current one fade out.
func set_event_fx(id: String) -> void:
	event_fx_id = id
	for p in _event_fx:
		if is_instance_valid(p):
			p.emitting = false
			get_tree().create_timer(p.lifetime + 0.2).timeout.connect(p.queue_free)
	_event_fx.clear()
	match id:
		"golden_hour":
			var p := _event_area("star_06", 46, 4.0, Color(1.0, 0.8, 0.3, 0.85), 0.04, 0.1)
			p.gravity = Vector2(0, -30)
		"frenzy":
			var p := _event_area("trace_02", 16, 0.9, Color(0.5, 1.0, 0.95, 0.55), 0.22, 0.4)
			p.direction = Vector2(1, 0.15)
			p.spread = 12.0
			p.initial_velocity_min = 380.0
			p.initial_velocity_max = 640.0
			p.particle_flag_align_y = true
		"treasure_tide":
			var p := _event_area("twirl_02", 18, 3.0, Color(0.8, 0.5, 1.0, 0.7), 0.08, 0.16)
			p.angular_velocity_min = 60.0
			p.angular_velocity_max = 160.0
			_event_area("star_04", 24, 2.0, Color(1.0, 0.85, 0.4, 0.9), 0.05, 0.1)
		"meteor_shower":
			var p := _event_area("trace_02", 7, 1.3, Color(0.78, 0.78, 1.0, 0.95), 0.35, 0.6)
			p.direction = Vector2(-0.55, 1.0)
			p.spread = 4.0
			p.initial_velocity_min = 900.0
			p.initial_velocity_max = 1300.0
			p.particle_flag_align_y = true
			_event_area("star_06", 30, 2.5, Color(0.7, 0.75, 1.0, 0.8), 0.03, 0.07)
		"boss":
			var p := _event_area("circle_05", 30, 4.5, Color(0.55, 0.05, 0.12, 0.45), 0.03, 0.08)
			p.gravity = Vector2(0, -25)
			(p.material as CanvasItemMaterial).blend_mode = CanvasItemMaterial.BLEND_MODE_MIX

func _event_area(texname: String, amount: int, life: float, col: Color, s0: float, s1: float) -> CPUParticles2D:
	var p := _particles(texname, amount, life, col, s0, s1)
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = SCENE * 0.5
	p.position = view.get_center()
	p.spread = 180.0
	p.initial_velocity_max = 20.0
	p.preprocess = life
	p.emitting = true
	_event_fx.append(p)
	return p

# ---------------------------------------------------------------- setup
func set_biome(name: String) -> void:
	if name == _biome: return
	_biome = name
	var slug := VFData.slug(name)
	backdrop.texture = _tex("scenes/%s.png" % slug)
	var mt := _tex("scenes/%s_mask.png" % slug)
	_mask = mt.get_image() if mt else null
	if _mask and _mask.is_compressed(): _mask.decompress()
	(caustics.material as ShaderMaterial).set_shader_parameter("mask", mt)
	_scene = manifest.get("scenes", {}).get(name, {"boat": [0.35, 0.62], "bobber": [0.6, 0.55], "unit_px": 56.0, "water": ["#9ff3e6", "#2a9ec4"]})
	water_tint = Color(_scene.water[1])
	(caustics.material as ShaderMaterial).set_shader_parameter("tint", Color(_scene.water[0]).lerp(Color.WHITE, 0.6))
	(caustics.material as ShaderMaterial).set_shader_parameter("gain", ATMOS.get(name, [1.0, 0.0])[0])
	(caustics.material as ShaderMaterial).set_shader_parameter("reflection", _tex("scenes/%s_reflect.png" % slug))
	(backdrop.material as ShaderMaterial).set_shader_parameter("sway", _tex("scenes/%s_sway.png" % slug))
	(atmos.material as ShaderMaterial).set_shader_parameter("mask", mt)
	(backdrop.material as ShaderMaterial).set_shader_parameter("deep", _deep_colour())
	_place_isles(slug)
	_set_lights()
	_apply_daylight()
	_bobber_home = Vector2(_scene.bobber[0], _scene.bobber[1]) * SCENE
	_bobber = _bobber_home
	aim = Vector2.INF
	boat_pos = Vector2(_scene.boat[0], _scene.boat[1]) * SCENE
	_home_ofs = _bobber_home - boat_pos
	boat_yaw = 0.0
	facing = 1.0
	boat_lean = 0.0
	_hulls.clear()
	reeled = false
	_reel_t = -1.0
	_catch = {}
	_dart = {}
	_leapers.clear()
	_drops.clear()
	_flashes.clear()
	_rod_pull = 0.0
	_tight_to = 0.0
	_dip_to = 0.0
	_drop_col = Color(_scene.water[0]).lerp(Color.WHITE, 0.6)
	snap_camera()
	_species.clear()
	for f in VFData.BIOMES[name].fish:
		_species.append(_species_entry(f))
	_spawn_life()
	_set_ambient(name)
	_place_boat()
	update_home()
	_bobber = _bobber_home
	_place_merchant()
	_place_fleet()
	scene_changed.emit()

## the open sea's colour: what the picture shows along its lower edge, where the water is deep
func _deep_colour() -> Color:
	var img := backdrop.texture.get_image() if backdrop.texture else null
	if img == null: return water_tint
	if img.is_compressed(): img.decompress()
	var sum := Color(0, 0, 0)
	var n := 0
	for x in range(img.get_width() * 3 / 10, img.get_width() * 7 / 10, 16):
		for y in [12, 30, 48]:
			sum += img.get_pixel(x, img.get_height() - y)
			n += 1
	return Color(sum.r / n, sum.g / n, sum.b / n)

## a swimming fish's sheet (tools/blender/vf_life.py), or no texture for what has none (it just doesn't swim about)
func _species_entry(f: String) -> Dictionary:
	var life: Dictionary = manifest.get("life", {})
	if not life.get("fish", {}).has(f): return {"tex": null}
	return {"tex": _tex("life/%s.png" % VFData.slug(f)), "frames": int(life.frames), "cell": float(life.cell), "rows": int(life.rows), "unit_px": float(life.fish[f])}

func set_boat(name: String) -> void:
	if name == _boat: return
	_boat = name
	var sl := VFData.slug(name)
	_boat_info = manifest.get("boats_top", {}).get(name, {"deck": [0.6, 0.5], "origin": [0.5, 0.6], "unit_px": 100.0, "fisher_scale": 1.0})
	_side_tex = _tex("boats_top/%s.png" % sl)
	_turn = _boat_info.get("turn", {})
	_turn_atlas.atlas = _tex("boats_turn/%s.png" % sl) if not _turn.is_empty() else null
	if _turn_atlas.atlas == null: _turn = {}
	# (all of it stays loaded: a boat turning must not wait for the disk)
	_turn_keep = [_side_tex, _tex("boats_foam/%s.png" % sl), _tex("boats_reflect/%s.png" % sl), _tex("boats_turn/%s_foam.png" % sl), _tex("boats_turn/%s_reflect.png" % sl)]
	_hulls.clear()
	_turn_frame = 0
	_place_boat()
	boat_changed.emit()

## which of the turning sheet's pictures the heading calls for: -6 .. 6, each 15 degrees, 0 the plain side view.
## The other half of the circle is the same pictures mirrored (they meet bow-on and stern-on, where a boat looks the same).
func _show_heading() -> void:
	var y := wrapf(boat_yaw, -180.0, 180.0)
	var mirror := absf(y) > 90.0
	facing = -1.0 if mirror else 1.0
	var fr := 0
	if not _turn.is_empty():
		fr = int(round((signf(y) * 180.0 - y if mirror else y) / float(_turn.step)))
	if fr != _turn_frame:
		_turn_frame = fr
		_place_boat()

## a picture's place on a turning sheet (they all share one layout), as 0..1 of the sheet
func _turn_region(fr: int) -> Rect2:
	var i := fr + 6 if fr < 0 else fr + 5
	var cols := int(_turn.cols)
	var rows := ceili(12.0 / cols)
	return Rect2(float(i % cols) / cols, float(i / cols) / rows, 1.0 / cols, 1.0 / rows)

## the hull as an ellipse around the pivot, in the given picture, seen as if not mirrored: {"c": centre, "r": radii}
func boat_hull(fr := 99) -> Dictionary:
	if fr == 99: fr = _turn_frame
	if _hulls.has(fr): return _hulls[fr]
	var h := {"c": Vector2.ZERO, "r": Vector2(80, 45)}
	if _scene.is_empty(): return h
	if fr != 0 and not _turn.is_empty():
		var k: float = float(_scene.unit_px) / float(_turn.unit_px) * float(_turn.cell)
		var q: Array = _turn.rects[fr + 6 if fr < 0 else fr + 5]
		var rect := Rect2(Vector2(q[0], q[1]) * k, Vector2(q[2] - q[0], q[3] - q[1]) * k)
		h = {"c": rect.get_center() - Vector2(_turn.origin[0], _turn.origin[1]) * k, "r": rect.size * 0.5 * Vector2(0.9, 0.78)}
	elif _side_tex != null:
		var used := Rect2(Vector2.ZERO, _side_tex.get_size())
		var img := _side_tex.get_image()
		if img:
			if img.is_compressed(): img.decompress()
			var u := img.get_used_rect()
			if u.size.x > 4: used = Rect2(u)
		var k: float = float(_scene.unit_px) / float(_boat_info.unit_px)
		var rect := Rect2(used.position * k, used.size * k)
		h = {"c": rect.get_center() - Vector2(_boat_info.origin[0], _boat_info.origin[1]) * _side_tex.get_size() * k, "r": rect.size * 0.5 * Vector2(0.9, 0.78)}
	_hulls[fr] = h
	return h

## the hull's foam: an image of its blurred footprint (see render_foam in vf_topdown.py), drawn by vf_foam.gdshader
func _foam_rect() -> TextureRect:
	var f := TextureRect.new()
	f.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	f.stretch_mode = TextureRect.STRETCH_SCALE
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f.show_behind_parent = true
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/vf_foam.gdshader")
	f.material = m
	return f

func _reflect_rect() -> TextureRect:
	var f := TextureRect.new()
	f.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	f.stretch_mode = TextureRect.STRETCH_SCALE
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f.show_behind_parent = true
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/vf_reflect.gdshader")
	f.material = m
	return f

func _fit_reflect(f: TextureRect, boat_name: String, info: Dictionary, sprite_size: Vector2, fr := 0) -> void:
	var r := _turn_region(fr) if fr != 0 else Rect2(0, 0, 1, 1)
	f.texture = _tex(("boats_turn/%s_reflect.png" if fr != 0 else "boats_reflect/%s.png") % VFData.slug(boat_name))
	f.size = sprite_size * float(info.get("reflect_pad", 2.2))
	f.position = (sprite_size - f.size) * 0.5
	var m := f.material as ShaderMaterial
	m.set_shader_parameter("region", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
	if not _scene.is_empty(): m.set_shader_parameter("water", Color(_scene.water[1]))
	f.visible = _fx_on and not info.get("floats", false)

func _fit_foam(f: TextureRect, boat_name: String, info: Dictionary, sprite_size: Vector2, fr := 0) -> void:
	var r := _turn_region(fr) if fr != 0 else Rect2(0, 0, 1, 1)
	f.texture = _tex(("boats_turn/%s_foam.png" if fr != 0 else "boats_foam/%s.png") % VFData.slug(boat_name))
	f.size = sprite_size * float(info.get("foam_pad", 1.5))
	f.position = (sprite_size - f.size) * 0.5
	var m := f.material as ShaderMaterial
	m.set_shader_parameter("region", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
	m.set_shader_parameter("foam_amount", 0.0 if info.get("floats", false) else 1.0)
	if not _scene.is_empty():
		m.set_shader_parameter("foam_color", Color(_scene.water[0]).lerp(Color.WHITE, 0.75))
		m.set_shader_parameter("shade_color", Color(_scene.water[1]).darkened(0.65))

func _place_boat() -> void:
	if _scene.is_empty() or _boat_info.is_empty() or _side_tex == null: return
	var fr := _turn_frame if not _turn.is_empty() else 0
	var k: float = float(_scene.unit_px) / float(_boat_info.unit_px)
	var side_size := _side_tex.get_size() * k
	_side_pivot = Vector2(_boat_info.origin[0], _boat_info.origin[1]) * side_size
	if fr == 0:
		boat.texture = _side_tex
		boat.size = side_size
		boat.pivot_offset = _side_pivot
		_fit_foam(boat_foam, _boat, _boat_info, boat.size)
		_fit_reflect(boat_reflect, _boat, _boat_info, boat.size)
	else:
		# another angle: the captain is part of the picture, the sprite takes over again in the side view
		var cell := float(_turn.cell)
		var at := _turn_region(fr)
		var tk: float = float(_scene.unit_px) / float(_turn.unit_px)
		_turn_atlas.region = Rect2(at.position * _turn_atlas.atlas.get_size(), Vector2(cell, cell))
		boat.texture = _turn_atlas
		boat.size = Vector2(cell, cell) * tk
		boat.pivot_offset = Vector2(_turn.origin[0], _turn.origin[1]) * boat.size
		_fit_foam(boat_foam, _boat, _turn, boat.size, fr)
		_fit_reflect(boat_reflect, _boat, _turn, boat.size, fr)
	if boat_pos.x < 0.0: boat_pos = Vector2(_scene.boat[0], _scene.boat[1]) * SCENE
	boat.position = boat_pos - boat.pivot_offset
	fisher.visible = fr == 0
	# fisher: his anchor (where he sits) on the boat's seat point, scaled to scene units.
	# He is a child of the boat, so he mirrors with it when the boat turns around.
	if _fisher_info.is_empty(): return
	var cell: float = _fisher_info.cell
	var fk: float = float(_scene.unit_px) / float(_fisher_info.unit_px)
	fisher.size = Vector2(cell, cell) * fk
	var seat: Array = _boat_info.get("seat", _boat_info.deck)
	fisher.position = Vector2(seat[0], seat[1]) * side_size - Vector2(_fisher_info.feet[0], _fisher_info.feet[1]) * fisher.size
	_set_frame()

func _frames(anim: String) -> int:
	return int(_fisher_info.get(anim, {}).get("frames", 1))

func _fps(anim: String) -> float:
	return float(_fisher_info.get(anim, {}).get("fps", 7.0 if anim == "idle" else 18.0))

## one-shot length in seconds (a "loop_range" is held for "hold" seconds, e.g. the doze)
func _anim_len(anim: String) -> float:
	var e: Dictionary = _fisher_info.get(anim, {})
	var n := _frames(anim)
	if e.has("loop_range"): return n / _fps(anim) + float(e.hold)
	return n / _fps(anim)

func _frame_index() -> int:
	var n := _frames(_anim)
	var fps := _fps(_anim)
	var e: Dictionary = _fisher_info.get(_anim, {})
	var i := int(_anim_t * fps)
	if _anim == "idle" or e.get("loop", false): return i % n
	if e.has("loop_range"):
		var a: int = e.loop_range[0]
		var b: int = e.loop_range[1]
		if i < a: return i
		var t2 := _anim_t - a / fps
		if t2 < float(e.hold): return a + int(t2 * fps) % (b - a + 1)
		return mini(b + 1 + int((t2 - float(e.hold)) * fps), n - 1)
	return mini(i, n - 1)

func _standing(anim: String) -> bool:
	return anim in _fisher_info.get("standing", ["cast", "reel"])

## what follows a finished one-shot: a queued reaction, then sitting back down, then idle
func _next_anim() -> void:
	if _standing(_anim):
		if _react != "" and _fisher_tex.has(_react):
			var r := _react
			_react = ""
			play_anim(r)
		else:
			play_anim("sit" if _anim in _fisher_info.get("up", []) and _fisher_tex.has("sit") else "idle")   # (he got up to cheer)
	else:
		play_anim("idle")

## idle gags every few seconds; waves when a gull flies by
func _pick_idle() -> void:
	var gags: Array = []
	for g in _fisher_info.get("idles", []):
		if _fisher_tex.has(g) and g != "wave": gags.append(g)
	if gags.is_empty(): return
	var here := boat.position + boat.pivot_offset
	var pick: String = gags.pick_random()
	if _fisher_tex.has("wave"):
		for g in _gulls:
			if (g.pos as Vector2).distance_to(here) < 420.0:
				pick = "wave"
				break
	play_anim(pick)

## the catch decides his mood: dance for a new species, fist pump for a big catch (chest, pet,
## lucky splash, the biome's top fish or a special one), facepalm / shrug when the line comes up empty
func react_trip(res: Dictionary) -> void:
	var fish: Dictionary = res.get("fish", {})
	var kind := ""
	if fish.is_empty() and res.get("chest", {}).is_empty() and String(res.get("pet", "")) == "":
		kind = ["sad", "shrug"].pick_random()
	elif not res.get("new_species", []).is_empty():
		kind = "dance"
	elif not res.get("chest", {}).is_empty() or String(res.get("pet", "")) != "" or int(res.get("lucky", 0)) > 0:
		kind = "happy"
	elif _t - _last_cheer > 25.0:
		var tiers: Array = VFData.BIOMES.get(_biome, {}).get("fish", [])
		for f in fish:
			var i := tiers.find(f)
			if i < 0 or i == tiers.size() - 1: kind = "happy"
	if kind == "happy" or kind == "dance": _last_cheer = _t
	react(kind)

func react(kind: String) -> void:
	if kind == "" or not _fisher_tex.has(kind): return
	if _standing(_anim): _react = kind      # after the cast / reel finishes
	else: play_anim(kind)

func _set_frame() -> void:
	if hat_layer: hat_layer.queue_redraw()
	var t: Texture2D = _fisher_tex.get(_anim)
	if t == null: return
	var cell: float = _fisher_info.get("cell", 256)
	# (a long sheet wraps onto more rows: many phones can't load a picture over 4096 px and draw a black box instead)
	var cols := maxi(1, int(t.get_width() / cell))
	var i := _frame_index()
	var at := AtlasTexture.new()
	at.atlas = t
	at.region = Rect2((i % cols) * cell, floori(float(i) / cols) * cell, cell, cell)
	fisher.texture = at

## His hat, a picture of assets/vf/hats/<VF.hat>.png (one per view, tools/blender/vf_hats.py) with its pivot on his head. In the
## side view the head point, its tilt and which way he's looking come from fisher.head[anim][frame] (0..1 of his cell); in a turning
## picture from turn.head (0..1 of the boat's cell), looking that way. In the boat's own units, so it mirrors and bobs with it.
func _draw_hat() -> void:
	if _hats_info.is_empty() or _scene.is_empty(): return
	if VF.hat != _hat_name:
		_hat_name = VF.hat
		_hat_tex = _tex("hats/%s.png" % _hat_name)
	var spot := _hat_spot()
	if _hat_tex == null or spot.is_empty(): return
	var cell: float = _hats_info.cell
	var k: float = float(_scene.unit_px) / float(_hats_info.unit_px)
	hat_layer.draw_set_transform(spot.at, spot.tilt, Vector2(k, k))
	hat_layer.draw_texture_rect_region(_hat_tex, Rect2(-Vector2(_hats_info.pivot[0], _hats_info.pivot[1]) * cell, Vector2(cell, cell)),
		Rect2(spot.view * cell, 0, cell, cell))

## where his head is now, in the boat's units: {"at", "tilt", "view"}, or {} when it can't be seen (a turning picture whose head
## point is null: something on the boat is in front of him)
func _hat_spot() -> Dictionary:
	var fr := _turn_frame if not _turn.is_empty() else 0
	if fr == 0:
		var heads: Dictionary = _fisher_info.get("head", {})
		var frames: Array = heads.get(_anim, heads.get("idle", []))
		if frames.is_empty(): return {}
		var h: Array = frames[mini(_frame_index(), frames.size() - 1)]
		return {"at": fisher.position + Vector2(h[0], h[1]) * fisher.size, "tilt": float(h[2]), "view": int(h[3])}
	var turn_heads: Array = _turn.get("head", [])
	var i := fr + 6 if fr < 0 else fr + 5
	if i >= turn_heads.size() or not turn_heads[i] is Array: return {}
	return {"at": Vector2(turn_heads[i][0], turn_heads[i][1]) * boat.size, "tilt": 0.0, "view": fr + 6}

func set_rod(name: String) -> void:
	if name == _rod_name: return
	_rod_name = name
	_rod_tex = _tex("rods_hand/%s.png" % VFData.slug(name))
	_rod_info = manifest.get("rods_hand", {}).get(name, {"grip": [0.08, 0.5], "tip": [0.98, 0.5]})

func _fisher_point(key: String, fallback: Array) -> Vector2:
	var pts: Array = _fisher_info.get(_anim, {}).get(key, [fallback])
	var tp: Array = pts[mini(_frame_index(), pts.size() - 1)]
	var local := fisher.position + Vector2(tp[0], tp[1]) * fisher.size
	# same order as the Control transform: scale (incl. the mirror when facing left), then rotate
	return boat.position + boat.pivot_offset + ((local - _side_pivot) * boat.scale).rotated(boat.rotation)

func rod_grip() -> Vector2:
	return _fisher_point("rod_grip", [0.45, 0.6])

func play_anim(a: String) -> void:
	if not _fisher_tex.has(a): a = "idle"
	var from_standing := _standing(_anim) and _anim != "cast"
	_anim = a
	_anim_t = 0.0
	if a == "cast":
		_react = ""
		if from_standing: _anim_t = 2.0 / _fps("cast")     # already up: skip getting off the cooler
	if a == "idle": _idle_wait = randf_range(4.0, 9.0)

func rod_tip() -> Vector2:
	if _fisher_info.is_empty() or _boat_info.is_empty(): return _bobber_home
	var g := rod_grip()
	var t: Vector2 = _fisher_point("rod_tip", [0.6, 0.45])
	return t + _rod_side(g, t) * _rod_bend * ROD_BEND * (t - g).length()

# ------------------------------------------------------------------ life
func _mask_px(p: Vector2) -> Color:
	if _mask == null: return Color(1, 0.5, 0, 1)
	if p.y >= SCENE.y:                                    # the open sea: deep everywhere, but for the islands
		for i in isles:
			var q: Vector2 = p - i.rect.position
			if not (i.rect as Rect2).has_point(p): continue
			if i.flip: q.x = i.rect.size.x - 1.0 - q.x
			var img: Image = i.mask
			var c := img.get_pixel(clampi(int(q.x / 4.0), 0, img.get_width() - 1), clampi(int(q.y / 4.0), 0, img.get_height() - 1))
			return c if c.a > 0.5 else Color(0, 0, 0, 0)
		return Color(1, 1, 0, 1)
	p.x = SCENE.x - absf(SCENE.x - absf(p.x))             # (the coast goes on mirrored)
	return _mask.get_pixel(clampi(int(p.x / SCENE.x * _mask.get_width()), 0, _mask.get_width() - 1),
		clampi(int(p.y / SCENE.y * _mask.get_height()), 0, _mask.get_height() - 1))

func _in_water(p: Vector2, min_depth := 0.12) -> bool:
	var c := _mask_px(p)
	return c.a > 0.5 and c.g >= min_depth

func _open_water(p: Vector2) -> bool:
	if not _in_water(p, 0.2): return false
	for d in [Vector2(90, 0), Vector2(-90, 0), Vector2(0, 70), Vector2(0, -70)]:      # room for a whole fish
		if _mask_px(p + d).a < 0.5: return false
	return true

func _on_beach(p: Vector2) -> bool:
	if _shop_rect().grow(100.0).has_point(p) or _mask_px(p + Vector2(0, 60)).a < 0.5: return false
	# all along the crab's walk: sand under it, sand behind it and water in front (the dock and the rowboat have boards in front)
	for x in [-110.0, -55.0, 0.0, 55.0, 110.0]:
		if _mask_px(p + Vector2(x, 0)).a > 0.3 or _mask_px(p + Vector2(x, -90)).a > 0.3 or _mask_px(p + Vector2(x, 130)).a < 0.5: return false
	return true

## somewhere that suits, in the bay's picture unless you say where to look
func _rand_point(pred: Callable, tries := 3000, area := Rect2(Vector2.ZERO, SCENE)) -> Variant:
	for i in tries:
		var p := area.position + Vector2(randf(), randf()) * area.size
		if pred.call(p): return p
	return null

func _spawn_life() -> void:
	_fish.clear()
	_big.clear()
	_gulls.clear()
	_crabs.clear()
	_floaters.clear()
	_resident = {}
	_thief = {}
	_say_t = 0.0
	if not _species.is_empty():
		for i in 16:
			var p = _rand_point(_open_water, 3000, view.grow(300.0))
			if p == null: break
			var sp: Dictionary = _species[randi() % _species.size()]
			var a := randf() * TAU
			_fish.append({"pos": p, "vel": Vector2.from_angle(a) * 40.0, "ang": a, "speed": randf_range(25, 55),
				"target": p, "sp": sp, "size": randf_range(0.6, 1.0), "wig": randf() * TAU})
	var bigs := {"Ocean": ["whale", "manta"], "Abyss": ["manta"], "Space": ["whale"], "Sky": ["manta"]}
	for kind in bigs.get(_biome, []):
		var t := _tex("life/%s.png" % kind)
		if t: _big.append({"tex": t, "kind": kind, "pos": Vector2(-1e6, 0), "wait": randf_range(4, 14), "vel": Vector2(40, -6)})
	if _biome in ["River", "Ocean", "Volcanic", "Sky"]:
		var g := _tex("life/gull.png")
		for i in 3:
			var ang := randf_range(-0.4, 0.4) + (PI if randf() < 0.5 else 0.0)
			_gulls.append({"tex": g, "pos": Vector2(randf() * SCENE.x, randf_range(0.05, 0.6) * SCENE.y), "ang": ang,
				"turn": 0.0, "speed": randf_range(95, 135), "ph": randf() * TAU, "glide": 0.0, "fr": 0.0, "scared": 0.0})
	if _biome in ["River", "Ocean"]:
		var c := _tex("life/crab.png")
		for i in 3:
			var p = _rand_point(func(q): return _on_beach(q) and _crabs.all(func(o): return o.home.distance_to(q) > 360.0))
			if p != null: _crabs.append({"tex": c, "pos": p, "home": p, "ph": randf() * TAU, "dir": 1.0, "wait": randf() * 2.0, "x": 0.0, "tilt": 0.0, "hop": 0.0})

func _process(delta: float) -> void:
	_t += delta
	_anim_t += delta
	if _anim == "idle":
		_idle_wait -= delta
		if _idle_wait <= 0.0:
			_idle_wait = randf_range(4.0, 9.0)
			_pick_idle()
	elif _anim_t > _anim_len(_anim) + (0.25 if _anim in ["cast", "reel"] else 0.08):
		_next_anim()
	_set_frame()
	_tick_merchant(delta)
	_fleet_tick()
	var floating := _cast_t < 0.0 and not reeled and _reel_t < 0.0
	for f in _fish:
		# wander toward a target in deep enough water; turn at a limited rate
		if boat_speed > 170.0 and f.pos.distance_to(boat_pos) < 250.0:         # here comes a boat: out of the way!
			f.target = f.pos + (f.pos - boat_pos).normalized() * 300.0
			f.speed = 150.0
		elif floating and f.pos.distance_to(_bobber) < 360.0 and randf() < delta * 0.35:      # what's that? a look at the float, and off again
			f.target = _bobber + Vector2.from_angle(randf() * TAU) * randf_range(26.0, 60.0)
			f.speed = randf_range(45.0, 70.0)
		elif f.pos.distance_to(f.target) < 40.0 or not _in_water(f.target, 0.18):
			for _i in 12:
				var cand: Vector2 = f.pos + Vector2.from_angle(randf() * TAU) * randf_range(150, 420)
				if _open_water(cand) and _in_water((f.pos + cand) * 0.5, 0.12):
					f.target = cand
					break
			f.speed = randf_range(22, 60)
		if not _in_water(f.pos + Vector2.from_angle(f.ang) * 120.0, 0.12):      # the shore, the dock or a rowboat ahead
			f.target = f.pos + (Vector2(clampf(f.pos.x, 300.0, SCENE.x - 300.0), SCENE.y * 0.9) - f.pos).limit_length(300.0) if f.pos.y < SCENE.y else f.pos - Vector2.from_angle(f.ang) * 300.0
		if not view.grow(620.0).has_point(f.pos):              # you've sailed on: there are fish here too
			var here = _rand_point(func(q): return not view.has_point(q) and _open_water(q), 60, view.grow(420.0).intersection(WORLD))
			if here != null:
				f.pos = here
				f.target = here
		var want_ang: float = (f.target - f.pos).angle()
		f.ang = rotate_toward(f.ang, want_ang, 1.6 * delta)
		f.vel = Vector2.from_angle(f.ang) * f.speed
		f.pos += f.vel * delta
	for b in _big:
		if b.wait > 0.0:
			b.wait -= delta
			if b.wait <= 0.0 and b.kind != "gerald": b.pos = Vector2(view.position.x - 500.0, clampf(view.get_center().y + randf_range(0.05, 0.35) * view.size.y, 640.0, WORLD.end.y))
			continue
		b.pos += b.vel * delta
		if b.kind == "gerald":
			if b.line != "" and (b.pos.x - boat_pos.x) * b.vel.x > 0.0:      # he's just gone by
				say(b.line)
				AudioManager.play_fun("laugh", -17.0, 0.8)
				if not VF.auto_on: VFHaptics.buzz("gerald")
				b.line = ""
		elif not view.grow(900.0).has_point(b.pos):
			b.wait = randf_range(15, 35)
	_big = _big.filter(func(b): return b.kind != "gerald" or (b.pos.x - view.get_center().x) * signf(b.vel.x) < view.size.x * 0.5 + 500.0)
	for g in _gulls:
		# wander: ease the turn rate toward a slowly changing target
		var want := sin(_t * 0.23 + g.ph) * 0.35 + sin(_t * 0.07 + g.ph * 2.0) * 0.25
		g.turn = lerpf(g.turn, want, delta * 0.8)
		g.ang += g.turn * delta
		g.scared = maxf(0.0, g.scared - delta)
		g.pos += Vector2.from_angle(g.ang) * g.speed * (2.4 if g.scared > 0.0 else 1.0) * delta
		# alternate flapping and gliding
		g.glide -= delta
		if g.glide < -2.4: g.glide = randf_range(1.0, 2.2)
		if g.glide <= 0.0 or g.scared > 0.0: g.fr += delta * (24.0 if g.scared > 0.0 else 11.0)
		if not view.grow(220.0).has_point(g.pos):
			var from_left := randf() < 0.5
			g.pos = Vector2(view.position.x - 180.0 if from_left else view.end.x + 180.0, view.position.y + randf_range(0.05, 0.6) * view.size.y)
			g.ang = randf_range(-0.3, 0.3) + (0.0 if from_left else PI)
			g.turn = 0.0
	for c in _crabs:
		c.ph += delta
		c.hop = maxf(0.0, c.hop - delta * 1.8)
		if c.wait > 0.0:
			c.wait -= delta
		else:
			c.x += c.dir * (55.0 + 240.0 * c.hop) * delta
			if absf(c.x) > 80.0:
				c.dir = -signf(c.x)
				c.wait = randf_range(0.6, 2.5)
			elif randf() < delta * 0.4:
				c.dir = -c.dir
				c.wait = randf_range(0.6, 2.5)
		var walking: bool = c.wait <= 0.0
		c.pos = c.home + Vector2(c.x, (sin(c.ph * 14.0) * 1.2 if walking else 0.0) - sin(c.hop * PI) * CRAB_HOP)
		c.tilt = sin(c.ph * 14.0) * 0.08 if walking else 0.0
	_tick_finds(delta)
	_show_heading()
	boat.position = boat_pos - boat.pivot_offset
	boat.rotation = sin(_t * 1.1) * 0.025 + boat_lean
	for i in isles: i.top.visible = boat_pos.y < i.mid.y and (i.rect as Rect2).grow(160.0).has_point(boat_pos)
	var bob := 1.0 + sin(_t * 1.6) * 0.008
	boat.scale = Vector2(bob * facing, bob)
	if randf() < delta * 0.6 and _cast_t < 0.0 and not reeled and _reel_t < 0.0:
		_add_ripple(_bobber, 34.0, 1.5, 0.0)
	_tick_reel(delta)
	if _cast_t >= 0.0:
		_cast_t += delta / 0.42
		var k := clampf(_cast_t, 0.0, 1.0)
		var tip := rod_tip()
		_bobber = (tip if _cast_t < 0.0 else _cast_from).lerp(_cast_to, k) + Vector2(0, -sin(k * PI) * 130.0)
		if _cast_t >= 1.0:
			_cast_t = -1.0
			_bobber = _cast_to
			splash(_bobber)
			burst("splash", _bobber)
			if _cast_done.is_valid(): _cast_done.call()
	if not _dart.is_empty():
		_dart.t += delta / CATCH_BITE
		_dart.pos = (_dart.from as Vector2).lerp(_bobber, minf(_dart.t, 1.0))
		if _dart.t >= 1.0:
			_dart = {}
	_tick_catch(delta)
	_tick_camera(delta)
	_tick_daylight(delta)
	_tick_company(delta)
	_leap_wait -= delta
	if _leap_wait <= 0.0:
		_leap_wait = randf_range(8.0, 20.0)
		_wild_leap()
	for r in _ripples: r.t += delta
	_ripples = _ripples.filter(func(r): return r.t < 1.4)
	life_layer.queue_redraw()
	sky_layer.queue_redraw()
	over.queue_redraw()

## One creature from a sheet of tools/blender/vf_life.py. Its rows are headings on the water, seen from the game's camera:
## toward the camera .. right .. away from it. The other side is the same sheet mirrored, and a small turn of the sprite
## makes up the rest of the way. ang: where it's going on screen. scale_px: scene px per model unit. frame: -1 runs the cycle.
func _life_draw(layer: Control, sp: Dictionary, p: Vector2, ang: float, scale_px: float, col: Color, phase := 0.0, frame := -1) -> void:
	var t: Texture2D = sp.tex
	if t == null: return
	var cell: float = sp.cell
	var flip := cos(ang) < 0.0
	var side := atan2(sin(ang), absf(cos(ang)))              # the way it goes, folded onto the right-hand side
	var row := 0
	var rest := side
	if int(sp.rows) > 1:
		var on_water := rad_to_deg(atan2(-sin(side) / 0.82, cos(side)))    # (the view squeezes depth)
		row = clampi(int(round((on_water + 90.0) / 45.0)), 0, int(sp.rows) - 1)
		var th := deg_to_rad(-90.0 + row * 45.0)
		rest = side - atan2(-sin(th) * 0.82, cos(th))
	var fi := frame if frame >= 0 else int(_t * 11.0 + phase * 3.0) % int(sp.frames)
	var sc: float = scale_px / float(sp.unit_px)
	layer.draw_set_transform(p, -rest if flip else rest, Vector2(-sc if flip else sc, sc))
	layer.draw_texture_rect_region(t, Rect2(-cell * 0.5, -cell * 0.5, cell, cell), Rect2(fi * cell, row * cell, cell, cell), col)

const BIG_LEN := {"whale": 11.0, "manta": 7.0}    # how long, in the scene's units (a rival's shape has its own, spawn_gerald)

## He's a dark shape under the water, which on the darkest water would be no shape at all: there he's a pale one (the colour
## multiplies his dark sheet, so these numbers brighten it).
func _gerald_col() -> Color:
	return Color(4.5, 5.5, 6.5, 0.4) if water_tint.get_luminance() < 0.12 else Color(1, 1, 1, 0.5)


func _draw_life() -> void:
	var u: float = float(_scene.get("unit_px", 56.0))
	for b in _big:
		if b.wait > 0.0: continue
		var len_px: float = u * float(b.get("len", BIG_LEN.get(b.kind, 7.0)))
		var big_info: Dictionary = manifest.get("life", {}).get("big", {"cell": 192, "frames": 8})
		var sp := {"tex": b.tex, "frames": big_info.frames, "cell": float(big_info.cell), "rows": 1, "unit_px": float(big_info.cell)}
		_life_draw(life_layer, sp, b.pos + Vector2(30, 40), b.vel.angle(), len_px, Color(0, 0.05, 0.1, 0.12))
		var col := _gerald_col() if b.kind == "gerald" else Color(water_tint.r, water_tint.g, water_tint.b, 0.35).lerp(Color(1, 1, 1, 0.35), 0.3)
		_life_draw(life_layer, sp, b.pos, b.vel.angle(), len_px, col)
	for f in _fish:
		var depth := _mask_px(f.pos).g
		var fish_px: float = u * 0.8 * f.size
		_life_draw(life_layer, f.sp, f.pos + Vector2(10, 14) * (0.5 + depth), f.vel.angle(), fish_px, Color(0, 0.05, 0.1, 0.11), f.wig)
		var a := clampf(1.0 - depth * 0.35, 0.55, 1.0)
		_life_draw(life_layer, f.sp, f.pos, f.vel.angle(), fish_px, Color(1, 1, 1, a).lerp(Color(water_tint.r, water_tint.g, water_tint.b, a), 0.08 + depth * 0.2), f.wig)
	if not _dart.is_empty():
		_life_draw(life_layer, _dart.sp, _dart.pos, ((_bobber - (_dart.from as Vector2))).angle(), u * 1.0, Color(1, 1, 1, 0.95))
	var crab_info: Dictionary = manifest.get("life", {}).get("crab", {})
	for c in _crabs:
		var ct: Texture2D = c.tex
		if ct == null or crab_info.is_empty(): continue
		var cell: float = crab_info.cell
		var cs: float = u * 0.42 / float(crab_info.unit_px)
		var walking: bool = c.wait <= 0.0
		var src := Rect2(int(c.ph * (13.0 if walking else 4.0)) % int(crab_info.frames) * cell, 0.0 if walking else cell, cell, cell)
		var dst := Rect2(-cell * 0.5, -cell * 0.5, cell, cell)
		var ground: Vector2 = c.pos + Vector2(0.0, sin(c.hop * PI) * CRAB_HOP)
		life_layer.draw_set_transform(ground + Vector2(4, 7), 0.0, Vector2(cs, cs * 0.8))
		life_layer.draw_texture_rect_region(ct, dst, src, Color(0, 0, 0, 0.2))
		life_layer.draw_set_transform(c.pos, c.hop * TAU, Vector2(cs, cs))           # (a somersault, if you poked it)
		life_layer.draw_texture_rect_region(ct, dst, src)
	_draw_finds()
	life_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for f in _flashes:                       # foam where a fish came out
		life_layer.draw_set_transform(f.p, 0.0, Vector2(1.0, 0.5))
		life_layer.draw_circle(Vector2.ZERO, f.r * (0.45 + 0.55 * f.t), Color(1, 1, 1, (1.0 - f.t) * (1.0 - f.t) * 0.85))
	life_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for r in _ripples:                       # water rings live under the boats
		if r.t < 0.0: continue
		var k: float = r.t / 1.4
		life_layer.draw_arc(r.pos, 6.0 + k * r.max, 0, TAU, 40, Color(1, 1, 1, (1.0 - k) * 0.55), r.w, true)

func _draw_sky() -> void:
	var u: float = float(_scene.get("unit_px", 56.0))
	var info: Dictionary = manifest.get("life", {}).get("gull", {})
	if info.is_empty(): return
	for g in _gulls:
		var t: Texture2D = g.tex
		if t == null or night_amount > 0.6: continue
		var sp := {"tex": t, "frames": info.frames, "cell": float(info.cell), "rows": 5, "unit_px": float(info.unit_px)}
		var fi: int = int(info.glide) if g.glide > 0.0 and g.scared <= 0.0 else int(g.fr) % int(info.frames)     # wings out to glide
		_life_draw(sky_layer, sp, g.pos + Vector2(90, 150), g.ang, u * 0.62, Color(0, 0.05, 0.1, 0.14), 0.0, fi)
		_life_draw(sky_layer, sp, g.pos, g.ang, u * 0.62, Color.WHITE, 0.0, fi)
	if not _thief.is_empty():               # the thief, your fish in its beak
		var sp := {"tex": _tex("life/gull.png"), "frames": info.frames, "cell": float(info.cell), "rows": 5, "unit_px": float(info.unit_px)}
		var ang: float = (_thief.vel as Vector2).angle()
		var fs: Dictionary = _thief.fish
		_life_draw(sky_layer, sp, _thief.pos + Vector2(90, 150), ang, u * 0.68, Color(0, 0.05, 0.1, 0.14), 0.0, int(_thief.fr) % int(info.frames))
		if fs.get("tex") != null:
			_life_draw(sky_layer, fs, _thief.pos + (_thief.vel as Vector2).normalized() * u * 0.62 + Vector2(0, u * 0.28), ang + 1.2, u * 0.42, Color.WHITE, 0.0, 0)
		_life_draw(sky_layer, sp, _thief.pos, ang, u * 0.68, Color.WHITE, 0.0, int(_thief.fr) % int(info.frames))
	sky_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_rod() -> void:
	if _rod_tex == null or _fisher_info.is_empty(): return
	var g := rod_grip()
	var t: Vector2 = _fisher_point("rod_tip", [0.6, 0.45])       # where it points, not bent
	var sz := _rod_tex.get_size()
	var gs := Vector2(_rod_info.grip[0], _rod_info.grip[1]) * sz
	var ts := Vector2(_rod_info.tip[0], _rod_info.tip[1]) * sz
	var k := (t - g).length() / maxf(1.0, (ts - gs).length())
	var bend := _rod_side(g, t) * _rod_bend * ROD_BEND * (t - g).length()
	var top := -gs.y * k
	var bottom := (sz.y - gs.y) * k
	var n_seg := 12
	var white := PackedColorArray([Color.WHITE])
	for i in n_seg:
		var u0 := float(i) / n_seg
		var u1 := float(i + 1) / n_seg
		var s0 := (u0 * sz.x - gs.x) / (ts.x - gs.x)
		var s1 := (u1 * sz.x - gs.x) / (ts.x - gs.x)
		var p0 := g + (t - g) * s0 + bend * maxf(s0, 0.0) * maxf(s0, 0.0)
		var p1 := g + (t - g) * s1 + bend * maxf(s1, 0.0) * maxf(s1, 0.0)
		var n0 := ((t - g) + bend * 2.0 * maxf(s0, 0.0)).normalized().rotated(PI * 0.5)
		var n1 := ((t - g) + bend * 2.0 * maxf(s1, 0.0)).normalized().rotated(PI * 0.5)
		over.draw_polygon(PackedVector2Array([p0 + n0 * top, p1 + n1 * top, p1 + n1 * bottom, p0 + n0 * bottom]), white,
			PackedVector2Array([Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1), Vector2(u0, 1)]), _rod_tex)

## the way the rod bends under a fish: down, whichever way he's facing
func _rod_side(g: Vector2, t: Vector2) -> Vector2:
	var n := (t - g).orthogonal().normalized()
	return n if n.y > 0.0 else -n

func _draw_over() -> void:
	if _turn_frame != 0:            # under way at an angle: the rod is stowed
		_draw_catch()
		_draw_say()
		return
	_draw_rod()
	_draw_zzz()
	var tip := rod_tip()
	var mid := (tip + _bobber) * 0.5 + Vector2(0, lerpf(30.0, 0.0, _line_tight) if _cast_t < 0.0 else 0.0)
	var buzz := (_bobber - tip).orthogonal().normalized() * sin(_t * 70.0) * 2.4 * _line_tight * _line_tight   # a tight line hums
	var pts := PackedVector2Array()
	for i in 17:
		var k := i / 16.0
		pts.append(tip.lerp(mid, k).lerp(mid.lerp(_bobber, k), k) + buzz * sin(k * PI))
	over.draw_polyline(pts, Color(0.95, 0.95, 0.9, 0.8 + 0.2 * _line_tight), 1.6, true)
	_draw_float()
	_draw_catch()
	_draw_say()

## what the captain just said, over his head (the same size on the screen, whatever the window)
func _draw_say() -> void:
	if _say_t <= 0.0 or _say_text == "": return
	var font: Font = over.get_theme_default_font()
	var k := 1.0 / maxf(root.scale.x, 0.01)
	var fs := int(17.0 * k)
	var head := _fisher_point("head", [0.5, 0.2]) if _turn_frame == 0 else boat_pos + Vector2(0, -90)
	var w := font.get_string_size(_say_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var pad := Vector2(14, 8) * k
	var box := Rect2(head + Vector2(-w.x * 0.5 - pad.x, -w.y - pad.y * 2.0 - 30.0 * k), w + pad * 2.0)
	box.position.x = clampf(box.position.x, view.position.x + 12.0, maxf(view.position.x + 12.0, view.end.x - box.size.x - 12.0))
	_say_box = box
	var a := clampf(_say_t / 0.3, 0.0, 1.0)
	over.modulate.a = 1.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.985, 0.965, 0.92, 0.96 * a)
	sb.set_corner_radius_all(int(14.0 * k))
	sb.shadow_color = Color(0.02, 0.1, 0.14, 0.18 * a)
	sb.shadow_size = int(6.0 * k)
	sb.anti_aliasing = true
	over.draw_style_box(sb, box)
	var tip := head + Vector2(0, -14.0 * k)
	var bx := clampf(head.x, box.position.x + 18.0 * k, box.end.x - 18.0 * k)
	over.draw_colored_polygon(PackedVector2Array([Vector2(bx - 9.0 * k, box.end.y - 1.0), Vector2(bx + 9.0 * k, box.end.y - 1.0), tip]), sb.bg_color)
	over.draw_string(font, box.position + Vector2(pad.x, pad.y + font.get_ascent(fs)), _say_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.17, 0.23, 0.25, a))

## "Zzz" floating up from his hat while he naps (drawn here so it never mirrors)
func _draw_zzz() -> void:
	var e: Dictionary = _fisher_info.get("doze", {})
	if _anim != "doze" or not e.has("loop_range") or _frame_index() < int(e.loop_range[0]): return
	var t2 := _anim_t - float(e.loop_range[0]) / _fps("doze")
	if t2 > float(e.hold): return
	var head := _fisher_point("head", [0.5, 0.2])
	var px := fisher.size.y * absf(boat.scale.y)
	var font := over.get_theme_default_font()
	for k in 3:
		var ph := fmod(t2 * 0.9 + k / 3.0, 1.0)
		var sz := int(px * (0.13 + 0.09 * ph))
		var p := head + Vector2(px * (0.04 + 0.16 * ph) + sin(ph * 6.0 + k) * px * 0.03, -px * (0.05 + 0.3 * ph))
		var a := minf(1.0, ph * 5.0) * minf(1.0, (1.0 - ph) * 2.5)
		over.draw_string_outline(font, p, "z", HORIZONTAL_ALIGNMENT_LEFT, -1, sz, maxi(2, sz / 6), Color(0.15, 0.2, 0.3, a))
		over.draw_string(font, p, "z", HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(1, 1, 1, a))

# ----------------------------------------------------------------- actions
func cast(done: Callable) -> void:
	if not _catch.is_empty(): _burst()           # (casting again already: the fish comes up right now)
	play_anim("cast")
	if aim != Vector2.INF:
		_cast_to = aim + Vector2(randf_range(-6, 6), randf_range(-4, 4))    # right where you tapped
	else:
		var v := view.grow(-40.0)
		_cast_to = (_bobber_home + Vector2(randf_range(-90, 90), randf_range(-50, 50))).clamp(v.position, v.end)
	if not open_water(_cast_to): _cast_to = aim if aim != Vector2.INF else _bobber_home
	_cast_done = done
	cast_started.emit()
	# release the bobber mid-swing
	get_tree().create_timer(float(_fisher_info.get("cast", {}).get("release", 0.22))).timeout.connect(func():
		_cast_from = rod_tip()
		_rod_bend_v += 6.0                        # the rod whips forward
		reeled = false
		_reel_t = -1.0
		_cast_t = 0.0)

func splash(at: Vector2, big := 1.0) -> void:
	for i in 3:
		_add_ripple(at, 50.0 * big, 2.5, -i * 0.15)

# ------------------------------------------------------------ the time of day
## how far into the night (0..1) and how close to sunset or sunrise (0..1) a time of day is
func _day_phase(d: float) -> Vector2:
	var night := smoothstep(0.56, 0.64, d) * (1.0 - smoothstep(0.9, 0.98, d))
	var low := 1.0 - minf(minf(absf(d - 0.56), absf(d - 0.94)), absf(d + 0.06)) / 0.07
	return Vector2(night, clampf(low, 0.0, 1.0))

func _tick_daylight(delta: float) -> void:
	if AudioManager.scenery_fx != _fx_on:
		_fx_on = AudioManager.scenery_fx
		_apply_daylight()
		_place_boat()
		_place_fleet()
	if DAYLIGHT.has(_biome): day_t = fmod(day_t + delta / DAY_LEN, 1.0)     # (with the effects off too: the hour changes what bites, vf_world.gd)
	if not _fx_on or not DAYLIGHT.has(_biome):
		lights_layer.queue_redraw()
		return
	_apply_daylight()
	lights_layer.queue_redraw()

## the shaders' light for this time of day
func _apply_daylight() -> void:
	var water_mat := caustics.material as ShaderMaterial
	var air := atmos.material as ShaderMaterial
	var sky: Dictionary = DAYLIGHT.get(_biome, {})
	var clouds: float = ATMOS.get(_biome, [1.0, 0.0])[1]
	water_mat.set_shader_parameter("mirror", 0.42 if _fx_on else 0.0)
	(backdrop.material as ShaderMaterial).set_shader_parameter("wind", 1.0 + gust if _fx_on else 0.0)
	atmos.visible = _fx_on
	if not _fx_on or sky.is_empty():
		night_amount = 1.0 if sky.is_empty() and _biome != "" else 0.0
		air.set_shader_parameter("land", Color.WHITE)
		air.set_shader_parameter("water", Color.WHITE)
		air.set_shader_parameter("clouds", clouds if _fx_on else 0.0)
		water_mat.set_shader_parameter("glint", Color.WHITE)
		water_mat.set_shader_parameter("sun_at", Vector2(0.7, 0.6))
		water_mat.set_shader_parameter("sun_glow", 0.0)
		water_mat.set_shader_parameter("stars", 1.0 if sky.is_empty() and _fx_on else 0.0)
		_note_night(false)
		return
	var ph := _day_phase(day_t)
	night_amount = ph.x
	var land := Color.WHITE.lerp(sky.dusk[0], ph.y).lerp(sky.night[0], ph.x)
	var water := Color.WHITE.lerp(sky.dusk[1], ph.y).lerp(sky.night[1], ph.x)
	air.set_shader_parameter("land", land)
	air.set_shader_parameter("water", water)
	air.set_shader_parameter("clouds", clouds * (1.0 - ph.x) * (1.0 - 0.5 * ph.y))
	# the sun climbs and sets over the water to the right, the moon hangs further along
	var sun_x := 0.7 + 0.08 * ph.y
	var sun_y := 0.6 - 0.16 * ph.y
	water_mat.set_shader_parameter("sun_at", Vector2(sun_x, sun_y).lerp(Vector2(0.62, 0.42), ph.x))
	water_mat.set_shader_parameter("glint", Color.WHITE.lerp(sky.low, ph.y).lerp(sky.moon, ph.x))
	water_mat.set_shader_parameter("sun_glow", 0.38 * ph.y + 0.1 * ph.x)
	water_mat.set_shader_parameter("stars", ph.x)
	_note_night(ph.x > 0.5)

func _note_night(on: bool) -> void:
	if on == _is_night: return
	_is_night = on
	night_changed.emit(on)

## music for the place and the hour
func night_music() -> bool:
	return _is_night and _biome in NIGHT_MUSIC

## the time of day, for captures: 0.3 midday, 0.57 sunset, 0.75 night
func set_time_of_day(d: float) -> void:
	day_t = d
	_apply_daylight()

func _set_lights() -> void:
	_lights = _scene.get("lights", [])
	_light_color = Color(_scene.get("light_color", "#ffcf7a"))
	_flies.clear()
	if _biome in ["River", "Ocean", "Alien", "Sky"]:
		var col := Color(0.75, 1.0, 0.45) if _biome != "Alien" else Color(0.5, 1.0, 0.9)
		for _i in 16:
			var p = _rand_point(func(q): return _mask_px(q).a < 0.2 and q.y > 130.0, 200)
			if p != null: _flies.append({"home": p, "ph": randf() * TAU, "sp": randf_range(0.3, 0.8), "col": col})

## after dark: lit windows and lamps, their shine on the water, the lantern on your boat, fireflies. Added onto what's there
func _draw_lights() -> void:
	var a := night_amount if _fx_on else 0.0
	if a <= 0.01 or _glow_tex == null: return
	var c := _light_color
	for l in _lights:
		var p := Vector2(l[0], l[1]) * SCENE
		var flick := 0.92 + 0.08 * sin(_t * 9.0 + l[0] * 40.0)
		match l[2]:
			"lamp":
				_glow(p, 78.0, c, 0.36 * a * flick)
				_glow(p, 17.0, c.lightened(0.35), 0.95 * a * flick)
				_shine_on_water(Vector2(l[3], l[4]) * SCENE, 15.0, 62.0, c, 0.5 * a * flick)
			"door":
				_glow(p, 40.0, c, 0.3 * a)
			_:
				_glow(p, 32.0, c, 0.42 * a * flick)
				_glow(p, 11.0, c.lightened(0.4), 0.8 * a * flick)
	# the lantern on your boat
	if _boat != "":
		var at := deck_point() + Vector2(-24.0 * facing, -34.0)
		_glow(at, 135.0, Color("#ffc878"), 0.26 * a)
		_glow(at, 50.0, Color("#ffd28a"), 0.2 * a)
	if _cast_t < 0.0 and not reeled and _dip < 0.5:     # the float stays easy to see
		_glow(_bobber + Vector2(0, -8), 15.0, Color("#ff6a50"), 0.55 * a)
	for f in _flies:
		var q: Vector2 = f.home + Vector2(sin(_t * f.sp + f.ph) * 44.0, cos(_t * f.sp * 1.3 + f.ph) * 22.0)
		var blink := pow(maxf(sin(_t * 1.7 * f.sp + f.ph * 3.0), 0.0), 3.0)
		_glow(q, 11.0, f.col, blink * a * 0.95)

func _glow(p: Vector2, r: float, c: Color, a: float) -> void:
	lights_layer.draw_texture_rect(_glow_tex, Rect2(p.x - r, p.y - r, r * 2.0, r * 2.0), false, Color(c.r, c.g, c.b, a))

## a lamp's long wobbling streak on the water, where the mirror image of it falls
func _shine_on_water(p: Vector2, w: float, h: float, c: Color, a: float) -> void:
	if not _in_water(p, 0.0): return
	for i in 3:
		var sway := sin(_t * (1.9 + i * 0.7) + p.x + i * 2.0) * (2.0 + i * 1.5)
		var hh := h * (1.0 - i * 0.2)
		var ww := w * (1.0 - i * 0.28)
		lights_layer.draw_texture_rect(_glow_tex, Rect2(p.x - ww + sway, p.y - hh, ww * 2.0, hh * 2.0), false, Color(c.r, c.g, c.b, a * 0.5))

## The catch, in three beats: the float goes under and the rod bends; the fish bursts out of the water and flies to
## the boat; it lands at the captain's feet. The bigger the catch, the bigger the show. Returns the seconds until it lands.
const CATCH_BITE := 0.26                      # a fish darts in, a nibble, and the float goes under
const CATCH_FIGHT := [0.1, 0.55, 1.05]        # on the line: everyday, a biome's best fish, something special
const CATCH_FLIGHT := [0.58, 0.8, 1.45]       # in the air

func show_catch(res: Dictionary) -> float:
	var fish: Dictionary = res.get("fish", {})
	if not _catch.is_empty(): _burst()
	if fish.is_empty():
		get_tree().create_timer(0.55).timeout.connect(reel_in)
		return 0.0
	var names: Array = fish.keys()
	names.sort_custom(func(a, b): return VFData.FISH[a].price > VFData.FISH[b].price)
	var giant: bool = String(res.get("size", {}).get("kind", "")) == "giant"       # (then it's the star, whatever else is in there)
	var best: String = res.size.fish if giant else names[0]
	var lv := 2 if giant else _show_level(res, best)
	var sp := _species_entry(best)
	if sp.tex != null:
		var from := _bobber + Vector2.from_angle(randf() * TAU) * 170.0
		for f in _fish:                         # one like it is close by: then it's that one (and it's gone from there)
			if f.sp.tex != sp.tex or f.pos.distance_to(_bobber) > 330.0: continue
			from = f.pos
			f.pos = Vector2(-1e5, -1e5)
			f.target = f.pos
			break
		_dart = {"sp": sp, "from": from, "pos": from, "t": 0.0}
	_catch = {"t": 0.0, "giant": giant, "fight": CATCH_BITE, "burst": CATCH_BITE + CATCH_FIGHT[lv], "lv": lv, "best": best, "extras": _school(fish, int(res.get("count", 1))),
		"nibbled": false, "on": false, "boil": 0.0,
		"felt": not VF.auto_cast, "reeled": res.get("reel", "") != ""}   # the phone buzzes: never on auto-fish, and the mini-game had its own bite
	return CATCH_BITE + CATCH_FIGHT[lv] + CATCH_FLIGHT[lv]

## 2: a new species, an event fish, a boss, a pet. 1: the biome's best fish or a chest, now and then (not every cast)
func _show_level(res: Dictionary, best: String) -> int:
	if not res.get("new_species", []).is_empty() or String(res.get("event_fish", "")) != "" or res.get("boss_caught", false) or String(res.get("pet", "")) != "":
		return 2
	var tiers: Array = VFData.BIOMES.get(_biome, {}).get("fish", [])
	if (best == tiers.back() if not tiers.is_empty() else false) or not res.get("chest", {}).is_empty() or res.get("bull", false):     # (bull: a hot spot's bullseye, vf_world.gd)
		if _t - _last_big_show > 22.0: return 1
	return 0

## the rest of a big catch flies in with it: a few of them, picked by how many there are of each
func _school(fish: Dictionary, count: int) -> Array:
	var n := 0 if count < 3 else 1 if count < 6 else 2 if count < 13 else 3 if count < 31 else 4 if count < 81 else 5
	var out := []
	for _i in n:
		var pick := randi_range(1, maxi(count, 1))
		for f in fish:
			pick -= int(fish[f])
			if pick <= 0:
				out.append(f)
				break
	return out

func _tick_catch(delta: float) -> void:
	delta = minf(delta, 0.05)
	_rod_bend_v += ((_rod_pull + sin(_t * 1.9) * 0.012 - _rod_bend) * 170.0 - _rod_bend_v * 9.0) * delta
	_rod_bend += _rod_bend_v * delta
	_line_tight = move_toward(_line_tight, _tight_to, delta * 7.0)
	_dip = move_toward(_dip, _dip_to, delta * (16.0 if _dip_to > _dip else 4.0))
	_shake = maxf(_shake - delta * 2.2, 0.0)
	if not _catch.is_empty():
		var c := _catch
		c.t += delta
		if not c.nibbled and c.t > c.fight * 0.55:
			c.nibbled = true
			_dip = 0.45
			_add_ripple(_bobber, 22.0, 1.5)
			_rod_bend_v += 3.0
		if not c.on and c.t >= c.fight:
			c.on = true
			_dip_to = 1.0
			_rod_pull = 1.0
			_tight_to = 1.0
			_add_ripple(_bobber, 40.0, 2.0)
			_spray(_bobber, 7, 0.55)
			play_anim("struggle" if c.lv > 0 else "bite")
			AudioManager.play_bite()
			if c.felt and not c.reeled: VFHaptics.buzz("bite")
		if c.on and c.lv > 0:                     # it fights: the water boils, the rod nods
			_rod_pull = 1.0 + sin(_t * 19.0) * 0.16
			c.boil -= delta
			if c.boil <= 0.0:
				c.boil = 0.075
				_spray(_bobber + Vector2(randf_range(-20, 20), randf_range(-8, 8)), 3, 0.55)
				if randf() < 0.3: _add_ripple(_bobber + Vector2(randf_range(-26, 26), randf_range(-12, 12)), 26.0, 1.5)
		if c.t >= c.burst: _burst()
	for f in _leapers:
		f.t += delta
		if f.t < 0.0: continue
		if f.land < 0.0 and f.t >= f.dur:
			if f.has("to"):                       # back in the water
				_water_kick(f.to, 0.55)
				f.land = 1.0
				continue
			f.land = 0.0
			AudioManager.play_flop()
			if f.lv > 0: burst("sparkle", deck_point())
			if f.get("felt", false): VFHaptics.buzz("rare" if f.lv > 0 else "tap")
		elif f.land >= 0.0:
			f.land += delta
	_leapers = _leapers.filter(func(f): return f.land < 0.6)
	for d in _drops:
		d.v.y += 900.0 * delta
		d.p += d.v * delta
		d.t -= delta
	_drops = _drops.filter(func(d): return d.t > 0.0)
	for f in _flashes: f.t += delta / f.life
	_flashes = _flashes.filter(func(f): return f.t < 1.0)

## out it comes
func _burst() -> void:
	var c := _catch
	_catch = {}
	_dart = {}
	var lv: int = c.lv
	_rod_pull = 0.0
	_rod_bend_v -= 7.5 + 2.5 * lv             # the rod whips back up
	_tight_to = 0.0
	_dip_to = 0.0
	_dip = 0.0
	play_anim("yank")
	var at := _bobber
	_spray(at, [20, 38, 70][lv], [1.0, 1.25, 1.7][lv])
	_flashes.append({"p": at, "t": 0.0, "life": [0.5, 0.65, 0.9][lv], "r": [44.0, 66.0, 104.0][lv]})
	for i in 2 + lv:
		_add_ripple(at, 56.0 + 26.0 * lv, 2.5, -i * 0.13)
	AudioManager.play_burst(lv)
	if lv > 0: _last_big_show = _t
	if lv == 2: _shake = 1.0
	_leap(c.best, at, lv, 0.0, true, c.felt)
	if c.get("giant", false) and not _leapers.is_empty():
		_leapers[-1].size *= 1.45
		_leapers[-1].name = "Giant %s!" % c.best
	var i := 0
	for f in c.extras:
		i += 1
		_leap(f, at, 0, 0.05 * i, false)
	get_tree().create_timer(0.14).timeout.connect(reel_in)

func _leap(fish_name: String, from: Vector2, lv: int, delay: float, main: bool, felt := false) -> void:
	var t: Texture2D = _tex("fish/%s.png" % VFData.slug(fish_name))
	if t == null: return
	var u: float = float(_scene.get("unit_px", 56.0))
	var dist := from.distance_to(deck_point())
	_leapers.append({"tex": t, "name": fish_name, "from": from + Vector2(randf_range(-10, 10), randf_range(-4, 4)), "t": -delay, "land": -1.0, "lv": lv, "main": main, "felt": felt,
		"ofs": Vector2(randf_range(-30, 30), randf_range(-8, 12)) if not main else Vector2.ZERO,
		"dur": CATCH_FLIGHT[lv] if main else randf_range(0.5, 0.64),
		"h": clampf(dist * [0.5, 0.62, 0.8][lv], [110.0, 150.0, 240.0][lv], [230.0, 300.0, 400.0][lv]) * (1.0 if main else randf_range(0.7, 1.0)),
		"size": u * ([2.0, 2.7, 3.8][lv] if main else randf_range(1.3, 1.7))})

## now and then something jumps out on the water, for no reason at all
func _wild_leap() -> void:
	var names: Array = VFData.BIOMES.get(_biome, {}).get("fish", []).filter(func(f): return not f in ["Turtle", "Guardian", "Galactic Crab"])
	if names.is_empty() or _mask == null: return
	var from_boat := boat.position + boat.pivot_offset
	var p = _rand_point(func(q): return _in_water(q, 0.3) and q.distance_to(from_boat) > 260.0 and q.distance_to(_bobber) > 180.0, 60, view.intersection(WORLD))
	if p == null: return
	var fish_name: String = "Dolphin" if "Dolphin" in names and randf() < 0.6 else names.pick_random()
	_hop(fish_name, p, p + Vector2(randf_range(70.0, 130.0) * _bulk(fish_name) * (1.0 if randf() < 0.5 else -1.0), randf_range(-12.0, 12.0)))

func _bulk(fish_name: String) -> float:
	return 1.5 if fish_name in ["Dolphin", "Shark"] else 1.0

## at full speed, out on the water: one or two of the locals jump along beside the boat. They think it's a race.
var _full_t := 0.0                # seconds at (nearly) full speed
var _company_wait := 0.0
var _company_from := Vector2.ZERO # (where the boat was, for which way it's going)
var _raced := false               # he's said it once
const RACE_LINES := ["They think it's a race.", "Look who's keeping up!", "It's not a race. ...It's a bit of a race."]

func _tick_company(delta: float) -> void:
	var way := boat_pos - _company_from
	_company_from = boat_pos
	_full_t = _full_t + delta if boat_speed > 270.0 and way.length() < 60.0 else 0.0
	_company_wait -= delta
	if _full_t < 1.6 or _company_wait > 0.0 or way.length() < 0.5 or _mask == null: return
	var names: Array = VFData.BIOMES.get(_biome, {}).get("fish", []).filter(func(f): return not f in ["Turtle", "Guardian", "Galactic Crab"])
	if names.is_empty(): return
	var f: String = "Dolphin" if "Dolphin" in names else names.pick_random()
	way = way.normalized()
	var side := way.orthogonal() * (1.0 if randf() < 0.5 else -1.0)
	var any := false
	for i in randi_range(1, 3):
		var at := boat_pos + way * (90.0 + 70.0 * i) + side * (150.0 + 46.0 * i)
		var to := at + way * boat_speed * 0.72                 # (it lands still level with the boat)
		if not _open_water(at) or not _open_water(to) or not _open_water((at + to) * 0.5): continue
		_hop(f, at, to, 0.1 * i)
		any = true
	_company_wait = randf_range(1.1, 2.2) if any else 0.4
	if any and not _raced and not talking():
		_raced = true
		say(RACE_LINES.pick_random(), 2.8)

func _hop(fish_name: String, p: Vector2, to: Vector2, delay := 0.0) -> void:
	var t: Texture2D = _tex("fish/%s.png" % VFData.slug(fish_name))
	if t == null: return
	var u: float = float(_scene.get("unit_px", 56.0))
	var big := _bulk(fish_name)
	_leapers.append({"tex": t, "name": fish_name, "from": p, "to": to, "ofs": Vector2.ZERO, "t": -delay, "land": -1.0, "lv": 0, "main": false,
		"dur": 0.62 + 0.14 * big, "h": randf_range(60.0, 90.0) * big, "size": u * 1.5 * big})
	_water_kick(p, 0.5)

## the splash where something leaves the water or falls back in (no sound: this is scenery)
func _water_kick(at: Vector2, power: float) -> void:
	_spray(at, int(12.0 * power) + 3, power)
	_add_ripple(at, 44.0 * power + 12.0, 1.8)
	_flashes.append({"p": at, "t": 0.0, "life": 0.4, "r": 40.0 * power + 8.0})

## water flung into the air
func _spray(at: Vector2, n: int, power: float) -> void:
	for _i in mini(n, 260 - _drops.size()):
		var a := randf_range(-PI * 0.93, -PI * 0.07)
		var sp := randf_range(70.0, 340.0) * power
		_drops.append({"p": at + Vector2(randf_range(-16, 16), randf_range(-5, 5)), "v": Vector2(cos(a) * sp * 0.8, sin(a) * sp),
			"t": randf_range(0.3, 0.7) * (0.75 + 0.25 * power), "r": randf_range(1.5, 4.2) * sqrt(power)})

## where a caught fish lands: at the captain's feet, on the deck
func deck_point() -> Vector2:
	if _fisher_info.is_empty(): return boat.position + boat.pivot_offset
	var local: Vector2 = fisher.position + Vector2(_fisher_info.feet[0], _fisher_info.feet[1]) * fisher.size + Vector2(46, 8)
	return boat.position + boat.pivot_offset + ((local - boat.pivot_offset) * boat.scale).rotated(boat.rotation)

func deck_screen() -> Vector2:
	return to_screen(deck_point())

func _draw_float() -> void:
	var b := _bobber_tex
	if b == null: return
	var sz := b.get_size()
	var h := float(_scene.get("unit_px", 56.0)) * 1.05
	var w := h * sz.x / sz.y
	var afloat := _cast_t < 0.0 and _reel_t < 0.0 and not reeled
	var p := _bobber
	if not afloat:
		over.draw_texture_rect(b, Rect2(p.x - w * 0.5, p.y - h * 0.5, w, h), false)
		return
	# in the water: only what's above the waterline shows, and less of that as it goes under
	p.y += sin(_t * 2.4) * 1.6
	var shown := 0.68 * (1.0 - _dip)
	if shown > 0.02:
		over.draw_set_transform(p, 0.0, Vector2(1.0, 0.42))
		over.draw_circle(Vector2.ZERO, w * 0.42, Color(1, 1, 1, 0.3))
		over.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		over.draw_texture_rect_region(b, Rect2(p.x - w * 0.5, p.y - h * shown, w, h * shown), Rect2(0, 0, sz.x, sz.y * shown))

## the fish in the air, and the water
func _draw_catch() -> void:
	for d in _drops:
		over.draw_circle(d.p, d.r, Color(_drop_col.r, _drop_col.g, _drop_col.b, minf(1.0, d.t * 5.0) * 0.9))
	var font: Font = null
	for f in _leapers:
		if f.t < 0.0 or f.land >= 0.6: continue
		var to: Vector2 = f.to if f.has("to") else deck_point() + f.ofs
		var pos: Vector2
		var ground: Vector2
		var ang := 0.0
		var height := 0.0
		var sc: float = f.size / f.tex.get_width()
		var a := 1.0
		if f.land >= 0.0:                         # on deck: it flops, then it's in the cooler
			ground = to
			var hop: float = absf(sin(f.land * 17.0)) * 15.0 * (1.0 - f.land / 0.6)
			pos = to + Vector2(0, -hop)
			ang = sin(f.land * 17.0) * 0.45
			a = clampf((0.6 - f.land) / 0.18, 0.0, 1.0)
			sc *= 0.82
		else:
			var k: float = f.t / f.dur
			if f.lv == 2: k = 0.5 + 0.5 * signf(2.0 * k - 1.0) * pow(absf(2.0 * k - 1.0), 2.4)    # it hangs in the air at the top
			ground = (f.from as Vector2).lerp(to, k)
			height = 4.0 * f.h * k * (1.0 - k)
			pos = ground + Vector2(0, -height)
			ang = ((to - f.from) + Vector2(0, -4.0 * f.h * (1.0 - 2.0 * k))).angle()
			if f.lv == 2:                         # the star of the show
				var glow := sin(k * PI)
				if _star_tex:
					var r: float = f.size * 1.3
					over.draw_set_transform(pos, _t * 0.9, Vector2.ONE)
					over.draw_texture_rect(_star_tex, Rect2(-r, -r, r * 2.0, r * 2.0), false, Color(1, 0.95, 0.6, 0.75 * glow))
					over.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				if font == null: font = over.get_theme_default_font()
				var fs := 44
				var tw := font.get_string_size(f.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var lp: Vector2 = pos + Vector2(-tw * 0.5, -f.size * 0.75)
				lp.x = clampf(lp.x, view.position.x + 14.0, maxf(view.position.x + 14.0, view.end.x - tw - 14.0))
				over.draw_string_outline(font, lp, f.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, Color(0.1, 0.16, 0.2, glow))
				over.draw_string(font, lp, f.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.95, 0.72, glow))
		over.draw_set_transform(ground, 0.0, Vector2(1.0, 0.42))
		over.draw_circle(Vector2.ZERO, f.size * 0.26 * (1.0 - 0.5 * minf(height / f.h, 1.0)), Color(0, 0.05, 0.1, 0.2 * a))
		over.draw_set_transform(pos, ang, Vector2(sc, sc if cos(ang) >= 0.0 else -sc))
		over.draw_texture(f.tex, -f.tex.get_size() * 0.5, Color(1, 1, 1, a))
	over.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# ----------------------------------------------------------------- sailing
# vf_sail.gd moves boat_pos and sets boat_yaw / boat_lean; the stage draws the
# boat there and keeps the line, bobber and resting spot with it.

## reel the line in before the boat sails off (the bobber zips back to the rod tip)
func reel_in() -> void:
	if not _catch.is_empty(): _burst()
	if reeled or _reel_t >= 0.0 or _cast_t >= 0.0: return
	_reel_from = _bobber
	_reel_t = 0.0
	_add_ripple(_bobber, 24.0, 1.5, 0.0)

func _tick_reel(delta: float) -> void:
	if _cast_t >= 0.0: return
	if _reel_t >= 0.0:
		_reel_t += delta / 0.3
		var k := clampf(_reel_t, 0.0, 1.0)
		_bobber = _reel_from.lerp(_hang_point(), k * k) + Vector2(0, -sin(k * PI) * 40.0)
		if _reel_t >= 1.0:
			_reel_t = -1.0
			reeled = true
	elif reeled:
		_bobber = _hang_point()

func _hang_point() -> Vector2:
	return rod_tip() + Vector2(0, 14)

# ------------------------------------------------------- little things to poke
# (vf_fun.gd decides when, what they're worth and what gets said: here they float, flap and jump)
func say(text: String, secs := 3.4) -> void:
	_say_text = text
	_say_t = secs

## is a line showing over his head? (vf_fun.gd: his mutterings wait their turn)
func talking() -> bool:
	return _say_t > 0.0

## where that line is on the screen (an empty Rect2 when there's none): vf_main keeps its banners clear of it
func say_rect() -> Rect2:
	if not talking() or _say_box.size == Vector2.ZERO: return Rect2()
	var a := to_screen(_say_box.position)
	return Rect2(a, to_screen(_say_box.end) - a)

## a tap on the scene: if it hit something that's there for poking, it reacts -> true (no cast then)
## gulls: false when the tap is on a hot spot (vf_world.gd): there the tap is a cast, whatever is flying over it
func poke(screen: Vector2, gulls := true) -> bool:
	var p := to_scene(screen)
	var main = get_parent()
	while main != null and not ("visitors" in main): main = main.get_parent()
	if main != null and main.visitors != null and main.visitors.tap(p): return true     # another player's boat (vf_visitors.gd)
	if on_resident(screen):
		var spot: Vector2 = _resident.pos
		if boat_pos.distance_to(spot) > FIND_REACH:
			say("Too far. Sail closer!", 2.6)
			return true
		var id: String = _resident.id
		_resident = {}
		_add_ripple(spot, 46.0, 2.0)
		burst("sparkle", spot)
		poked.emit("find:" + id, spot)
		return true
	var u: float = float(_scene.get("unit_px", 56.0))
	var life: Dictionary = manifest.get("life", {})
	var finds: Dictionary = life.get("finds", {})
	var gull: Dictionary = life.get("gull", {})
	var wings := Rect2(float(gull.get("glide", 0)) * float(gull.get("cell", 0)), 2.0 * float(gull.get("cell", 0)), float(gull.get("cell", 0)), float(gull.get("cell", 0)))    # side on, wings out
	for f in _floaters:
		if _tap_box(f.tex, u * 1.35 / float(finds[f.kind]), Rect2(0, 0, finds.cell, finds.cell), f.dir).has_point(p - f.pos):
			_scoop(f)
			return true
	if not _thief.is_empty() and _tap_box(_tex("life/gull.png"), u * 0.68 / float(gull.unit_px), wings, 1.0, 24.0).has_point(p - _thief.pos):     # (it's in a hurry)
		var at: Vector2 = _thief.pos
		_thief = {}
		burst("sparkle", at)
		poked.emit("thief", at)
		return true
	var crab: Dictionary = life.get("crab", {})
	for c in _crabs:
		if _tap_box(c.tex, u * 0.42 / float(crab.unit_px), Rect2(0, 0, crab.cell, crab.cell)).has_point(p - c.pos):
			c.hop = 1.0
			c.wait = 0.0
			c.dir = 1.0 if c.pos.x >= p.x else -1.0
			poked.emit("crab", c.pos)
			return true
	if gulls and night_amount < 0.6:
		for g in _gulls:
			if _tap_box(g.tex, u * 0.62 / float(gull.unit_px), wings).has_point(p - g.pos):
				g.scared = 1.6
				g.ang += randf_range(-0.9, 0.9)
				poked.emit("gull", g.pos)
				return true
	return false

## something floating is yours: you tapped it, or sailed over it
func _scoop(f: Dictionary) -> void:
	_floaters.erase(f)
	_add_ripple(f.pos, 46.0, 2.0)
	burst("splash", f.pos)
	if f.kind == "duck" and _ducklings.size() < DUCKLINGS_MAX: _ducklings.append({"tex": f.tex, "pos": f.pos, "dir": 1.0, "ph": randf() * TAU})
	poked.emit(f.kind, f.pos)

## Rescued ducks swim behind the boat in a line. Back at the shop they're home (vf_fun.gd pays).
func _tick_ducklings(delta: float) -> void:
	if _ducklings.is_empty(): return
	var y := deg_to_rad(boat_yaw)
	var ahead: Vector2 = boat_pos - Vector2(cos(y), -sin(y) * 0.82) * boat_hull(0).r.x * 1.1
	for d in _ducklings:
		var gap: Vector2 = ahead - d.pos
		var far := gap.length() - DUCK_GAP
		if far > 900.0: d.pos = ahead                       # (a new bay: they came along)
		elif far > 0.0:
			d.pos += gap.normalized() * far * (1.0 - exp(-5.0 * delta))
			if absf(gap.x) > 12.0: d.dir = signf(gap.x)
			if far > 6.0 and randf() < delta * 1.2: _add_ripple(d.pos, 20.0, 1.2)
		ahead = d.pos
	var shop := _shop_rect()
	if shop.size.x > 0.0 and boat_pos.distance_to(Vector2(clampf(boat_pos.x, shop.position.x, shop.end.x), shop.end.y)) < DUCK_HOME:
		var n := _ducklings.size()
		var at: Vector2 = _ducklings[0].pos
		_ducklings.clear()
		burst("sparkle", at)
		poked.emit("ducks_home:%d" % n, at)

func _draw_ducklings() -> void:
	if _ducklings.is_empty(): return
	var info: Dictionary = manifest.get("life", {}).get("finds", {})
	if info.is_empty(): return
	var cell := float(info.cell)
	var s: float = float(_scene.get("unit_px", 56.0)) * 0.8 / float(info.duck)
	for d in _ducklings:
		life_layer.draw_set_transform(d.pos + Vector2(0, 8), 0.0, Vector2(1.0, 0.38))
		life_layer.draw_circle(Vector2.ZERO, 24.0, Color(0.02, 0.12, 0.18, 0.16))
		life_layer.draw_set_transform(d.pos + Vector2(0, sin(_t * 5.0 + d.ph) * 2.5), sin(_t * 4.0 + d.ph) * 0.12, Vector2(s * d.dir, s))
		life_layer.draw_texture_rect(d.tex, Rect2(-cell * 0.5, -cell * 0.5, cell, cell), false)

## Where a creature is on screen, around the point it's drawn at (scene px): a tap in here pokes it, a tap beside it still casts. It's
## the picture's own outline (region: its cell on a sheet), a little bigger, and on a touch screen never smaller than a fingertip.
func _tap_box(tex: Texture2D, scale: float, region: Rect2, dir := 1.0, slack := 8.0) -> Rect2:
	var used := _art_box(tex, region)
	var r := Rect2((used.position - region.size * 0.5) * scale, used.size * scale)
	if dir < 0.0: r.position.x = -r.end.x
	r = r.grow(slack)
	var finger: float = TAP_MIN / root.scale.x if get_parent().is_touch() else 0.0
	var more := (Vector2(finger, finger) * 2.0 - r.size).max(Vector2.ZERO) * 0.5
	return r.grow_individual(more.x, more.y, more.x, more.y)

func _art_box(tex: Texture2D, region: Rect2) -> Rect2:
	var key := "%s %s" % [tex.resource_path, region]
	if not _art_boxes.has(key):
		var img := tex.get_image()
		if img.is_compressed(): img.decompress()
		var used := img.get_region(Rect2i(region)).get_used_rect()
		_art_boxes[key] = Rect2(used) if used.size.x > 0 else Rect2(Vector2.ZERO, region.size)
	return _art_boxes[key]

## the horn: everything nearby jumps
func on_honk() -> void:
	for g in _gulls:
		g.scared = 1.6
		g.ang += randf_range(-0.6, 0.6)
	for c in _crabs:
		c.hop = 1.0
		c.wait = 0.0
	for f in _fish:
		if (f.pos as Vector2).distance_to(boat_pos) < 460.0:
			f.target = f.pos + ((f.pos as Vector2) - boat_pos).normalized() * 320.0
			f.speed = 120.0

func spawn_find(kind: String) -> bool:
	if _floaters.size() >= 3 or _mask == null: return false
	var p = _rand_point(func(q): return _open_water(q) and q.y > 400.0 and q.distance_to(boat_pos) > 300.0, 300, view.grow(-60.0).intersection(WORLD))
	if kind == "parcel": p = _resident_spot(false)       # (somewhere no button covers it)
	if p == null: return false
	var heading: Vector2 = (view.get_center() - (p as Vector2)).normalized().rotated(randf_range(-0.7, 0.7))
	_floaters.append({"kind": kind, "tex": _tex("life/%s.png" % kind), "pos": p, "vel": heading * randf_range(8.0, 15.0), "t": 0.0, "ph": randf() * TAU,
		"dir": 1.0 if heading.x >= 0.0 else -1.0, "life": FIND_LIFE})
	if kind == "parcel":                        # (it's for you: it waits)
		_floaters[-1].vel = Vector2.ZERO
		_floaters[-1].life = 900.0
	_add_ripple(p, 40.0, 2.0)
	return true

## One of the biome's finds turns up somewhere worth sailing to (vf_fun.gd picks which and when)
func spawn_resident(id: String) -> void:
	var sits := "air" if id in FIND_AIR else "water"
	var spot = _resident_spot(true) if id in FIND_ASHORE else null
	if spot != null: sits = "sand"
	else: spot = _resident_spot(false)
	if spot == null: return
	_resident = {"id": id, "tex": _tex("life/find_%s.png" % id), "pos": spot, "sits": sits, "t": 0.0, "ph": randf() * TAU,
		"dir": 1.0 if id == "paper_plane" or randf() < 0.5 else -1.0}       # (it has a big F on its wing, the rest can be mirrored)
	if sits == "water": _add_ripple(spot, 40.0, 2.0)

## somewhere away from the shop and (if there's room for that) out of reach of the boat, where the boat can get close, and where
## nothing on screen covers it
func _resident_spot(ashore: bool) -> Variant:
	var edge := FIND_EDGE * root.scale.x
	var hud := _hud_rects(edge)
	var clear := Rect2(global_position, size).grow(-edge)
	var shop := _shop_rect().grow(FIND_SHOP_GAP)
	for far in [FIND_REACH + 150.0, FIND_REACH + 30.0, SCOOP_R + 60.0]:       # (never so close that the boat has it before you've seen it)
		var spot = _rand_point(func(q):
			if not (_on_beach(q) if ashore else _open_water(q)) or shop.has_point(q) or q.distance_to(boat_pos) < far: return false
			var at := to_screen(q)
			return clear.has_point(at) and not hud.any(func(r): return r.has_point(at)) and _boat_gets_near(q), 400, view.intersection(WORLD))
		if spot != null: return spot
	return null

## what's drawn over the stage, in to_screen's units, a little bigger. The catch card counts even while it's hidden: it's back after
## the next catch.
func _hud_rects(grow_by: float) -> Array:
	var m = get_parent()
	var out := []
	for c in m.get_children():
		if c != self: _add_hud(c, out, grow_by)
	out.append(Rect2(m.card.global_position, Vector2(m.card.size.x, maxf(m.card.size.y, CARD_H))).grow(grow_by))
	return out

func _add_hud(n: Node, out: Array, grow_by: float) -> void:
	if n is CanvasItem and not n.visible: return
	if n is Button or n is PanelContainer or n is Label: out.append((n as Control).get_global_rect().grow(grow_by))
	for c in n.get_children(): _add_hud(c, out, grow_by)

func _boat_gets_near(q: Vector2) -> bool:
	var sail = get_parent().sail
	for r in [FIND_REACH * 0.5, FIND_REACH * 0.85]:
		for i in 8:
			if sail._fits(q + Vector2.from_angle(TAU * i / 8.0) * r): return true
	return false

## a tap on the find? (vf_sail.gd: then it isn't a tap on the boat, even right beside the hull)
func on_resident(screen: Vector2) -> bool:
	if _resident.is_empty(): return false
	var finds: Dictionary = manifest.get("life", {}).get("finds", {})
	var s: float = float(_scene.get("unit_px", 56.0)) * 1.35 / float(finds[_resident.id])
	return _tap_box(_resident.tex, s, Rect2(0, 0, finds.cell, finds.cell), _resident.dir, 12.0).has_point(to_scene(screen) - _resident.pos)     # (12: it bobs)

## --fun-test (vf_fun.gd): a tap on each thing you can poke pokes it, a tap just beside it doesn't. Prints TAP lines.
func tap_areas_test() -> void:
	var tree := get_tree()
	var heard := []
	var listen := func(kind, _at): heard.append(kind)
	poked.connect(listen)
	spawn_find("duck")
	spawn_find("bottle")
	spawn_thief()
	spawn_resident(VFData.FINDS[_biome].keys()[0])
	await tree.create_timer(1.0).timeout
	var u: float = float(_scene.get("unit_px", 56.0))
	var life: Dictionary = manifest.get("life", {})
	var finds: Dictionary = life.finds
	var wings := Rect2(float(life.gull.glide) * float(life.gull.cell), 2.0 * float(life.gull.cell), life.gull.cell, life.gull.cell)
	var cell := Rect2(0, 0, finds.cell, finds.cell)
	var targets := []                   # [name, where it is now, its tap box], one at a time with nothing else on top of it
	if not _thief.is_empty():
		_thief.pos = boat_pos + Vector2(0, 260)
		_thief.vel = Vector2.ZERO
		targets.append(["thief", _thief.pos, _tap_box(_tex("life/gull.png"), u * 0.68 / float(life.gull.unit_px), wings, 1.0, 24.0)])
	for f in _floaters: targets.append([f.kind, f.pos, _tap_box(f.tex, u * 1.35 / float(finds[f.kind]), cell, f.dir)])
	if not _resident.is_empty(): targets.append([_resident.id, _resident.pos, _tap_box(_resident.tex, u * 1.35 / float(finds[_resident.id]), cell, _resident.dir, 12.0)])
	var crab_alone := _crabs.filter(func(c): return _gulls.all(func(g): return (g.pos as Vector2).distance_to(c.pos) > 220.0))
	if not crab_alone.is_empty(): targets.append(["crab", crab_alone[0].pos, _tap_box(crab_alone[0].tex, u * 0.42 / float(life.crab.unit_px), Rect2(0, 0, life.crab.cell, life.crab.cell))])
	var gull_alone := _gulls.filter(func(g): return _crabs.all(func(c): return (c.pos as Vector2).distance_to(g.pos) > 220.0))
	if not gull_alone.is_empty(): targets.append(["gull", gull_alone[0].pos, _tap_box(gull_alone[0].tex, u * 0.62 / float(life.gull.unit_px), wings)])
	var fails := 0
	for t in targets:
		var name: String = t[0]
		var box: Rect2 = t[2]
		if name == _resident.get("id", ""): boat_pos = t[1] + Vector2(0, 200)      # (close enough to be found)
		var beside: Vector2 = t[1] + Vector2(box.end.x + 16.0, box.get_center().y)
		heard.clear()
		var hit_beside := poke(to_screen(beside)) and heard.has(_kind_of(name))
		heard.clear()
		var hit_on := poke(to_screen(t[1] + box.get_center())) and heard.has(_kind_of(name))
		print("TAP %s: %dx%d scene px, a tap on it pokes it: %s %s, 16 px past its edge: %s" % [name, box.size.x, box.size.y, hit_on, heard, hit_beside])
		if not hit_on or hit_beside: fails += 1
	poked.disconnect(listen)
	print("TAP %s (%d failures)" % ["PASS" if fails == 0 else "FAILED", fails])

## --hats-test (vf_main.gd): his hat in the side view while fishing, cheering and dozing, while turning on three boats, and all eleven
## hats. Prints HATS lines with where the boat is in the window, for cropping the pictures. Never saves.
func hats_test(m, dir: String) -> void:
	var tree := get_tree()
	VF._apply(VF._defaults.duplicate(true))
	VF.tutorial = 99
	VF.catch_mode = "relax"
	m.sail.set_process(false)                  # (it would swing the boat back to the side view)
	m.card.visible = false
	for boat_name in ["Rowboat", "Cruise Ship", "Sky Cruiser", "Dark Explorer"]:
		VF.boats_owned = VFData.BOAT_ORDER.find(boat_name) + 1
		VF.changed.emit()
		await tree.create_timer(0.8).timeout
		for a in ["reel", "happy", "doze"]:
			await _hats_pose(m, dir, boat_name, a, 0.0)
		for yaw in [-90.0, -45.0, 30.0, 60.0, 90.0]:
			await _hats_pose(m, dir, boat_name, "idle", yaw)
	VF.boats_owned = 1
	VF.changed.emit()
	await tree.create_timer(0.8).timeout
	for h in VFData.HATS:
		VF.hat = h
		await _hats_pose(m, dir, "Rowboat", "idle", 0.0, h)
		await _hats_pose(m, dir, "Rowboat", "idle", 45.0, h)

func _hats_pose(m, dir: String, boat_name: String, anim: String, yaw: float, hat := "") -> void:
	boat_yaw = yaw
	_show_heading()                            # (now, not on the next frame: the file name says which picture it is)
	play_anim(anim)
	var e: Dictionary = _fisher_info.get(anim, {})
	_anim_t = (float(e.loop_range[0]) + 0.5) / _fps(anim) if e.has("loop_range") else _frames(anim) * 0.5 / _fps(anim)
	await get_tree().process_frame
	var view := ("turn%+d" % _turn_frame) if _turn_frame != 0 else "side"
	var file := "hats_%s_%s_%s%s.png" % [VFData.slug(boat_name), anim, view, ("_" + hat) if hat != "" else ""]
	await m._shot(dir + "/" + file)
	var t := get_viewport().get_final_transform()
	var spot := _hat_spot()
	var head: Vector2 = boat.position + boat.pivot_offset + ((spot.get("at", boat.pivot_offset) - boat.pivot_offset) * boat.scale).rotated(boat.rotation)
	print("HATS %s boat at %s, head at %s, %.3f window px per scene px%s" % [file, (t * to_screen(boat_pos)).round(), (t * to_screen(head)).round(),
		root.scale.x * t.get_scale().x, "" if not spot.is_empty() else ", no hat (hidden)"])

func _kind_of(name: String) -> String:
	return "find:" + name if VFData.find_def(name).size() > 0 else name

## An outlaw is close (vf_fun.gd, VF.gerald_soon): their shape swims past the boat, and as it goes by you hear about it.
## look: whose it is (life/<look>.png, plain Gerald's while that one isn't there yet), size: how big next to Gerald (7 units long).
func spawn_gerald(line: String, look := "Gerald", size := 1.0) -> void:
	var t := _tex("life/%s.png" % look.to_lower())
	if t == null: t = _tex("life/gerald.png")
	if t == null: return
	var dir := 1.0 if randf() < 0.5 else -1.0
	var y := clampf(boat_pos.y + (170.0 if boat_pos.y < 760.0 else -170.0) + randf_range(-30.0, 30.0), 620.0, WORLD.end.y - 100.0)    # (below 620 there's water from edge to edge in every biome)
	_big.append({"tex": t, "kind": "gerald", "len": 7.0 * size, "pos": Vector2(view.get_center().x - dir * (view.size.x * 0.5 + 460.0), y), "wait": 0.0,
		"vel": Vector2(dir * 190.0, randf_range(-6.0, 6.0)), "line": line})

func spawn_thief() -> void:
	var left := randf() < 0.5
	_thief = {"pos": Vector2(view.position.x - 120.0 if left else view.end.x + 120.0, view.position.y + randf_range(0.28, 0.6) * view.size.y), "vel": Vector2(205.0 if left else -205.0, randf_range(-18.0, 18.0)),
		"fr": 0.0, "fish": _species.pick_random() if not _species.is_empty() else {}}
	say("Hey! That's my lunch!", 3.0)

func _tick_finds(delta: float) -> void:
	_say_t = maxf(0.0, _say_t - delta)
	for f in _floaters:
		f.t += delta
		f.pos += f.vel * delta
		if randf() < delta * 0.35: _add_ripple(f.pos, 30.0, 1.5, 0.0)
		if (f.pos as Vector2).distance_to(boat_pos) < SCOOP_R and f.t > 0.5: _scoop.call_deferred(f)
	_floaters = _floaters.filter(func(f): return f.t < f.life and _in_water(f.pos, 0.05))
	_tick_ducklings(delta)
	if not _resident.is_empty():
		_resident.t += delta
		if randf() < delta * 0.35 and _resident.sits == "water": _add_ripple(_resident.pos, 30.0, 1.5, 0.0)
		if _resident.t >= VFData.FIND_SECS: _resident = {}
	if not _thief.is_empty():
		_thief.pos += _thief.vel * delta
		_thief.fr += delta * 16.0
		if (_thief.pos.x - view.get_center().x) * signf(_thief.vel.x) > view.size.x * 0.5 + 200.0:
			_thief = {}
			poked.emit("thief_away", Vector2.ZERO)

func _draw_finds() -> void:
	var info: Dictionary = manifest.get("life", {}).get("finds", {})
	if info.is_empty(): return
	_draw_ducklings()
	for f in _floaters:
		_draw_find(f, float(info[f.kind]), float(info.cell), f.life, FIND_SITS.water)
	if not _resident.is_empty():
		_draw_find(_resident, float(info[_resident.id]), float(info.cell), VFData.FIND_SECS, FIND_SITS[_resident.sits])

func _draw_find(f: Dictionary, unit_px: float, cell: float, life: float, sits: Dictionary) -> void:
	var u: float = float(_scene.get("unit_px", 56.0))
	var a := clampf(minf(f.t / 0.8, (life - f.t) / 1.5), 0.0, 1.0)
	var s: float = u * 1.35 / unit_px
	var at: Vector2 = f.pos + Vector2(0.0, sin(f.t * 1.8 + f.ph) * float(sits.bob))
	life_layer.draw_set_transform(f.pos + Vector2(0, sits.shadow), 0.0, Vector2(1.0, 0.38))
	life_layer.draw_circle(Vector2.ZERO, u * 0.72, Color(0.02, 0.12, 0.18, 0.16 * a))
	life_layer.draw_set_transform(at, sin(f.t * 1.1 + f.ph) * float(sits.rock), Vector2(s * f.dir, s))
	life_layer.draw_texture_rect(f.tex, Rect2(-cell * 0.5, -cell * 0.5, cell, cell), false, Color(1, 1, 1, a))
	var g := fmod(f.t + f.ph, 2.6)                      # now and then it catches the light, so you notice
	if g < 0.55 and _star_tex:
		var k := sin(g / 0.55 * PI)
		var st := 52.0 * k
		life_layer.draw_set_transform(at + Vector2(u * 0.4, -u * 0.5), g * 2.0, Vector2.ONE)
		life_layer.draw_texture_rect(_star_tex, Rect2(-st * 0.5, -st * 0.5, st, st), false, Color(1, 1, 0.92, 0.85 * k * a))

## --finds-test (vf_fun.gd): where residents end up in every biome wherever the boat is, real taps from too far and from close by, and
## when they leave. Prints RESIDENT lines. Never saves.
func residents_test(dir: String) -> void:
	var m = get_parent()
	var sail = m.sail
	var tree := get_tree()
	var heard := []
	poked.connect(func(kind, _at): heard.append(kind))
	var fails := 0
	var order: Array = VFData.BIOME_ORDER + VFData.BIOME_ORDER
	for n in order.size():
		var b: String = order[n]
		VF.biome = b
		if n == VFData.BIOME_ORDER.size(): VF.boats_owned = VFData.BOAT_ORDER.find("Cruise Ship") + 1     # the second time round: a big hull, with less room and more in the way
		VF.changed.emit()
		await tree.create_timer(0.5).timeout
		var ids: Array = VFData.FINDS[b].keys()
		var home := boat_pos
		var bad := {"no spot": 0, "on land": 0, "by the shop": 0, "under the HUD": 0, "off screen": 0, "boat can't get near": 0, "already in reach": 0}
		var edge := FIND_EDGE * root.scale.x
		var hud := _hud_rects(0.0)
		for i in 90:
			var from = _rand_point(func(q): return sail._fits(q), 300)
			if from != null: boat_pos = from
			_resident = {}
			spawn_resident(ids[i % ids.size()])
			if _resident.is_empty():
				bad["no spot"] += 1
				continue
			var p: Vector2 = _resident.pos
			var at := to_screen(p)
			if not (_on_beach(p) if _resident.sits == "sand" else _open_water(p)): bad["on land"] += 1
			if _shop_rect().grow(FIND_SHOP_GAP * 0.9).has_point(p): bad["by the shop"] += 1
			if hud.any(func(r): return r.has_point(at)): bad["under the HUD"] += 1
			if not Rect2(global_position, size).grow(-edge * 0.9).has_point(at): bad["off screen"] += 1
			if not _boat_gets_near(p): bad["boat can't get near"] += 1
			if p.distance_to(boat_pos) <= FIND_REACH: bad["already in reach"] += 1
		boat_pos = home
		_resident = {}
		_ripples.clear()
		for k in bad:
			if bad[k] > 0 and k != "already in reach": fails += 1
		print("RESIDENT %s with the %s: 90 spots, %s" % [b, _boat, bad])
		for id in ids:
			spawn_resident(id)
			var spot: Vector2 = _resident.pos
			_say_t = 0.0
			await _test_tap(spot)
			var told: bool = _say_t > 0.0 and _say_text == "Too far. Sail closer!" and not _resident.is_empty()
			if id == ids[0]: await m._shot(dir + "/finds_%s_too_far_%d.png" % [VFData.slug(b), n / VFData.BIOME_ORDER.size()])
			var near = _rand_point(func(q): return q.distance_to(spot) < FIND_REACH - 20.0 and q.distance_to(spot) > 120.0 and sail._fits(q), 2000)
			if near != null: boat_pos = near
			_place_boat()
			heard.clear()
			await _test_tap(spot)
			var found: bool = heard == ["find:" + id] and _resident.is_empty() and not m.overlay.visible
			print("RESIDENT %s %s at %s: tap from %d px away says 'too far': %s; tap from %d px finds it: %s" % [b, id, spot.round(), home.distance_to(spot), told, spot.distance_to(boat_pos), found])
			if not told or not found: fails += 1
			boat_pos = home
			_place_boat()
			await tree.process_frame
		spawn_resident(ids[0])
		_resident.t = VFData.FIND_SECS - 0.1
		await tree.create_timer(0.3).timeout
		if not _resident.is_empty(): fails += 1
		spawn_resident(ids[0])
		VF.biome = VFData.BIOME_ORDER[(VFData.BIOME_ORDER.find(b) + 1) % VFData.BIOME_ORDER.size()]
		VF.changed.emit()
		await tree.process_frame
		if not _resident.is_empty(): fails += 1
	print("RESIDENT %s (%d failures)" % ["PASS" if fails == 0 else "FAILED", fails])

## a real tap, through the HUD and everything else that's on top
func _test_tap(p: Vector2) -> void:
	get_parent()._tap(get_viewport().get_final_transform() * to_screen(p))
	await get_tree().process_frame
	await get_tree().process_frame

## the resting spot for casts when the player hasn't aimed: open water ahead of the boat
## (the authored bobber offset, mirrored when the boat faces left), else the nearest open water. On the screen and off the
## deck if there's such a place: an upright phone sees half as far to the side, so there it's nearer, or in front of the boat.
func update_home() -> void:
	var from := boat_pos
	var v := view.grow(-50.0)
	var o := Vector2(minf(_home_ofs.x, v.end.x - 1.0 - from.x if facing > 0.0 else from.x - v.position.x), _home_ofs.y)
	for fits in [true, false]:
		for base in [from + Vector2(o.x * facing, o.y), from + Vector2(o.x * facing, -o.y), from + Vector2(110.0 * facing, 200.0),
				from + Vector2(-_home_ofs.x * facing, o.y), from + Vector2(-_home_ofs.x * facing, -o.y)]:
			var p := _open_near(base, from)
			if p != Vector2.INF and (not fits or (v.has_point(p) and not _over_hull(p, 60.0))):
				_bobber_home = p
				return

func _open_near(base: Vector2, from: Vector2) -> Vector2:
	if open_water(base) and from.distance_to(base) <= MAX_CAST: return base
	for r in range(40, 280, 40):
		var n := maxi(8, int(TAU * r / 40.0))
		var best := Vector2.INF
		for i in n:
			var q := base + Vector2.from_angle(TAU * i / n) * r
			if from.distance_to(q) <= MAX_CAST and from.distance_to(q) > 200.0 and open_water(q) \
					and (best == Vector2.INF or q.distance_to(from) < best.distance_to(from)):
				best = q
		if best != Vector2.INF: return best
	return Vector2.INF

# ---------------------------------------------------------------- merchant
## The shop's tap area follows the building: a tap on the water beside it still casts.
class ShopHit extends Control:
	var outline := PackedVector2Array()

	func _has_point(p: Vector2) -> bool:
		return Geometry2D.is_point_in_polygon(p, outline) if outline.size() > 2 else Rect2(Vector2.ZERO, size).has_point(p)

func _build_merchant() -> void:
	_merchant_info = manifest.get("merchant", {})
	for k in ["idle", "wave"]:
		_merchant_tex[k] = _tex("merchant/%s.png" % k)
	merchant = TextureRect.new()
	merchant.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	merchant.stretch_mode = TextureRect.STRETCH_SCALE
	merchant.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(merchant)
	root.move_child(merchant, caustics.get_index() + 1)
	merchant_hit = ShopHit.new()
	merchant_hit.mouse_filter = Control.MOUSE_FILTER_STOP
	merchant_hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	merchant_hit.gui_input.connect(_merchant_input)
	merchant_hit.mouse_entered.connect(func(): _hover_merchant(true))
	merchant_hit.mouse_exited.connect(func(): _hover_merchant(false))
	root.add_child(merchant_hit)
	merchant_tag = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#fbf5e8")
	sb.set_corner_radius_all(12)
	sb.set_border_width_all(2)
	sb.border_color = Color("#c9a86a")
	sb.set_content_margin_all(10)
	sb.shadow_size = 6
	sb.shadow_color = Color(0.2, 0.12, 0.05, 0.25)
	merchant_tag.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	var t := Label.new()
	t.text = "Fish shop"
	t.add_theme_font_size_override("font_size", 26)
	t.add_theme_color_override("font_color", Color("#3b2c20"))
	var sub := Label.new()
	sub.text = "Click to shop: rods · bait · boats"
	sub.add_theme_font_size_override("font_size", 16)
	sub.add_theme_color_override("font_color", Color("#8c7660"))
	v.add_child(t)
	v.add_child(sub)
	merchant_order = Label.new()                 # today's order (VF.order_today), under the shop's name
	merchant_order.add_theme_font_size_override("font_size", 16)
	merchant_order.add_theme_color_override("font_color", Color("#0f766e"))
	merchant_order.visible = false
	v.add_child(merchant_order)
	merchant_tag.add_child(v)
	merchant_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	merchant_tag.visible = false
	root.add_child(merchant_tag)

## The shop itself is part of the backdrop (see vf_shop.py); the manifest says where it stands.
func _shop_rect() -> Rect2:
	var r: Array = _scene.get("shop", [])
	if r.size() < 4: return Rect2()
	return Rect2(r[0] * SCENE.x, r[1] * SCENE.y, (r[2] - r[0]) * SCENE.x, (r[3] - r[1]) * SCENE.y)

func _place_merchant() -> void:
	if merchant == null or _merchant_info.is_empty() or not _scene.has("merchant"): return
	var cell: float = _merchant_info.cell
	var k: float = float(_scene.get("merchant_unit_px", _scene.unit_px)) / float(_merchant_info.unit_px)
	merchant.size = Vector2(cell, cell) * k
	var spot := Vector2(_scene.merchant[0], _scene.merchant[1]) * SCENE
	merchant.position = spot - Vector2(_merchant_info.anchor[0], _merchant_info.anchor[1]) * merchant.size
	var shop := _shop_rect()
	merchant_hit.position = shop.position
	merchant_hit.size = shop.size
	(merchant_hit as ShopHit).outline.clear()
	for c in _scene.get("shop_outline", []):
		(merchant_hit as ShopHit).outline.append(Vector2(c[0], c[1]) * SCENE - shop.position)
	merchant_tag.position = Vector2(shop.get_center().x - 150.0, shop.end.y + 8.0)
	_place_smoke()

## smoke from the shop's chimney (no "smoke" point in the manifest where there's no air)
func _place_smoke() -> void:
	if _smoke == null:
		_smoke = _particles("smoke_02", 7, 3.6, Color(1, 1, 1, 0.34), 0.03, 0.06)
		_smoke.material = null
		_smoke.direction = Vector2(0.25, -1.0)
		_smoke.spread = 10.0
		_smoke.gravity = Vector2(5, -10)
		_smoke.initial_velocity_min = 14.0
		_smoke.initial_velocity_max = 20.0
		var c := Curve.new()
		c.add_point(Vector2(0.0, 0.6))
		c.add_point(Vector2(1.0, 1.0))
		_smoke.scale_amount_curve = c
	_smoke.emitting = _scene.has("smoke")
	if _scene.has("smoke"):
		_smoke.position = Vector2(_scene.smoke[0], _scene.smoke[1]) * SCENE

func _tick_merchant(delta: float) -> void:
	if merchant == null or _merchant_info.is_empty(): return
	_merchant_t += delta
	var n := int(_merchant_info.get(_merchant_anim, {}).get("frames", 1))
	var fi := int(_merchant_t * 8.0)
	if _merchant_anim == "wave" and fi >= n * 2:
		_merchant_anim = "idle"
		_merchant_t = 0.0
	elif _merchant_anim == "idle" and _merchant_t > 9.0:
		_merchant_anim = "wave"           # greet the player now and then
		_merchant_t = 0.0
	var tex: Texture2D = _merchant_tex.get(_merchant_anim)
	if tex == null: return
	var cell: float = _merchant_info.cell
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2((fi % n) * cell, 0, cell, cell)
	merchant.texture = at

func _hover_merchant(on: bool) -> void:
	if on:
		var o: Dictionary = VF.order_today()
		merchant_order.visible = not o.is_empty()
		if not o.is_empty():
			merchant_order.text = ("Today's order is filled. Thank you!" if o.paid else "Today's order: %s  (%s/%s)" % [VF.order_text(o), VF.commas(int(o.prog)), VF.commas(int(o.goal))])
	merchant_tag.visible = on
	merchant.modulate = Color(1.08, 1.06, 1.0) if on else Color.WHITE
	if on and _merchant_anim == "idle":
		_merchant_anim = "wave"
		_merchant_t = 0.0

func _merchant_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		merchant_clicked.emit()
		merchant_hit.accept_event()
