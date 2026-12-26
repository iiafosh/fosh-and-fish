extends RefCounted
## The story (Menu -> Story): how a man who sold umbrellas became a fisherman, got hooked, and set off through seven waters
## after the thing that ate his lunch. One page for every biome. A page opens by itself the first time you sail somewhere
## new (the first one when the tutorial ends), and every page you have reached can be read again here.
## The pictures are assets/vf/story/<biome>.jpg, made by tools/art/make_story.py from the owner's paintings (docs/STORY.md has
## the prompts for ChatGPT); a page without one shows the biome's own backdrop.
## Which pages have been read is VF.story_seen. Built with vf_main's UI kit (sbox, lbl, btn, icon, ph).
## Funny and kind, like the rest: nobody is hurt, the Leviathan least of all.

const CHAPTERS := [
	{"biome": "River", "where": "the River", "title": "One day off", "lines": [
		"He was not a fisherman. He sold umbrellas in a town where it never rained.",
		"On his one day off he rented a rowboat, a plastic rod and a tin of worms.",
		"He caught one small fish. It looked at him. He looked at it. It was the best day of his life.",
		"Then something as long as the river slid under the boat and ate his lunch.",
		"He should have gone home. He cast again."]},
	{"biome": "Volcanic", "where": "the Volcanic waters", "title": "Just one more", "lines": [
		"\"One more cast,\" he said. That was four thousand casts ago.",
		"He sold the umbrellas. He bought a better rod. He told his mother it was a phase.",
		"When the river felt small, he followed the warm water to a sea that boils.",
		"The fish here come out cooked. He says he is only after the thing that ate his lunch.",
		"He is not only after the thing that ate his lunch."]},
	{"biome": "Ocean", "where": "the Ocean", "title": "It has a name", "lines": [
		"In the harbour every sailor had a story about it, and not one of them had a photo.",
		"They call it the Leviathan. It swims through seven waters, and it has eaten a lunch in each.",
		"The merchant sold him a map: river, fire, sea, sky, stars, the strange seas, the bottom of everything.",
		"\"Nobody has sailed them all,\" said the merchant. \"Mostly because of the sky.\"",
		"He paid in fish. He would have paid in anything."]},
	{"biome": "Sky", "where": "the Sky", "title": "Nobody told the boat", "lines": [
		"Above the sea there is another sea, made of cloud, with islands that forgot to fall.",
		"Nobody had told the boat it couldn't sail up there. So it did.",
		"He caught a fish that was mostly weather, and a cold.",
		"One evening a shadow crossed the clouds from underneath, as long as a town.",
		"It was going up. So was he."]},
	{"biome": "Space", "where": "Space", "title": "A long way from the river", "lines": [
		"From here the river is a thin silver thread. He waves at it now and then.",
		"There is no up in space. The fish don't mind, and the worms float out of the tin looking pleased.",
		"He writes home: \"Still fishing. Send socks.\" The post is slow.",
		"Last night something huge swam past the moon and left a wake in the stars.",
		"He reeled in, and followed."]},
	{"biome": "Alien", "where": "the Alien seas", "title": "They know it here too", "lines": [
		"Two moons, green water, and fish with more eyes than he has hooks.",
		"The locals have a word for the Leviathan. It means \"the one who takes your lunch\".",
		"They have a word for him too. It means \"the one who won't go home\".",
		"He asked them where it sleeps. Every one of them pointed down.",
		"All the way down."]},
	{"biome": "Abyss", "where": "the Abyss", "title": "The bottom of everything", "lines": [
		"No light down here. Only his lamp, his line, and one very large eye.",
		"The Leviathan sleeps on everything it ever took: anchors, hats, a thousand rubber ducks, and a lunchbox with his name on it.",
		"He could have taken the lunchbox and gone home.",
		"He baited the hook instead.",
		"He caught it, of course. Then he let it go. What else would he chase tomorrow?"]},
]

## the things in each painting that answer a tap: [x, y, radius] in the painting's own pixels (PAINT), and what the page
## says about it. Five a page; the counter on the picture says how many have been found.
const PAINT := Vector2(1200, 800)
const SPOTS := {
	"River": [[650, 210, 60, "It looked at him. He looked at it."], [750, 290, 90, "Sandwich, tomato, juice. For now."],
		[735, 530, 85, "Something very big is very interested in that lunch."], [895, 315, 55, "An umbrella, in a town where it never rains."],
		[460, 190, 80, "Best. Day. Ever."]],
	"Volcanic": [[935, 365, 90, "It comes out grilled. Saves time."], [500, 590, 130, "Four thousand casts. And one more."],
		[150, 230, 110, "Too many rods? There's no such thing."], [1010, 140, 110, "It's fine. It does that."],
		[670, 710, 75, "Still watching. Still hungry."]],
	"Ocean": [[870, 90, 130, "Right behind them. Nobody turns around."], [535, 540, 65, "The bottom of everything. Last stop."],
		[290, 240, 110, "Paid in fish? Best deal all week."], [720, 215, 65, "The dolphins saw it."],
		[650, 380, 60, "One fish for one map. Fair."]],
	"Sky": [[940, 245, 120, "That is not a cloud."], [820, 445, 50, "Fishing in a cloud. The bites are rare, and damp."],
		[420, 200, 75, "Achoo."], [650, 580, 160, "Something as long as a town, going up."],
		[160, 110, 90, "Islands that forgot to fall."]],
	"Space": [[950, 120, 140, "It's smiling. That's never good for lunches."], [520, 360, 85, "Weightless worms. Very pleased about it."],
		[1030, 620, 90, "Home: a thin silver thread."], [220, 260, 115, "A fishbowl helmet. Fitting."],
		[970, 380, 45, "Nothing to splash in. The bobber is confused."]],
	"Alien": [[630, 630, 150, "It blinked. You saw that, right?"], [330, 290, 170, "They all point down. Every one of them."],
		[870, 310, 65, "More light. Please. More light."], [1070, 50, 110, "Two moons. Twice the night fishing."],
		[60, 150, 75, "Glowing mushrooms. Don't eat those."]],
	"Abyss": [[900, 60, 75, "His lunchbox. His name is still on it."], [780, 240, 75, "Half asleep. Half curious."],
		[1050, 420, 130, "A thousand rubber ducks. Who counted?"], [760, 410, 90, "Everyone's hats. Everyone's."],
		[360, 485, 55, "The last worm. The best worm."]],
}
## a little life over each painting, soft dots of light: [colour, where they drift, speed min, max, size min, max, how many]
const AIR := {
	"River": [Color(1, 1, 1, 0.5), Vector2(0, -1), 10.0, 24.0, 0.05, 0.1, 12],          # bubbles
	"Volcanic": [Color("#ffb347"), Vector2(0.25, -1), 18.0, 40.0, 0.03, 0.07, 18],      # sparks
	"Ocean": [Color(1, 1, 1, 0.45), Vector2(0, -1), 10.0, 24.0, 0.05, 0.1, 10],         # bubbles
	"Sky": [Color(1, 0.94, 0.96, 0.45), Vector2(1, -0.1), 8.0, 18.0, 0.14, 0.26, 8],    # wisps
	"Space": [Color(1, 1, 0.88, 0.95), Vector2.ZERO, 0.0, 3.0, 0.03, 0.07, 16],         # twinkles
	"Alien": [Color("#7dffb0"), Vector2(0.1, -1), 6.0, 16.0, 0.04, 0.08, 14],           # spores
	"Abyss": [Color("#8fd8ff"), Vector2(0, -1), 8.0, 20.0, 0.04, 0.09, 12],             # bubbles and glows
}

var m                                 # vf_main
var at := "River"                     # the page the panel shows
var auto_in_tests := false            # captures and recordings: no page opens by itself, unless the story's own test asks
var found := {}                       # "River:2" -> true: what has been found in the paintings (this session only)
var _live := {}                       # the page on show: its layer, frame, picture, counter and biome (for taps and tests)
var _bubble: Control = null           # the line a tap brought up (one at a time)


func _init(main) -> void:
	m = main

static func index_of(biome: String) -> int:
	for i in CHAPTERS.size():
		if CHAPTERS[i].biome == biome: return i
	return 0

## the picture of a page: the painted one if it's there, or else the biome's own backdrop
func picture(biome: String) -> Texture2D:
	var s: String = VFData.slug(biome)
	for ext in ["jpg", "webp", "png"]:
		var t: Texture2D = m.tex("story/%s.%s" % [s, ext])
		if t != null: return t
	return m.tex("scenes/%s.png" % s)

## Somewhere new (or the tutorial just ended): its page opens by itself, once, when nothing else is going on. If something is
## (a panel, the mini-game, a Derby run, the phone), the page waits in the Menu with a "new page!" note instead.
func offer(biome: String) -> void:
	if biome in VF.story_seen or not VF.story_open(biome): return
	if (m._capturing() or m._recording()) and not auto_in_tests: return
	var tree: SceneTree = m.get_tree()
	await tree.create_timer(1.4).timeout
	var waited := 0.0
	while m.sail.state != "idle" and waited < 6.0:      # (the boat is still coming in)
		await tree.process_frame
		waited += m.get_process_delta_time()
	await tree.create_timer(0.6).timeout
	if biome in VF.story_seen or VF.biome != biome or VF.tutorial < 99: return
	if m.overlay.visible or m.minigame != null or m.launcher_open() or (m.derby != null and m.derby.running): return
	if m.phone != null and m.phone.visible and not VF.tok_dock: return
	at = biome
	m._open_panel("story")

func _hint(i: int) -> String:
	if i + 1 >= CHAPTERS.size(): return "The end. He is still out there."
	var nxt: Dictionary = CHAPTERS[i + 1]
	if not VF.story_open(nxt.biome): return "The next page is in %s, at level %d." % [nxt.where, VFData.BIOMES[nxt.biome].level]
	return "" if nxt.biome in VF.story_seen else "A new page is waiting."

func _turn(text: String, biome: String) -> Button:
	var b: Button = m.btn(text, m.C_TEAL, 15, 120)
	b.pressed.connect(func():
		AudioManager.play_click()
		at = biome
		m._render_panel()
		m.panel_scroll.scroll_vertical = 0)
	return b

## Menu -> Story: one page at a time, a row of numbers to turn to any page you have reached
func panel() -> void:
	_live = {}
	var new_look: bool = m.skin.on()
	var i := index_of(at)
	var ch: Dictionary = CHAPTERS[i]
	var biome: String = ch.biome
	var open: bool = VF.story_open(biome)
	if open and not biome in VF.story_seen:
		VF.story_read(biome)                      # (no VF.changed from in here: it would build this panel twice)
		m.collect.refresh_badges()
	var ink: Color = m.skin.INK if new_look else m.C_TEXT
	var soft: Color = m.skin.INK_SOFT if new_look else m.C_MUTED
	var pages := HBoxContainer.new()
	pages.alignment = BoxContainer.ALIGNMENT_CENTER
	pages.add_theme_constant_override("separation", 8)
	for k in CHAPTERS.size():
		var b: String = CHAPTERS[k].biome
		var can: bool = VF.story_open(b)
		var d: Button = m.btn(str(k + 1) if can else "", Color(VFData.BIOMES[b].accent).darkened(0.2) if can else Color("#5b6b6d"), 15, 44)
		d.custom_minimum_size = Vector2(56, 46) if k == i else Vector2(44, 38)      # (the page you are on is the big one)
		d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if not can:
			d.icon = m.ph("lock")
			d.expand_icon = true
		d.tooltip_text = "%s: %s" % [b, CHAPTERS[k].title] if can else "%s: level %d" % [b, VFData.BIOMES[b].level]
		d.modulate.a = 1.0 if k == i or (can and not b in VF.story_seen) else 0.6
		d.pressed.connect(func():
			AudioManager.play_click()
			at = b
			m._render_panel()
			m.panel_scroll.scroll_vertical = 0)
		pages.add_child(d)
	var room: Vector2 = m.size                # (the game's own size: a phone held sideways is wide but not tall)
	var stack: bool = room.x < 700.0
	var low: bool = not stack and room.y < 560.0
	# turning the page: a row of its own under the page, or, on a phone held sideways (no room for one), beside the numbers
	var hint: Label = m.lbl(_hint(i) if open else "", 13 if low else 14, m.C_MUTED)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.custom_minimum_size.x = 100
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var back: Button = _turn("Earlier", CHAPTERS[i - 1].biome) if i > 0 else null
	var on: Button = null
	if i + 1 < CHAPTERS.size() and VF.story_open(CHAPTERS[i + 1].biome):
		on = _turn("Next page", CHAPTERS[i + 1].biome)
	elif not low:
		on = m.btn("Keep fishing", m.C_GOOD, 15, 130)
		on.pressed.connect(func(): m._close_panel())
	if low:
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 10)
		var left := HBoxContainer.new()
		var right := HBoxContainer.new()
		right.alignment = BoxContainer.ALIGNMENT_END
		for side in [left, right]:                # (the same width on both sides keeps the numbers in the middle)
			side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			side.custom_minimum_size.x = 150
		if back != null: left.add_child(back)
		if on != null:
			right.add_child(on)
			hint.free()                           # (the button says it)
		else:
			hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			right.add_child(hint)
		for part in [left, pages, right]: top.add_child(part)
		m.panel_body.add_child(top)
	else:
		m.panel_body.add_child(pages)
	# the page: its picture, and the words beside it (under it where there's no room)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", m.skin.card_box() if new_look else m.sbox(m.C_PANEL2, 12, 0, Color.TRANSPARENT, 12))
	var pw: float = clampf(room.x * 0.37, 230.0, 470.0)
	var box: BoxContainer = VBoxContainer.new() if stack else HBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	card.add_child(box)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", m.sbox(Color("#0b2930"), 14, 0, Color.TRANSPARENT, 0))
	frame.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	frame.custom_minimum_size = Vector2(0, minf(room.x * 0.6, 340.0) if m.upright() else 180.0) if stack else Vector2(pw, roundf(pw * 2.0 / 3.0))
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := TextureRect.new()
	pic.texture = picture(biome)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not open: pic.modulate = Color(0.3, 0.34, 0.38)
	frame.add_child(pic)
	if open and _painted(biome): _bring_to_life(frame, pic, biome)
	box.add_child(frame)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.custom_minimum_size.x = 100
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 7)
	col.add_child(m.lbl("PAGE %d OF %d  ·  %s" % [i + 1, CHAPTERS.size(), biome.to_upper()], 13, Color(VFData.BIOMES[biome].accent).darkened(0.4)))
	var title: Label = m.lbl(String(ch.title) if open else "Still ahead", 26, ink)
	if new_look: title.add_theme_font_override("font", m.skin.bold())
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(title)
	var lines: Array = ch.lines if open else ["The story goes on in %s. Reach level %d and sail there to read this page." % [ch.where, VFData.BIOMES[biome].level]]
	var words: Array = [title]
	for ln in lines:
		var p: Label = m.lbl(String(ln), 16, ink if open else soft)
		p.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		p.add_theme_constant_override("line_spacing", -9)       # (a sentence that wraps stays one sentence)
		col.add_child(p)
		words.append(p)
	box.add_child(col)
	m.panel_body.add_child(card)
	_enter(card, words)
	if not low:
		var nav := HBoxContainer.new()
		nav.add_theme_constant_override("separation", 10)
		nav.add_child(hint)
		if back != null: nav.add_child(back)
		nav.add_child(on)
		m.panel_body.add_child(nav)

## turning to a page: the card comes in, and its words one line after another
func _enter(card: Control, words: Array) -> void:
	card.modulate.a = 0.0
	card.create_tween().tween_property(card, "modulate:a", 1.0, 0.22)
	for j in words.size():
		var w: Control = words[j]
		w.modulate.a = 0.0
		w.create_tween().tween_property(w, "modulate:a", 1.0, 0.35).set_delay(0.12 + 0.1 * j)

## the page has its own painting (not the biome's backdrop standing in for one)
func _painted(biome: String) -> bool:
	return SPOTS.has(biome) and picture(biome) != m.tex("scenes/%s.png" % VFData.slug(biome))

## the page comes alive: the painting drifts like a slow camera, a little life floats over it, and things in it answer a tap
func _bring_to_life(frame: PanelContainer, pic: TextureRect, biome: String) -> void:
	var layer := Control.new()                  # over the picture, the same size: taps, ripples, lines (the frame clips them)
	layer.mouse_filter = Control.MOUSE_FILTER_PASS
	layer.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	frame.add_child(layer)
	var air := _air(biome)
	layer.add_child(air)
	var count: Label = m.lbl("", 12, Color.WHITE)
	count.add_theme_constant_override("outline_size", 5)
	count.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(count)
	_live = {"layer": layer, "frame": frame, "pic": pic, "count": count, "biome": biome}
	_count_text()
	layer.resized.connect(func():
		air.position = layer.size * 0.5
		air.emission_rect_extents = layer.size * 0.5
		count.position = Vector2(10, layer.size.y - count.get_combined_minimum_size().y - 6))
	layer.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_tap(e.position))
	# the slow camera: a little closer and back again, while the point it leans to wanders across the picture
	var zoom := pic.create_tween().set_loops()
	zoom.tween_property(pic, "scale", Vector2(1.07, 1.07), 8.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	zoom.tween_property(pic, "scale", Vector2.ONE, 8.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var lean_to := func(t: float): pic.pivot_offset = Vector2(lerpf(0.3, 0.7, t) * pic.size.x, lerpf(0.4, 0.6, t) * pic.size.y)
	var lean := pic.create_tween().set_loops()
	lean.tween_method(lean_to, 0.0, 1.0, 11.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	lean.tween_method(lean_to, 1.0, 0.0, 11.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

## the life floating over a painting: bubbles, sparks, wisps, stars or spores, in the biome's colours (AIR)
func _air(biome: String) -> CPUParticles2D:
	var a: Array = AIR.get(biome, AIR.River)
	var still: bool = a[1] == Vector2.ZERO
	var p := CPUParticles2D.new()
	p.texture = m.tex("fx/glow.png")
	p.local_coords = true                       # (they scroll with the page)
	p.amount = int(a[6])
	p.lifetime = 7.0
	p.preprocess = 7.0                          # (the page opens with them already there)
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(150, 100)
	p.direction = Vector2.UP if still else a[1]
	p.spread = 180.0 if still else 20.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = a[2]
	p.initial_velocity_max = a[3]
	p.scale_amount_min = a[4]
	p.scale_amount_max = a[5]
	p.color = a[0]
	var fade := Gradient.new()                  # (each one fades in, and out again before it goes)
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.25, Color.WHITE)
	fade.add_point(0.75, Color.WHITE)
	p.color_ramp = fade
	return p

## a tap on the picture: a ripple where it landed, and if it found something, a bounce and what the page says about it
func _tap(at: Vector2) -> void:
	if _live.is_empty() or not is_instance_valid(_live.layer): return
	var biome: String = _live.biome
	_ripple(_live.layer, at)
	var p := to_painting(_live.pic, at)
	var spots: Array = SPOTS.get(biome, [])
	for k in spots.size():
		var s: Array = spots[k]
		if p.distance_to(Vector2(s[0], s[1])) > float(s[2]): continue
		var first := not found.has("%s:%d" % [biome, k])
		found["%s:%d" % [biome, k]] = true
		_bounce(_live.frame)
		_say(_live.layer, at, String(s[3]))
		_count_text()
		if first and found_in(biome) == spots.size(): AudioManager.play_success()
		else: AudioManager.play_reel()
		return
	AudioManager.play_click()

## how many things have been found in a painting
func found_in(biome: String) -> int:
	return found.keys().filter(func(k): return String(k).begins_with(biome + ":")).size()

## tests: tap the k-th thing in the painting on show
func tap_spot(k: int) -> void:
	if _live.is_empty() or not is_instance_valid(_live.pic): return
	var s: Array = SPOTS[_live.biome][k]
	_tap(from_painting(_live.pic, Vector2(s[0], s[1])))

## a point on the page (the picture's own coordinates) -> the same point in the painting's own pixels, through the slow
## camera (scale about pivot_offset) and the crop (the picture covers its frame, keeping its shape)
static func to_painting(pic: TextureRect, at: Vector2) -> Vector2:
	var q: Vector2 = pic.pivot_offset + (at - pic.pivot_offset) / pic.scale
	var ts: Vector2 = pic.texture.get_size()
	var k := maxf(pic.size.x / ts.x, pic.size.y / ts.y)
	return (q - (pic.size - ts * k) * 0.5) / k * (PAINT / ts)

## ... and back: where on the page a point of the painting is
static func from_painting(pic: TextureRect, pp: Vector2) -> Vector2:
	var ts: Vector2 = pic.texture.get_size()
	var k := maxf(pic.size.x / ts.x, pic.size.y / ts.y)
	var q: Vector2 = (pic.size - ts * k) * 0.5 + pp * (ts / PAINT) * k
	return pic.pivot_offset + (q - pic.pivot_offset) * pic.scale

func _ripple(layer: Control, at: Vector2) -> void:
	var r := Panel.new()
	r.add_theme_stylebox_override("panel", m.sbox(Color(1, 1, 1, 0.18), 999, 3, Color(1, 1, 1, 0.9), 0))
	r.size = Vector2(28, 28)
	r.pivot_offset = r.size * 0.5
	r.position = at - r.size * 0.5
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(r)
	var t := r.create_tween()
	t.tween_property(r, "scale", Vector2(2.6, 2.6), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(r, "modulate:a", 0.0, 0.5)
	t.tween_callback(r.queue_free)

func _bounce(c: Control) -> void:
	c.pivot_offset = c.size * 0.5
	var t := c.create_tween()
	t.tween_property(c, "scale", Vector2(1.025, 1.025), 0.08).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## what the page says about the thing tapped: a little cream bubble by it, for a few seconds (one at a time)
func _say(layer: Control, at: Vector2, text: String) -> void:
	if _bubble != null and is_instance_valid(_bubble): _bubble.queue_free()
	var b := PanelContainer.new()
	b.add_theme_stylebox_override("panel", m.sbox(Color("#fff6e0"), 12, 2, Color("#c9a66b"), 8, 6))
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l: Label = m.lbl(text, 14, m.skin.INK)
	var room := minf(220.0, layer.size.x - 40.0)
	if l.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > room:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = room
	b.add_child(l)
	b.modulate.a = 0.0
	layer.add_child(b)
	_bubble = b
	await m.get_tree().process_frame               # (its size is known now)
	if not is_instance_valid(b): return
	var s: Vector2 = b.get_combined_minimum_size()
	b.size = s
	var pos := at + Vector2(-s.x * 0.5, -s.y - 18.0)        # above the finger
	if pos.y < 6.0: pos.y = at.y + 22.0                     # (no room above: under it)
	b.position = Vector2(clampf(pos.x, 6.0, maxf(6.0, layer.size.x - s.x - 6.0)), clampf(pos.y, 6.0, maxf(6.0, layer.size.y - s.y - 6.0)))
	b.pivot_offset = s * 0.5
	b.scale = Vector2(0.85, 0.85)
	var t := b.create_tween()
	t.tween_property(b, "modulate:a", 1.0, 0.14)
	t.parallel().tween_property(b, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(2.6)
	t.tween_property(b, "modulate:a", 0.0, 0.3)
	t.tween_callback(b.queue_free)

## the counter on the picture: how many of its things have been found
func _count_text() -> void:
	if _live.is_empty() or not is_instance_valid(_live.count): return
	var n := found_in(_live.biome)
	var of: int = SPOTS[_live.biome].size()
	_live.count.text = "Tap the picture" if n == 0 else ("All %d found!" % of if n >= of else "%d of %d found" % [n, of])

## godot --path . --resolution 1280x720 -- --capture=DIR --story-test [--touch --ui-dp=390] : every page, a page still
## ahead, and the page that opens by itself on arriving somewhere new (once). Never saves.
func capture_test(dir: String) -> void:
	VF._apply(VF._defaults.duplicate(true))
	VF.tutorial = 99
	VF.level = 3000
	VF.changed.emit()
	for ch in CHAPTERS:
		at = ch.biome
		m._open_panel("story")
		await m._wait(1.2)
		await m._shot(dir + "/story_%s.png" % VFData.slug(ch.biome))
	print("STORY read=%s unread=%d painted=%s" % [VF.story_seen, VF.story_unread(),
		CHAPTERS.filter(func(c): return picture(c.biome) != m.tex("scenes/%s.png" % VFData.slug(c.biome))).map(func(c): return c.biome)])
	# the River's page comes alive: a tap on the lunchbox, then on everything in it
	at = "River"
	m._open_panel("story")
	await m._wait(1.2)
	tap_spot(1)
	await m._wait(0.45)
	await m._shot(dir + "/story_tap.png")
	for k in SPOTS.River.size(): tap_spot(k)
	await m._wait(0.3)
	print("STORY taps: found %d of %d, counter '%s'" % [found_in("River"), SPOTS.River.size(), _live.count.text if not _live.is_empty() else "-"])
	m._close_panel()
	# a beginner: the first page is theirs, the rest is still ahead
	VF._apply(VF._defaults.duplicate(true))
	VF.tutorial = 99
	VF.changed.emit()
	print("STORY beginner: unread=%d open=%s" % [VF.story_unread(), VFData.BIOME_ORDER.filter(func(b): return VF.story_open(b))])
	m._open_panel("menu")
	await m._wait(0.5)
	await m._shot(dir + "/story_menu.png")
	at = "Sky"
	m._open_panel("story")
	await m._wait(1.2)
	await m._shot(dir + "/story_ahead.png")
	m._close_panel()
	# arriving: the page opens by itself, and only the first time
	auto_in_tests = true
	VF.level = 60
	VF.select_biome("Volcanic")
	m._apply_biome()
	offer("Volcanic")
	await m._wait(3.2)
	print("STORY arriving: panel='%s' page=%s read=%s" % [m._panel_kind, at, VF.story_seen])
	await m._shot(dir + "/story_arriving.png")
	m._close_panel()
	offer("Volcanic")
	await m._wait(3.2)
	print("STORY arriving again: panel='%s'" % m._panel_kind)
