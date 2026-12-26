extends RefCounted
## How big it was (vf_main): the ruler on the catch card, the news of a giant, and each fish's page in the Fish Book with your
## longest one, its medal and when it bites best. The rules are in VFData (FISH_CM, GIANT_*) and VF (_measure, sizes).

const GIANT_LINES := ["We're going to need a bigger bucket.", "That's not a fish. That's a neighbour.", "Nobody's going to believe me. Again.",
	"It's sitting in my seat.", "Quick, a picture! Before it takes one of us.", "I'm not saying it's big, but it waved at the shore."]
const TINY_LINES := ["It asked for its mum.", "Is that the fish, or the bait?", "We don't talk about this one.", "I've had bigger crumbs.", "Aw. It thinks it won."]
const BRONZE := Color("#c9803f")
const SILVER := Color("#93a3b0")
const GOLD := Color("#e0a11b")
const RED := Color("#d5604f")

var m                                   # vf_main
var page := ""                          # the fish whose page is open in the Fish Book ("": the last one you measured, or met)
var _last := ""

func _init(main) -> void:
	m = main

func _medal_tex(n: int) -> Texture2D:
	return m.icon_for("ui", "medal_%d" % n) if n > 0 else null

# ================================================================ the catch card
## one line of the card: which fish, how long, and a ruler it slides along. s: VF.cast's res.size
func row(s: Dictionary) -> Control:
	_last = String(s.fish)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	v.add_child(h)
	var num: Label = m.lbl("", 17, _tone(s))
	num.custom_minimum_size.x = 74
	h.add_child(num)
	var says: Label = m.lbl(_verdict(s), 13, _tone(s))
	says.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	says.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(says)
	var got := VFData.size_medal(String(s.fish), int(s.cm))
	if got > VFData.size_medal(String(s.fish), int(s.old)):            # (a better medal than the one you had)
		h.add_child(m.icon(_medal_tex(got), 26))
	var bar := ruler(String(s.fish), 0.0, int(s.old), 26.0)
	v.add_child(bar)
	var loud: bool = s.record or s.kind == "giant"
	var last := [0]
	bar.ready.connect(func():
		var tw := bar.create_tween()
		tw.tween_method(func(k: float):
			var cm := float(s.cm) * k
			num.text = VFData.cm_text(int(round(cm)))
			bar.set_meta("cm", cm)
			bar.queue_redraw()
			if loud and int(k * 9.0) > last[0]:                       # it ticks up, higher and higher
				last[0] = int(k * 9.0)
				AudioManager.play_fun("pop", -21.0, 0.8 + k * 0.9), 0.0, 1.0, 0.85 if loud else 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if loud: tw.tween_callback(func(): AudioManager.play_fun("ding", -10.0, 1.25)))
	return v

func _tone(s: Dictionary) -> Color:
	return m.C_GOLD if s.kind == "giant" else m.C_GOOD if s.record else m.C_MUTED if s.kind != "tiny" else RED

func _verdict(s: Dictionary) -> String:
	if s.kind == "giant": return "A GIANT %s!" % s.fish
	if s.record: return "%s, your longest yet!" % s.fish
	if s.kind == "tiny": return "%s. Tiny." % s.fish
	if int(s.old) == 0: return "%s, your first measured" % s.fish
	return "%s  ·  best %s" % [s.fish, VFData.cm_text(int(s.old))]

## a ruler from a small one of this fish to a giant: where yours is (the "cm" meta), where your longest was, and the medals' marks
func ruler(f: String, cm: float, old: int, height := 30.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(120, height)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_meta("cm", cm)
	c.draw.connect(_draw_ruler.bind(c, f, old))
	return c

## where on the ruler (0..1): the everyday sizes take three quarters of it, giants the rest
static func _at(f: String, cm: float) -> float:
	var r: Array = VFData.FISH_CM[f]
	var lo := float(r[0])
	var hi := float(r[1])
	if cm <= lo: return 0.08 * clampf(cm / lo, 0.0, 1.0)
	if cm <= hi: return lerpf(0.08, 0.74, (cm - lo) / (hi - lo))
	return lerpf(0.74, 0.97, clampf((cm - hi) / (hi * (VFData.GIANT_MAX - 1.0)), 0.0, 1.0))

func _draw_ruler(c: Control, f: String, old: int) -> void:
	var w := c.size.x
	var h := c.size.y
	var cm := float(c.get_meta("cm"))
	var r: Array = VFData.FISH_CM[f]
	var y := h * 0.62
	var th := maxf(6.0, h * 0.24)
	var silver := _at(f, lerpf(r[0], r[1], VFData.SILVER_AT)) * w
	var gold := _at(f, r[1]) * w
	c.draw_style_box(m.sbox(Color(BRONZE, 0.3), 5, 0, Color.TRANSPARENT, 0), Rect2(0, y, w, th))
	c.draw_rect(Rect2(silver, y, gold - silver, th), Color(SILVER, 0.55))
	var end: StyleBoxFlat = m.sbox(Color(GOLD, 0.6), 0, 0, Color.TRANSPARENT, 0)
	end.corner_radius_top_right = 5
	end.corner_radius_bottom_right = 5
	c.draw_style_box(end, Rect2(gold, y, w - gold, th))
	for i in range(1, 24):                    # the ruler's own marks
		var x := w * i / 24.0
		c.draw_line(Vector2(x, y), Vector2(x, y + th * (0.55 if i % 4 == 0 else 0.3)), Color(0.17, 0.23, 0.25, 0.35), 1.0)
	if old > 0:                               # your longest so far: a little flag
		var ox := _at(f, old) * w
		c.draw_line(Vector2(ox, y - th * 0.9), Vector2(ox, y + th), Color(RED, 0.95), 2.0)
		c.draw_colored_polygon(PackedVector2Array([Vector2(ox, y - th * 0.9), Vector2(ox + 8, y - th * 0.55), Vector2(ox, y - th * 0.2)]), RED)
	if cm <= 0.0: return
	var t: Texture2D = m.icon_for("fish", f)
	var x := _at(f, cm) * w
	if t:
		var s := h * 0.95
		c.draw_texture_rect(t, Rect2(clampf(x - s * 0.5, 0.0, w - s), y + th * 0.4 - s * 0.62, s, s), false)

## the fish is on deck: a giant is news, a tiny one gets a word, a record floats up (vf_main._reveal_trip)
func news(res: Dictionary) -> void:
	var s: Dictionary = res.get("size", {})
	if s.is_empty(): return
	var f := String(s.fish)
	if s.kind == "giant":
		m._banner("GIANT %s!" % f, "%s: as long as %s  ·  +%s" % [VFData.cm_text(int(s.cm)), VFData.size_like(int(s.cm)), m.money_str(int(s.pay))], m.icon_for("fish", f), GOLD)
		m.v1.coins_to_wallet(m.stage.deck_screen(), int(s.pay))
		m.stage.say(String(GIANT_LINES.pick_random()), 4.0)
		VFHaptics.buzz("rare")
	elif s.kind == "tiny":
		if not m.stage.talking(): m.stage.say(String(TINY_LINES.pick_random()), 2.8)
	elif s.record:
		m._float_text("New record!  %s" % VFData.cm_text(int(s.cm)), m.stage.deck_screen() + Vector2(0, -96), GOLD.lightened(0.25))

# ================================================================ the Fish Book
## Fish Book -> Fish: one fish's page on top, all of them under it (tap one to turn to its page), then what's in the hold
func book() -> void:
	var f := page if page != "" else _last
	if f == "" or not VFData.FISH.has(f):
		f = VFData.FISH_ORDER[0]
		for k in VFData.FISH_ORDER:
			if VF.discovered.has(k): f = k                      # (the best one you've met)
	_page(f)
	var got := [0, 0, 0, 0]
	for k in VFData.FISH_ORDER: got[VF.medal(k)] += 1
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	var title: Label = m.lbl("Fish collection  %d / %d" % [VF.discovered.size(), VFData.FISH_ORDER.size()], 18)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	for i in [3, 2, 1]:
		if got[i] == 0: continue
		head.add_child(m.icon(_medal_tex(i), 24))
		head.add_child(m.lbl(str(got[i]), 16))
	m.panel_body.add_child(head)
	var here: Array = VF.biting_now()
	var dex: GridContainer = m._grid(10)
	for k in VFData.FISH_ORDER: dex.add_child(_cell(k, k == f, k in here))
	var sky: String = m.world.forecast_text() if m.world else ""
	if sky != "":
		var l: Label = m.lbl(sky + ("  A green dot: biting now." if not here.is_empty() else ""), 13, m.C_MUTED)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		m.panel_body.add_child(l)
	m.collect.book_stamps()

func _cell(f: String, open: bool, biting: bool) -> Button:
	var known: bool = VF.discovered.has(f)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(52, 52)
	var box: StyleBoxFlat = m.sbox(Color(GOLD, 0.22) if open else Color.TRANSPARENT, 12, 2 if open else 0, Color(GOLD, 0.9), 0)
	for st in ["normal", "pressed", "disabled"]: b.add_theme_stylebox_override(st, box)
	b.add_theme_stylebox_override("hover", m.sbox(Color(GOLD, 0.16), 12, 2, Color(GOLD, 0.6), 0))
	b.tooltip_text = f if known else "???"
	var ic: TextureRect = m.icon(m.icon_for("fish", f), 48)
	ic.set_anchors_preset(Control.PRESET_FULL_RECT)
	ic.modulate = Color.WHITE if known else Color(0.1, 0.12, 0.18, 0.55)
	b.add_child(ic)
	if VF.medal(f) > 0: _pin(b, _medal_tex(VF.medal(f)), Vector2(30, 30), 24)
	if VF.is_trending(f): _pin(b, m.ph("fire"), Vector2(34, -2), 18, Color("#ff6a2b"))
	if known and biting:
		var dot := Panel.new()
		dot.add_theme_stylebox_override("panel", m.sbox(Color("#37c46b"), 99, 2, Color.WHITE, 0))
		dot.position = Vector2(2, 2)
		dot.size = Vector2(13, 13)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(dot)
	b.pressed.connect(func():
		page = f
		AudioManager.play_fun("pop", -18.0, 1.2)
		m._render_panel()
		m.panel_scroll.scroll_vertical = 0)
	return b

func _pin(on: Control, t: Texture2D, at: Vector2, px: int, tint := Color.WHITE) -> void:
	var i: TextureRect = m.icon(t, px)
	i.modulate = tint
	i.position = at
	i.size = Vector2(px, px)
	on.add_child(i)

func _page(f: String) -> void:
	var known: bool = VF.discovered.has(f)
	var cm := int(VF.sizes.get(f, 0))
	var up: bool = m.upright()
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", m.skin.card_box() if m.skin.on() else m.sbox(m.C_PANEL2, 12, 0, Color.TRANSPARENT, 12))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	var pic: TextureRect = m.icon(m.icon_for("fish", f), 96 if up else 156)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not known: pic.modulate = Color(0.1, 0.12, 0.18, 0.55)
	h.add_child(pic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	var title: Label = m.lbl(f if known else "???", 24, m.skin.INK)
	title.add_theme_font_override("font", m.skin.bold())
	top.add_child(title)
	if VF.medal(f) > 0: top.add_child(m.icon(_medal_tex(VF.medal(f)), 34))
	if known and VF.is_trending(f): top.add_child(m._trend_tag())
	var homes := PackedStringArray()
	for b in VFData.BIOME_ORDER:
		if f in VFData.BIOMES[b].fish: homes.append(String(VFData.GERALD_PLACES.get(b, b)))
	_line(v, String(VFData.FISH_NOTES[f]) if known else "You haven't met this one yet.", 15, m.skin.INK_SOFT)
	if known:
		if cm > 0:
			_line(v, "Your longest: %s, like %s" % [VFData.cm_text(cm), VFData.size_like(cm)], 16, m.C_TEXT)
			v.add_child(ruler(f, cm, 0, 30.0))
		_line(v, _next_medal(f, cm), 13, m.C_MUTED)
		var likes: String = VFData.likes_text(f)
		if likes != "": _line(v, "Bites best %s%s" % [likes, "  (now!)" if VF.bites_best(f) and f in VFData.BIOMES[VF.biome].fish else ""], 14, m.C_GOOD if VF.bites_best(f) else m.C_TEXT)
	_line(v, "Lives in %s%s" % [", ".join(homes), "  ·  caught %s  ·  sells for %s" % [VF.commas(int(VF.discovered[f])), m.money_str(VF.fish_price(f) * VF.sell_mult())] if known else ""], 13, m.C_MUTED)
	if cm > 0:
		var share: Button = m.btn("Show it off", Color("#7c5cd6"), 14, 120)
		share.icon = m.ph("share-fat")
		share.add_theme_constant_override("icon_max_width", 18)
		share.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		share.pressed.connect(func(): m.share.fish(f, cm))
		v.add_child(share)
	m.panel_body.add_child(p)

func _line(v: Control, text: String, px: int, col: Color) -> void:
	var l: Label = m.lbl(text, px, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)

func _next_medal(f: String, cm: int) -> String:
	var r: Array = VFData.FISH_CM[f]
	match VFData.size_medal(f, cm):
		0: return "Not measured yet: one fish of every cast of yours goes on the ruler."
		1: return "Silver medal from %s." % VFData.cm_text(int(ceil(lerpf(r[0], r[1], VFData.SILVER_AT))))
		2: return "Gold medal: a giant, longer than %s." % VFData.cm_text(int(r[1]))
	return "A giant! There's always a bigger one."

# ================================================================ tests
## godot --path . --resolution 1280x720 -- --capture=DIR --sizes-test : an ordinary catch, a record, a giant and a tiny one on the
## card, a giant in the air, the Fish Book's pages, the share card. Prints SIZES lines. Never saves.
func capture_test(dir: String) -> void:
	VF._apply(VF._defaults.duplicate(true))
	m._veteran("Ocean")
	VF.tutorial = 99
	VF.stats["giants"] = 1
	VF.sizes = {"Squid": 96, "Turtle": 88, "Dolphin": 341, "Pufferfish": 47, "Raw Fish": 21, "Cod": 105}
	VF.changed.emit()
	await m._wait(1.0)
	var all := [["ordinary", "Squid", 71, ""], ["record", "Squid", 118, ""], ["tiny", "Turtle", 22, "tiny"], ["giant", "Turtle", 187, "giant"]]
	for row_ in all:
		var f: String = row_[1]
		var old := int(VF.sizes.get(f, 0))
		var res := {"ok": true, "fish": {f: 2, "Tropical Fish": 9, "Pufferfish": 4}, "count": 15, "xp": 420, "chest": {}, "pet": "", "bait_used": "", "new_species": [], "reel": "", "spot": "",
			"size": {"fish": f, "cm": row_[2], "old": old, "kind": row_[3], "record": row_[3] != "tiny" and row_[2] > old, "pay": VF.pay_find(3.0) if row_[3] == "giant" else 0}}
		if row_[2] > old: VF.sizes[f] = row_[2]
		VF.trip_done.emit(res)
		if row_[0] == "giant":
			await m._wait(1.55)
			await m._shot(dir + "/size_giant_air.png")
			await m._wait(1.6)
		else: await m._wait(2.3)
		print("SIZES %s: card '%s', the captain says '%s'" % [row_[0], _verdict(res.size), m.stage._say_text])
		await m._shot(dir + "/size_%s.png" % row_[0])
		await m._wait(1.2)
	await m._wait(1.5)
	for f in ["Turtle", "Squid", "Shark"]:
		page = f
		m._open_panel("inventory")
		await m._wait(0.6)
		await m._shot(dir + "/book_%s.png" % VFData.slug(f))
	m.panel_scroll.scroll_vertical = 100000
	await m._wait(0.3)
	await m._shot(dir + "/book_end.png")
	m._close_panel()
	m.share.test_dir = dir
	await m.share.fish("Turtle", 187)
	print("SIZES done")
