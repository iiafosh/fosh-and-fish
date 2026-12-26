extends RefCounted
## 1.0 on the main screen (vf_main): the Pearls pill, the event pill (time left, the boss's health) and the
## event glow, event banners, event fish and the shiny celebration; the Store (Packs, Pearls, Pearl Shop,
## Free) and Events (what's on, the Event Shop) panels and the Fish Book's Shiny / Event fish tabs.
## Built with vf_main's UI kit (sbox, lbl, btn, icon, ph, tex, _card, _act, _grid, money_str).
## Game rules live in VF (vf_game.gd "1.0"), purchases in Store, ads in Ads, shiny rolls in Backend.

const C_TEXT := Color("#2b3a40")
const C_MUTED := Color("#6d7c7d")
const C_GOOD := Color("#2c9a73")
const C_GOLD := Color("#c98b1c")
const C_TEAL := Color("#238b9c")
const C_PEARL := Color("#a78bfa")
const C_STAR := Color("#f59e0b")
const HINT_EVERY := 900.0             # seconds between "sign in to catch shiny fish" hints

var m                                 # vf_main
var pearls_btn: Button
var event_pill: PanelContainer
var event_icon: TextureRect
var event_title: Label
var event_sub: Label
var boss_bar: ProgressBar
var glow: ColorRect
var _glow_k := 0.0
var _hint_at := -1.0e9
var _sold_out_told := {}


func _init(main) -> void:
	m = main
	VF.event_started.connect(_on_event_started)
	VF.event_ended.connect(_on_event_ended)
	VF.shiny_ticket.connect(_on_shiny_ticket)
	VF.trip_done.connect(_on_trip)
	Store.changed.connect(func(): _rerender(["store", "shop"]))
	Ads.changed.connect(func(): _rerender(["store", "shop"]))
	Backend.shiny_changed.connect(func(): _rerender(["inventory"]))


func _rerender(kinds: Array) -> void:
	if m.overlay.visible and m._panel_kind in kinds:
		m._render_panel()


# ===================================================================== art
func pearl_tex() -> Texture2D:
	var t: Texture2D = m.tex("ui/pearl.png")
	return t if t else m.ph("drop")

func star_tex() -> Texture2D:
	var t: Texture2D = m.tex("ui/star.png")
	return t if t else m.ph("star")

func shiny_tex(species: String) -> Texture2D:
	var t: Texture2D = m.tex("shiny/%s.png" % VFData.slug(species))
	return t if t else m.icon_for("fish", species)

func event_fish_tex(f: String) -> Texture2D:
	var t: Texture2D = m.tex("event/%s.png" % VFData.slug(f))
	return t if t else m.ph("fish")

func pack_tex(id: String) -> Texture2D:
	var t: Texture2D = m.tex("packs/%s.png" % id)
	return t if t else m.ph("gift")

func rod_tex(r: String) -> Texture2D:
	var t: Texture2D = m.icon_for("rod", r)
	return t if t else m.ph("crown")

## a Pearl Shop / Event Shop / ad item: the game's own art where there is some, else its Phosphor icon
func item_tex(d: Dictionary) -> Texture2D:
	var t: Texture2D = null
	if d.has("rod"): t = rod_tex(d.rod)
	elif d.has("chest"): t = m.icon_for("chest", String(d.chest))
	elif d.has("money_levels") or d.has("money2x"): t = m.icon_for("ui", "money")
	elif d.has("xp_frac"): t = m.icon_for("ui", "xp")
	elif d.has("pearls"): t = pearl_tex()
	elif d.has("lure"): t = shiny_tex("Tropical Fish")
	elif d.has("event"): t = star_tex()
	return t if t else m.ph(String(d.get("icon", "lightning")))


# ===================================================================== HUD
## the Pearls pill next to your money, the event pill under your buffs, the event glow over the water
func build_hud() -> void:
	pearls_btn = m.pill_button("drop", "0", "", false)
	pearls_btn.icon = pearl_tex()
	pearls_btn.add_theme_constant_override("icon_max_width", 18)
	pearls_btn.tooltip_text = "Pearls: spend them in the Shop"
	pearls_btn.pressed.connect(func(): AudioManager.play_click(); m._open_panel("store", "Pearl Shop" if VF.pearls > 0 else "Packs"))
	m.hud_row.add_child(pearls_btn)
	m.hud_row.move_child(pearls_btn, 2)                         # after the level and the money
	event_pill = PanelContainer.new()
	event_pill.add_theme_stylebox_override("panel", m.pill_box(false, 10, 5))
	event_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	event_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	event_pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	event_pill.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: m._open_panel("events"))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	event_icon = m.icon(m.ph("confetti"), 18)
	h.add_child(event_icon)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -3)
	event_title = m.lbl("", 13, Color.WHITE)
	event_sub = m.lbl("", 10, Color(1, 1, 1, 0.75))
	v.add_child(event_title)
	v.add_child(event_sub)
	boss_bar = ProgressBar.new()
	boss_bar.show_percentage = false
	boss_bar.custom_minimum_size = Vector2(150, 6)
	boss_bar.add_theme_stylebox_override("background", m.sbox(Color(1, 1, 1, 0.18), 3, 0, Color.TRANSPARENT, 0))
	boss_bar.add_theme_stylebox_override("fill", m.sbox(Color("#ef4444"), 3, 0, Color.TRANSPARENT, 0))
	v.add_child(boss_bar)
	h.add_child(v)
	event_pill.add_child(h)
	m.hud_col.add_child(event_pill)
	# a soft glow round the screen edges in the event's colour (under the HUD, over the water)
	glow = ColorRect.new()
	glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform vec4 tint : source_color = vec4(1.0, 0.7, 0.2, 1.0);
uniform float strength = 0.0;
void fragment() {
	vec2 uv = UV - 0.5;
	float d = length(uv * vec2(1.5, 1.0));
	float edge = smoothstep(0.42, 0.95, d);
	float pulse = 0.82 + 0.18 * sin(TIME * 2.6);
	COLOR = vec4(tint.rgb, edge * strength * pulse * 0.55);
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	glow.material = mat
	m.add_child(glow)
	m.move_child(glow, m.fx_layer.get_index())
	tick(0.0)


func tick(delta: float) -> void:
	if pearls_btn == null: return
	m.pill_text(pearls_btn, VF.commas(VF.pearls))
	pearls_btn.visible = VF.pearls > 0
	var on: bool = VF.event_active()
	if on:
		var e: Dictionary = VFData.EVENTS[VF.ev_id]
		event_icon.texture = m.ph(e.icon)
		event_icon.modulate = e.color.lightened(0.25)
		event_title.text = "%s  %s" % [e.name, m._clock(VF.event_left())]
		event_sub.text = e.desc
		boss_bar.visible = VF.ev_id == "boss"
		if boss_bar.visible:
			boss_bar.max_value = float(e.boss_hp)
			boss_bar.value = float(VF.ev_boss_hp)
		var sb: StyleBoxFlat = m.pill_box(false, 10, 5)
		sb.bg_color = Color(e.color.darkened(0.45), 0.86)
		sb.border_color = Color(e.color, 0.7)
		sb.set_border_width_all(1)
		event_pill.add_theme_stylebox_override("panel", sb)
		(glow.material as ShaderMaterial).set_shader_parameter("tint", e.color)
	else:
		event_icon.texture = m.ph("confetti")
		event_icon.modulate = Color(1, 1, 1, 0.6)
		event_title.text = "Next event in %s" % m._clock(VF.event_next_in())
		event_sub.text = "Keep fishing: events come every 10 minutes of play"
		boss_bar.visible = false
		event_pill.add_theme_stylebox_override("panel", m.pill_box(false, 10, 5))
	event_sub.visible = on and not m.compact()
	event_pill.visible = on or (VF.level >= 3 and VF.event_next_in() < 60.0)      # (before that it's one more thing to read)
	var fx_id: String = VF.ev_id if on else ""
	if m.stage.event_fx_id != fx_id: m.stage.set_event_fx(fx_id)
	_glow_k = move_toward(_glow_k, 1.0 if on else 0.0, delta * 1.5)
	(glow.material as ShaderMaterial).set_shader_parameter("strength", _glow_k)
	glow.visible = _glow_k > 0.001


# ================================================================== events
func _on_event_started(id: String) -> void:
	var e: Dictionary = VFData.EVENTS[id]
	m._banner(e.name, "%s  ·  %s" % [e.desc, m._clock(float(e.secs))], m.ph(e.icon) if not m.tex("event/%s.png" % id) else m.tex("event/%s.png" % id), e.color)
	AudioManager.play_levelup()
	var c: Vector2 = m.size * 0.5
	m.stage.burst("confetti", m.stage.to_scene(c))
	if id == "boss":
		m._toast("Catch fish to wear the Leviathan down before it swims off!", "warn")


func _on_event_ended(id: String, boss_caught: bool) -> void:
	if id == "boss" and boss_caught:
		var f := "Leviathan"
		m._banner("You caught the Leviathan!", "+%s  ·  +%d Event Stars  ·  a legendary chest" % [m.money_str(VF.event_fish_money(f)), VFData.EVENT_FISH[f].stars],
			event_fish_tex(f), Color("#ef4444"))
		m.stage.burst("confetti", m.stage.to_scene(m.size * 0.5))
		AudioManager.play_levelup()
	else:
		m._toast("%s is over. Next event in %s of play" % [VFData.EVENTS[id].name, m._clock(VFData.EVENT_EVERY)], "quest")


func _on_trip(res: Dictionary) -> void:
	if int(res.get("stars", 0)) > 0:
		m._float_text("+%d ★" % int(res.stars), m.stage.bobber_screen() + Vector2(40, -30), C_STAR)
	var f := String(res.get("event_fish", ""))
	if f != "" and f != "Leviathan":
		m._banner("%s!" % f, "Event fish  ·  +%s  ·  +%d Event Stars" % [m.money_str(int(res.event_money)), VFData.EVENT_FISH[f].stars],
			event_fish_tex(f), VFData.EVENTS[VFData.EVENT_FISH[f].event].color)
		m.stage.burst("sparkle", m.stage._bobber)
	if int(res.get("boss_hp", -1)) > 0:
		m._float_text("Leviathan  %d / %d" % [int(res.boss_hp), VFData.EVENTS.boss.boss_hp], m.stage.bobber_screen() + Vector2(-60, -90), Color("#ef4444"))


# ================================================================= shinies
func _on_shiny_ticket(species: String) -> void:
	if Backend.state != "signed_in":
		var now := Time.get_unix_time_from_system()
		if now - _hint_at > HINT_EVERY and Backend.configured():
			_hint_at = now
			m.stage.burst("sparkle", m.stage._bobber)
			m._toast("A shiny %s glimmered! Sign in (Menu -> Account) to catch shiny fish: only %s of each exist" % [species, VF.commas(VFData.SHINY_SUPPLY)], "unlock")
		return
	var r: Dictionary = await Backend.try_shiny(species)
	if bool(r.get("ok", false)):
		celebrate(species, int(r.serial), int(r.get("left", 0)))
	elif r.get("reason") == "sold_out" and not _sold_out_told.has(species):
		_sold_out_told[species] = true
		m._toast("Every shiny %s has been found: all %s are taken!" % [species, VF.commas(VFData.SHINY_SUPPLY)], "warn")
	elif r.get("reason") == "no_luck":
		m.stage.burst("sparkle", m.stage._bobber)                 # a glint... not this time


## the big moment: a white flash, sparkles, and the numbered shiny
func celebrate(species: String, serial: int, left: int) -> void:
	VFHaptics.buzz("shiny")
	AudioManager.play_bell()
	AudioManager.play_levelup()
	var flash := ColorRect.new()
	flash.color = Color(1, 1, 1, 0.0)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.fx_layer.add_child(flash)
	var ft := flash.create_tween()
	ft.tween_property(flash, "color:a", 0.75, 0.08)
	ft.tween_property(flash, "color:a", 0.0, 0.6)
	ft.tween_callback(flash.queue_free)
	for k in 3:
		m.stage.burst("sparkle" if k != 1 else "magic", m.stage._bobber)
	m.stage.burst("confetti", m.stage.to_scene(m.size * 0.5))
	var p := PanelContainer.new()
	var sb: StyleBoxFlat = m.sbox(Color("#1b1036", 0.94), 22, 3, Color("#ffd75e"), 18, 22)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	h.add_child(m.icon(shiny_tex(species), 96))
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.add_child(m.lbl("SHINY!", 15, Color("#ffd75e")))
	v.add_child(m.lbl("Shiny %s" % species, 30, Color.WHITE))
	v.add_child(m.lbl("No. %04d of %s  ·  %s left in the world" % [serial, VF.commas(VFData.SHINY_SUPPLY), VF.commas(left)], 15, Color(1, 1, 1, 0.85)))
	v.add_child(m.lbl("+%d%% sell price for every shiny species you own" % int(VFData.SHINY_SELL_BONUS * 100), 12, Color("#c4b5fd")))
	var sh: Button = m.btn("Share it", Color("#7c5cd6"), 14, 110)        # (a picture to post: vf_share.gd)
	sh.mouse_filter = Control.MOUSE_FILTER_STOP
	sh.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	sh.pressed.connect(func(): m.share.shiny(species, serial))
	v.add_child(sh)
	h.add_child(v)
	p.add_child(h)
	m.fx_layer.add_child(p)
	await m.get_tree().process_frame
	if not is_instance_valid(p): return
	var vs: Vector2 = m.size
	p.pivot_offset = p.size * 0.5
	p.position = (vs - p.size) * 0.5 - Vector2(0, vs.y * 0.08)
	p.scale = Vector2(0.4, 0.4)
	var tw := p.create_tween()
	tw.tween_property(p, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(6.0)                       # (time to press Share)
	tw.tween_property(p, "modulate:a", 0.0, 0.5)
	tw.tween_callback(p.queue_free)


# ================================================================== panels
## vf_main._card, with a white Phosphor icon tinted so it shows on the light card
func _card(t: Texture2D, title: String, desc: String, right: Control = null, dim := false, size := 64, tint := C_TEAL) -> PanelContainer:
	var c: PanelContainer = m._card(t, title, desc, right, dim, size)
	if t and String(t.resource_path).find("/phosphor/") >= 0:
		for n in c.find_children("*", "TextureRect", true, false):
			n.modulate = tint
			break
	return c


## 900 -> "15 min", 3600 -> "1h", 5400 -> "1h 30 min"
static func dur(secs: float) -> String:
	var mins := int(round(secs / 60.0))
	if mins < 60: return "%d min" % mins
	return ("%dh" % (mins / 60)) + ((" %d min" % (mins % 60)) if mins % 60 else "")


func _note(text: String, color := C_MUTED, size := 13) -> Label:
	var l: Label = m.lbl(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	m.panel_body.add_child(l)
	return l


func _balance_row() -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	for item in [[pearl_tex(), "%s Pearls" % VF.commas(VF.pearls), C_PEARL], [star_tex(), "%s Event Stars" % VF.commas(VF.stars), C_STAR]]:
		var c := HBoxContainer.new()
		c.add_theme_constant_override("separation", 6)
		var ic: TextureRect = m.icon(item[0], 24)
		if item[0] is Texture2D and String(item[0].resource_path).begins_with("res://assets/third_party/phosphor"): ic.modulate = item[2]
		c.add_child(ic)
		c.add_child(m.lbl(item[1], 16, item[2].darkened(0.2)))
		h.add_child(c)
	m.panel_body.add_child(h)


## Menu -> Store
func panel_store(tab: String) -> void:
	_balance_row()
	match Store.mode:
		"test": _note("Test store: purchases are free and nothing is charged (debug build).", Color("#b45309"))
		"none": _note("Packs and Pearls are bought in fosh&fish from Google Play. Sign in there and here with the same account: what you buy comes with your cloud save.")
	if Store.message != "": _note(Store.message, Color("#b45309"))
	match tab:
		"Packs": _store_packs()
		"Pearls": _store_pearls()
		"Pearl Shop": _store_shop()
		"Free": _store_free()


func _buy_button(id: String) -> Control:
	if Store.owns(id):
		return m.lbl("Owned", 16, C_GOOD)
	var can: bool = Store.mode != "none" and Store.busy == ""
	var b: Button = m._act(Store.price(id) if Store.busy != id else "...", Color("#22a06b"), func(): Store.buy(id); return "", can)
	return b


func _store_packs() -> void:
	_note("One-time packs, yours forever. Every pack unlocks the Supporter Rod; their bonuses add up.")
	var g: GridContainer = m._grid(2)
	var tags := {"pack_captain": "Most popular", "pack_legend": "Best value"}
	for id in VFData.PACK_ORDER:
		var d: Dictionary = VFData.PACKS[id]
		var bits := ["Supporter Rod"]
		for r in d.get("rods", []): bits.append(r)
		bits.append("%s Pearls" % VF.commas(int(d.pearls)))
		var pk: Dictionary = d.perks
		if pk.has("money"): bits.append("+%d%% money forever" % int(round(pk.money * 100)))
		if pk.has("xp"): bits.append("+%d%% XP forever" % int(round(pk.xp * 100)))
		if pk.has("worker"): bits.append("Workers last %d%% longer" % int(round(pk.worker * 100)))
		if pk.has("shiny"): bits.append("+%d%% shiny chance" % int(round(pk.shiny * 100)))
		var bmins := 0
		for b in d.get("boost", []): bmins = maxi(bmins, int(b[1]) / 60)
		if bmins > 0: bits.append(("%s of every boost" % dur(bmins * 60.0)) if d.get("boost", []).size() > 1 else ("%s Fish Boost" % dur(bmins * 60.0)))
		var card: PanelContainer = _card(pack_tex(id), d.name + ("   ·  " + tags[id] if tags.has(id) else ""), "\n".join(bits.map(func(x): return "•  " + x)),
			_buy_button(id), false, 72, d.color)
		var sb: StyleBoxFlat = m.sbox(Color("#fffaf0"), 14, 2, d.color.lightened(0.2), 12)
		card.add_theme_stylebox_override("panel", sb)
		m._add_to(g, card)


func _store_pearls() -> void:
	_note("Pearls buy boosts, chests, events, the Shiny Lure and the Pearl Rod in the Pearl Shop.")
	var g: GridContainer = m._grid(2)
	var base := float(VFData.PEARL_PACKS.pearls_100.pearls)
	for id in VFData.PEARL_PACK_ORDER:
		var d: Dictionary = VFData.PEARL_PACKS[id]
		var bonus := ""
		var dollars := float(String(d.price).trim_prefix("$"))
		var per := float(d.pearls) / maxf(0.01, dollars)
		var base_per := base / 0.99
		if per > base_per * 1.04: bonus = "  +%d%% bonus" % int(round((per / base_per - 1.0) * 100.0))
		m._add_to(g, _card(pearl_tex(), "%s Pearls%s" % [VF.commas(int(d.pearls)), bonus], "", _buy_button(id), false, 56, C_PEARL))


func _store_shop() -> void:
	var g: GridContainer = m._grid(2)
	for id in VFData.PEARL_SHOP_ORDER:
		var d: Dictionary = VFData.PEARL_SHOP[id]
		var owned: bool = d.has("rod") and d.rod in VF.owned_rods
		var right: Control
		if owned:
			right = m.lbl("Owned", 15, C_GOOD)
		else:
			var buy := func():
				var r: Dictionary = VF.buy_pearl_item(id)
				if r.has("error"): return r.error
				AudioManager.play_success()
				m._toast("%s!  %s" % [d.name, VF.got_text(r)], "buy")
				m._render_panel()
				return ""
			right = m._act("%s Pearls" % VF.commas(int(d.cost)), C_PEARL.darkened(0.25), buy, VF.pearls >= int(d.cost))
		m._add_to(g, _card(item_tex(d), d.name, _item_desc(d), right, false, 48, C_PEARL.darkened(0.2)))


## what a Pearl Shop / Event Shop / ad item does, in words
func _item_desc(d: Dictionary) -> String:
	var bits := []
	var kinds := []
	var secs := 0.0
	for b in d.get("boost", []):
		kinds.append(String(b[0]).capitalize())
		secs = float(b[1])
	if not kinds.is_empty():
		bits.append("%s boost%s for %s" % [" + ".join(kinds), "s" if kinds.size() > 1 else "", dur(secs)])
	if d.has("money_levels"): bits.append("%s right now" % m.money_str(int(maxf(1000.0, VF.levelup_money(VF.level)) * float(d.money_levels))))
	if d.has("xp_frac"): bits.append("+%s XP (half a level)" % VF.fmt(VF.xp_to_next() * float(d.xp_frac)))
	if d.has("chest"): bits.append("A %s chest. Odds: %s" % [String(d.chest), VFData.chest_odds(String(d.chest))])
	if d.has("event"): bits.append("A random event starts now (each one equally likely)")
	if d.has("lure"): bits.append("Your next %d catches: shiny fish 3x as often. %s" % [int(d.lure), VFData.shiny_odds()])
	if d.has("rod"): bits.append(VFData.RODS[d.rod].desc)
	if d.has("money2x"): bits.append("x2 money from selling for %d minutes" % int(float(d.money2x) / 60.0))
	if d.has("pearls"): bits.append("+%d Pearls" % int(d.pearls))
	if d.has("desc") and bits.is_empty(): bits.append(String(d.desc))
	return "  ·  ".join(bits)


func _store_free() -> void:
	if not Ads.available():
		_note("Free rewards for watching a short ad are in fosh&fish from Google Play.")
		return
	_note("Watch a short ad, get a reward. %d ads a day." % VFData.AD_DAILY_MAX)
	if Ads.mode == "test": _note("Test ads: a pretend 2-second ad (debug build).", Color("#b45309"))
	if Ads.message != "": _note(Ads.message, Color("#b45309"))
	var g: GridContainer = m._grid(2)
	for id in VFData.AD_ORDER:
		var d: Dictionary = VFData.AD_REWARDS[id]
		var left: int = VF.ad_left(id)
		var label := "Watching..." if Ads.watching == id else ("Watch ad" if left > 0 else "Done today")
		var right: Button = m._act(label, Color("#2563eb"), func(): Ads.watch(id); return "", Ads.can_watch(id))
		m._add_to(g, _card(item_tex(d), d.name, "%s\n%d left today" % [d.desc, left], right, left <= 0, 44, Color("#2563eb")))


## Menu -> Events
func panel_events(tab: String) -> void:
	_balance_row()
	if tab == "Event Shop":
		_note("Event Stars come from every catch during an event and from event fish. The shop's things are exclusive.")
		var g: GridContainer = m._grid(2)
		for id in VFData.EVENT_SHOP_ORDER:
			var d: Dictionary = VFData.EVENT_SHOP[id]
			var owned: bool = d.has("rod") and d.rod in VF.owned_rods
			var buy := func():
				var r: Dictionary = VF.buy_event_item(id)
				if r.has("error"): return r.error
				AudioManager.play_success()
				m._toast("%s!  %s" % [d.name, VF.got_text(r)], "buy")
				m._render_panel()
				return ""
			var right: Control = m.lbl("Owned", 15, C_GOOD) if owned else m._act("%s ★" % VF.commas(int(d.cost)), C_STAR.darkened(0.2), buy, VF.stars >= int(d.cost))
			m._add_to(g, _card(item_tex(d), d.name, _item_desc(d), right, false, 48, C_STAR))
		return
	if VF.event_active():
		var e: Dictionary = VFData.EVENTS[VF.ev_id]
		var card: PanelContainer = _card(m.ph(e.icon), "Now: %s  (%s left)" % [e.name, m._clock(VF.event_left())], e.desc, null, false, 48, e.color)
		card.add_theme_stylebox_override("panel", m.sbox(e.color.lightened(0.75), 14, 2, e.color, 12))
		m.panel_body.add_child(card)
	else:
		_note("Next event in %s of fishing. Events come every 10 minutes of play (idle time doesn't count)." % m._clock(VF.event_next_in()), C_TEXT, 15)
	var g2: GridContainer = m._grid(2)
	for id in VFData.EVENT_ORDER:
		var e: Dictionary = VFData.EVENTS[id]
		var f: String = e.fish_id
		var fd: Dictionary = VFData.EVENT_FISH[f]
		var how := "%s (%d%% of catches)" % [f, int(round(fd.chance * 100))] if id != "boss" else "Wear it down with %d catches to land the %s" % [e.boss_hp, f]
		m._add_to(g2, _card(event_fish_tex(f), e.name, "%s\nEvent fish: %s" % [e.desc, how], null, false, 56, e.color))


## Fish Book -> Shiny
func tab_shiny() -> void:
	if Backend.configured() and Backend.shiny_state == "" or (Backend.shiny_state == "ok" and Backend.shiny_board.is_empty()):
		Backend.load_shinies()
	var owned: int = VF.shiny_species_owned()
	_note("Shiny fish are rare sparkling versions. Only %s of each exist in the whole world, numbered. You can own up to %d of each, and every shiny species you own adds +%d%% to your sell price (now +%d%%)."
		% [VF.commas(VFData.SHINY_SUPPLY), VFData.SHINY_MAX_EACH, int(VFData.SHINY_SELL_BONUS * 100), int(VF.shiny_bonus() * 100)], C_TEXT, 14)
	if Backend.state != "signed_in":
		var row := HBoxContainer.new()
		var l: Label = m.lbl("Shiny fish need an account: the server keeps the count fair for everyone.", 14, Color("#7c3aed"))
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(l)
		row.add_child(m._act("Sign in", Color("#6366f1"), func(): m._open_panel("account", "Account"); return ""))
		m.panel_body.add_child(row)
	m.panel_body.add_child(m.lbl("Your shinies  %d / %d species" % [owned, VFData.FISH_ORDER.size()], 18))
	var g: GridContainer = m._grid(5)
	for f in VFData.FISH_ORDER:
		var mine: Array = VF.shinies.get(f, [])
		var box := VBoxContainer.new()
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		var ic: TextureRect = m.icon(shiny_tex(f) if not mine.is_empty() else m.icon_for("fish", f), 56)
		if mine.is_empty(): ic.modulate = Color(0.1, 0.12, 0.18, 0.5)
		box.add_child(ic)
		var name: Label = m.lbl(f, 12, C_TEXT if not mine.is_empty() else C_MUTED)
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(name)
		var serials := ", ".join(mine.map(func(n): return "No. %04d" % int(n)))
		var left := ""
		if Backend.shiny_board.has(f):
			left = "%s left" % VF.commas(int(Backend.shiny_board[f].left))
		var sub: Label = m.lbl(serials if serials != "" else left, 10, Color("#7c3aed") if serials != "" else C_MUTED)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(sub)
		if not mine.is_empty():                       # (a picture of it to post, any time: vf_share.gd)
			var best := int(mine.min())
			var sh: Button = m.btn("Share", Color("#7c5cd6"), 11, 64)
			sh.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			sh.pressed.connect(func(): m.share.shiny(f, best))
			box.add_child(sh)
		var cell := PanelContainer.new()
		cell.add_theme_stylebox_override("panel", m.sbox(Color("#f3efff") if not mine.is_empty() else Color("#efe9dc"), 12, 1 if not mine.is_empty() else 0, Color("#c4b5fd"), 8))
		cell.add_child(box)
		cell.tooltip_text = "Shiny %s\n%s%s" % [f, ("You own " + serials + "\n") if serials != "" else "", left]
		m._add_to(g, cell)
	if not Backend.shiny_feed.is_empty():
		m.panel_body.add_child(m.lbl("Latest finds", 18))
		for row in Backend.shiny_feed.slice(0, 8):
			_note("%s found Shiny %s No. %04d" % [row.get("display_name", "?"), row.get("species", "?"), int(row.get("serial", 0))], C_MUTED, 13)


## Fish Book -> Event fish
func tab_event_fish() -> void:
	_note("Event fish only bite during their event. Each one pays well and gives Event Stars.", C_TEXT, 14)
	var g: GridContainer = m._grid(5)
	for f in VFData.EVENT_FISH_ORDER:
		var n := int(VF.event_fish.get(f, 0))
		var box := VBoxContainer.new()
		var ic: TextureRect = m.icon(event_fish_tex(f), 64)
		if n == 0: ic.modulate = Color(0.1, 0.12, 0.18, 0.5)
		box.add_child(ic)
		var t: Label = m.lbl(f, 13, C_TEXT if n > 0 else C_MUTED)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(t)
		var e: Dictionary = VFData.EVENTS[VFData.EVENT_FISH[f].event]
		var s: Label = m.lbl(("Caught %s" % VF.commas(n)) if n > 0 else e.name, 11, e.color.darkened(0.2) if n > 0 else C_MUTED)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(s)
		var cell := PanelContainer.new()
		cell.add_theme_stylebox_override("panel", m.sbox(Color("#efe9dc"), 12, 0, Color.TRANSPARENT, 8))
		cell.add_child(box)
		m._add_to(g, cell)


# =================================================================== juice
## Small motion that makes the game feel alive: every button squashes while pressed, panels pop open,
## the catch card pops in, and a sale's coins fly into the money counter, which rolls up as they land.

var _roll: Tween


func setup_juice() -> void:
	for b in m.find_children("*", "BaseButton", true, false):
		_squash(b)
	m.get_tree().node_added.connect(_on_node_added)


func _on_node_added(n: Node) -> void:
	if n is BaseButton: _squash(n)


func _squash(b: BaseButton) -> void:
	if b.has_meta("squash"): return
	b.set_meta("squash", true)
	var down := func():
		b.pivot_offset = b.size * 0.5
		b.create_tween().tween_property(b, "scale", Vector2(0.94, 0.94), 0.05)
	var up := func():
		b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	b.button_down.connect(down)
	b.button_up.connect(up)


## only when the panel opens, not on every tab switch
func pop_panel() -> void:
	var p: Control = m.panel_box
	p.pivot_offset = p.size * 0.5
	p.scale = Vector2(0.95, 0.95)
	m.overlay.modulate.a = 0.0
	var tw := p.create_tween().set_parallel(true)
	tw.tween_property(p, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(m.overlay, "modulate:a", 1.0, 0.12)


## the catch card, when it wasn't showing: it grows out of its top-right corner
func pop_card() -> void:
	var c: Control = m.card
	c.pivot_offset = Vector2(c.size.x, 0.0)
	c.scale = Vector2(0.88, 0.88)
	c.create_tween().tween_property(c, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func coins_to_wallet(from: Vector2, earned: int) -> void:
	var pill: Control = m.money_label.get_parent().get_parent()
	var to: Vector2 = pill.get_global_rect().position + Vector2(22.0, pill.size.y * 0.5) - Vector2(14, 14)
	var t: Texture2D = m.tex("ui/coin.png")
	var tint := t == null
	if tint: t = m.ph("coins")
	var n := clampi(2 + int(log(maxf(1.0, float(earned))) / log(10.0)), 4, 10)
	var land := 0.0
	for i in n:
		var c: TextureRect = m.icon(t, 28)
		if tint: c.modulate = Color("#ffcf4a")
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.pivot_offset = Vector2(14, 14)
		c.position = from - Vector2(14, 14)
		c.scale = Vector2(0.2, 0.2)
		m.fx_layer.add_child(c)
		var burst := from - Vector2(14, 14) + Vector2(randf_range(-80.0, 80.0), randf_range(-90.0, -20.0))
		var wait := 0.025 * i
		var fly := 0.38 + 0.03 * i
		var tw := c.create_tween()
		tw.tween_interval(wait)
		tw.tween_property(c, "position", burst, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(c, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "position", to, fly).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(c, "scale", Vector2(0.55, 0.55), fly)
		if i % 3 == 0: tw.tween_callback(AudioManager.play_coin)
		tw.tween_callback(c.queue_free)
		if i == 0: land = wait + 0.2 + fly
	roll_money(float(VF.money - earned), land, 0.25 + 0.03 * n)
	var bump := pill.create_tween()
	bump.tween_interval(land)
	bump.tween_callback(func(): pill.pivot_offset = pill.size * 0.5)
	bump.tween_property(pill, "scale", Vector2(1.12, 1.12), 0.07)
	bump.tween_property(pill, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## The catch goes where it's kept: a few of the fish hop from the deck into the Sell button, each with a pop a little higher than
## the last, and the button counts up. Auto-fish does it quietly.
func fish_to_hold(res: Dictionary) -> void:
	var names: Array = res.get("fish", {}).keys()
	if names.is_empty() or VF.inventory_value() <= 0:      # (nothing caught, or sold while it was still in the air)
		m._refresh_hold()
		return
	names.sort_custom(func(a, b): return VFData.FISH[a].price > VFData.FISH[b].price)
	var quiet: bool = res.get("auto", false)
	var n := clampi(1 + int(log(maxf(1.0, float(res.count))) / log(2.0)), 1, 2 if quiet else 6)
	var from: Vector2 = m.stage.deck_screen()
	var b: Button = m.sell_btn
	if not b.visible:                                      # the hold was empty: the button comes in with the first fish
		m.show_hold(1, 1)
		b.modulate.a = 0.0
		var show := b.create_tween()
		show.tween_interval(0.52)
		show.tween_property(b, "modulate:a", 1.0, 0.08)
	var to: Vector2 = b.get_global_rect().get_center()
	for i in n:
		var c: TextureRect = m.icon(m.icon_for("fish", names[i % names.size()]), 38)
		c.pivot_offset = Vector2(19, 19)
		c.position = from - Vector2(19, 19)
		c.scale = Vector2(0.4, 0.4)
		m.fx_layer.add_child(c)
		var up := from + Vector2(randf_range(-46.0, 46.0), randf_range(-86.0, -40.0)) - Vector2(19, 19)
		var tw := c.create_tween()
		tw.tween_interval(0.055 * i)
		tw.tween_property(c, "position", up, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(c, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "position", to - Vector2(19, 19), 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(c, "scale", Vector2(0.5, 0.5), 0.34)
		tw.tween_callback(func():
			c.queue_free()
			b.pivot_offset = b.size * 0.5
			b.scale = Vector2(1.07, 1.07)
			b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.16)
			if not quiet: AudioManager.play_fun("pop", -19.0, 0.85 + 0.13 * i))
	if _hold_roll: _hold_roll.kill()
	var was: Array = m.hold_shown.duplicate()
	_hold_roll = m.create_tween()
	_hold_roll.tween_interval(0.5)
	_hold_roll.tween_method(func(k: float):
		var have := 0
		for f in VF.inventory: have += int(VF.inventory[f])
		m.show_hold(int(lerpf(was[0], have, k)), maxi(1, int(lerpf(was[1], VF.inventory_value(), k)))), 0.0, 1.0, 0.12 + 0.055 * n)
	_hold_roll.tween_callback(func():
		_hold_roll = null
		m._refresh_hold())

var _hold_roll: Tween

func hold_rolling() -> bool:
	return _hold_roll != null and _hold_roll.is_valid()

func stop_hold() -> void:
	if _hold_roll: _hold_roll.kill()
	_hold_roll = null
	m._hold_waits = 0


func money_rolling() -> bool:
	return _roll != null and _roll.is_valid() and _roll.is_running()


## the money counter counts up from `from` to what you have now
func roll_money(from: float, delay: float, secs: float) -> void:
	if _roll: _roll.kill()
	m.money_label.text = m.money_str(from)
	_roll = m.create_tween()
	_roll.tween_interval(delay)
	_roll.tween_method(func(x: float): m.money_label.text = m.money_str(x), from, float(VF.money), secs).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_roll.tween_callback(func(): m.money_label.text = m.money_str(VF.money))


# ============================================================== capture test
## godot --path . -- --capture=DIR --v1-test : events, an event fish, the boss, a shiny celebration, a test
## purchase, the Pearl Shop, an ad reward, and every 1.0 panel, as screenshots in DIR (never saves).
func capture_test(dir: String) -> void:
	VF._apply(VF._defaults.duplicate(true))
	m._veteran("Ocean")
	VF.tutorial = 99
	VF.changed.emit()
	m._coach_show()
	await m._wait(0.8)
	VF.start_event("golden_hour")
	await m._wait(1.6)
	await m._shot(dir + "/v1_event_start.png")
	VF.rng.seed = 4
	for i in 6:
		VF._last_cast_ms = -100000
		m._do_cast()
		await m._wait(1.0)
		if VF.event_fish.size() > 0: break
	await m._wait(0.8)
	await m._shot(dir + "/v1_event_catch.png")
	VF._ev_end(false)
	VF.start_event("boss")
	VF.ev_boss_hp = 3
	for i in 3:
		VF._last_cast_ms = -100000
		m._do_cast()
		await m._wait(1.0)
	await m._wait(0.8)
	await m._shot(dir + "/v1_boss.png")
	celebrate("Rainbow Fish", 42, 2958)
	await m._wait(0.7)
	await m._shot(dir + "/v1_shiny.png")
	await m._wait(4.0)
	Store.buy("pack_captain")
	VF.add_shiny("Rainbow Fish", 42)
	VF.add_shiny("Cod", 1207)
	VF.stars = 260
	VF.event_fish = {"Golden Koi": 3, "Meteor Fish": 1, "Leviathan": 1}
	for t in ["Packs", "Pearls", "Pearl Shop", "Free"]:
		m._open_panel("store", t)
		await m._wait(0.4)
		await m._shot(dir + "/v1_store_%s.png" % t.to_lower().replace(" ", "_"))
	if Ads.available():
		Ads.watch("ad_money2x")
		await m._wait(0.3)
		await m._shot(dir + "/v1_ad_watching.png")
		await m._wait(2.8)
	for t in ["Events", "Event Shop"]:
		m._open_panel("events", t)
		await m._wait(0.4)
		await m._shot(dir + "/v1_events_%s.png" % t.to_lower().replace(" ", "_"))
	for t in ["Shiny", "Event fish"]:
		m._open_panel("inventory", t)
		await m._wait(0.4)
		await m._shot(dir + "/v1_book_%s.png" % t.to_lower().replace(" ", "_"))
	m._open_panel("shop", "Rods")
	await m._wait(0.3)
	m.panel_scroll.scroll_vertical = 100000
	await m._wait(0.3)
	await m._shot(dir + "/v1_shop_rods.png")
	m._open_panel("menu")
	await m._wait(0.3)
	await m._shot(dir + "/v1_menu.png")
	m._close_panel()
	await m._wait(0.3)
	await m._shot(dir + "/v1_hud.png")
	for id in VFData.EVENT_ORDER:
		VF._ev_end(true)
		VF.start_event(id)
		await m._wait(1.2)
		await m._shot(dir + "/v1_fx_%s.png" % id)
	VF._ev_end(true)
	var before: int = VF.money
	m._do_sell()
	await m._wait(0.3)
	await m._shot(dir + "/v1_sell_coins.png")
	await m._wait(1.2)
	await m._shot(dir + "/v1_sell_landed.png")
	print("V1 sold=%s shown='%s' now='%s'" % [VF.money > before, m.money_label.text, m.money_str(VF.money)])
	print("V1 pearls=%d packs=%s stars=%d money2x=%.0f rods=%s" % [VF.pearls, VF.packs, VF.stars, VF.money2x_left(), VF.owned_rods])


## godot --path . --fullscreen -- --capture=DIR --play-shots (on a 1920x1080 screen): the Google Play screenshots
## (tools/art/make_play_kit.py runs it). Never saves.
func play_shots(dir: String) -> void:
	VF._apply(VF._defaults.duplicate(true))
	VF.tutorial = 99
	VF.player_name = "Fisher"
	m._veteran("Ocean")
	m._coach_show()
	for f in ["Rainbow Fish", "Cod", "Tropical Fish", "Space Fish", "Shark", "Pufferfish", "Turtle", "Galactic Crab"]:
		VF.add_shiny(f, 37 + f.length() * 97)
	VF.stars = 180
	VF.pearls = 650
	VF.event_fish = {"Golden Koi": 4, "Frenzy Piranha": 2, "Meteor Fish": 1, "Treasure Crab": 3}
	VF.changed.emit()
	var got := []
	var on_trip := func(res: Dictionary):
		if String(res.get("event_fish", "")) != "": got.append(res.event_fish)
	VF.trip_done.connect(on_trip)
	for l in m.find_children("*", "Label", true, false):
		if l.text.begins_with("fosh&fish "): l.visible = false          # the version label (these are store art)
	await m._wait(1.0)
	# 1. an event on, an event fish on the line
	VF.start_event("golden_hour")
	await m._wait(3.2)                                   # (the event's banner goes by first)
	VF.rng.seed = 4
	for i in 12:
		VF._last_cast_ms = -100000
		m._do_cast()
		await m._wait(1.1)
		if not got.is_empty(): break
	await m._wait(0.5)
	await m._shot(dir + "/1_event_fish.png")
	VF._ev_end(true)
	# 2. a shiny
	await m._wait(3.0)
	celebrate("Rainbow Fish", 42, 2958)
	await m._wait(0.9)
	await m._shot(dir + "/2_shiny.png")
	await m._wait(6.5)
	# 3. fishing with friends (vf_party.gd): two friends' boats with purple tags, and a player passing by (vf_visitors.gd)
	m._veteran("River")
	await m._wait(2.0)
	var p = m.party
	p.code = "FOSH42"
	p.state = "live"
	for f in [["mia", "Mia", 212, 2, 9, Vector2(560, 650)], ["leo", "Leo", 87, 0, 5, Vector2(1380, 700)]]:
		p.friends[f[0]] = {"name": f[1], "level": f[2], "prestige": f[3], "boats": f[4], "hat": "straw", "biome": "River",
			"pos": f[5], "shown": Vector2.INF, "said": 0.0, "seen": 1e12, "msgs": []}
	m.visitors._arrive({"display_name": "Captain Kipper", "level": 412, "prestige": 3, "boats": 12, "hat": "pirate", "biome": "River"})
	for v in m.visitors.boats: v.t = 2.0
	await m._wait(2.5)
	m._toast("Mia caught a Rainbow Fish!", "quest")
	await m._wait(0.6)
	await m._shot(dir + "/3_friends.png")
	for id in p.friends.keys(): p._unshow(p.friends[id])
	p.friends.clear()
	p.code = ""
	p.state = ""
	m.visitors.clear()
	# 4. the Fishing Derby: a round on the clock
	m.derby.start()
	for i in 3000:
		await m.get_tree().process_frame
		if m.minigame != null and is_instance_valid(m.minigame):
			if m.minigame.auto == "": m.minigame.auto = "win"
			if m.minigame.phase == "play" and m.derby.rounds >= 3 and m.derby.score > 0: break
	await m._wait(1.2)                                   # (past the round's "FISH!")
	await m._shot(dir + "/4_derby.png")
	m.derby._end()
	await m._wait(1.0)
	m._close_panel()
	# 5. the boss, somewhere dramatic
	m._veteran("Volcanic")
	await m._wait(1.0)
	VF.start_event("boss")
	await m._wait(3.2)
	VF.ev_boss_hp = 17
	for i in 2:
		VF._last_cast_ms = -100000
		m._do_cast()
		await m._wait(1.2)
	await m._shot(dir + "/5_boss.png")
	VF._ev_end(true)
	# 6. a meteor shower in space
	m._veteran("Space")
	await m._wait(3.0)
	VF.start_event("meteor_shower")
	await m._wait(3.2)
	VF._last_cast_ms = -100000
	m._do_cast()
	await m._wait(1.3)
	await m._shot(dir + "/6_meteor_shower.png")
	VF._ev_end(true)
	m._veteran("Ocean")
	await m._wait(3.0)
	# 7. the shiny collection, as a signed-in player sees it (captures never talk to a server)
	var bs: String = Backend.state
	Backend.state = "signed_in"
	m._open_panel("inventory", "Shiny")
	await m._wait(0.6)
	await m._shot(dir + "/7_shiny_book.png")
	Backend.state = bs
	# 8. the Store as it looks in the Google Play build (no test-mode notes)
	var was: String = Store.mode
	Store.mode = "play"
	Store.online = true
	Store.message = ""
	m._open_panel("store", "Packs")
	await m._wait(0.6)
	await m._shot(dir + "/8_store.png")
	Store.mode = was
	m._close_panel()
	VF.trip_done.disconnect(on_trip)
	print("PLAY SHOTS done (event fish: %s)" % [got])


## godot --path . --fullscreen --write-movie WORK/reel.avi --fixed-fps 30 -- --reel10 > WORK/reel_log.txt
## The 1.0 footage for the marketing videos and ads (tools/video/edit10.py): every 1.0 moment, with the
## same MARK lines as the other reels. Never saves; plays on the test account file (Backend.RECORDING_FLAGS).
## godot --path . --fullscreen --write-movie WORK/reel.avi --fixed-fps 30 -- --reel11 > WORK/reel_log.txt
## Footage of today's game for the music trailer and ads (tools/video/edit11.py): the bay at golden hour, a new species
## (the captain dances), friends' boats sailing in, Reel it in!, a Derby round, a shiny, three biomes at dusk and night,
## the Derby Cup. MARK lines as in reel10. The HUD is hidden in the scenery shots (cleaner, more like a film; the
## trailer brings its own music). Never saves; plays on the test account file (Backend.RECORDING_FLAGS).
func reel11() -> void:
	VF.autosave = false
	AudioManager.music_on = false
	AudioManager.sfx_on = true
	AudioManager.apply_settings()
	VF.player_name = "Fisher"
	for f in ["Rainbow Fish", "Cod", "Tropical Fish", "Pufferfish", "Turtle"]:
		VF.add_shiny(f, 37 + f.length() * 97)
	for l in m.find_children("*", "Label", true, false):
		if l.text.begins_with("fosh&fish "): l.visible = false          # the version label
	# the HUD round the edges stays hidden in every frame (the game shows parts of it again after a catch and fades it on
	# its own, so it's hidden again just before each frame is drawn); the mini-game card, the Derby clock, panels and
	# toasts aren't part of it
	var enforce := func():
		var nodes: Array = [m.card, m.sell_btn, m.fish_btn, m.side_pills, m.top_right, m.hud_col, m.gear_box, m._coach]
		for s in m.sail._signs.values(): nodes.append(s)
		for n in nodes:
			if n != null and is_instance_valid(n): n.visible = false
	RenderingServer.frame_pre_draw.connect(enforce)
	var hud_on := func(_on: bool): pass
	var go := func(biome: String, day: float):
		m._veteran(biome)
		VF.tutorial = 99
		VF.catch_mode = "relax"
		m._close_panel()
		m._apply_biome()
		m._coach_show()
		m.stage.set_time_of_day(day)
		VF.changed.emit()
	go.call("River", 0.54)
	hud_on.call(false)
	await m._wait(2.0)
	# 1. the bay, a cast, a new species hanging in the air with its name (and the captain dances)
	m._mark("bay")
	await m._wait(2.6)
	var fishes: Array = VFData.BIOMES["River"].fish
	m._mark("cast")
	m.stage.cast(func():
		m.stage._last_big_show = -100.0
		m.stage.show_catch({"fish": {fishes.back(): 1}, "count": 1, "chest": {}, "new_species": [fishes.back()]}))
	await m._wait(1.2)
	m._mark("catch")
	await m._wait(4.2)
	# 2. friends' boats sail into the bay (vf_party.gd), and one passer-by (vf_visitors.gd)
	var p = m.party
	p.code = "FOSH42"
	p.state = "live"
	for f in [["mia", "Mia", 212, 2, 9, Vector2(1640, 820)], ["leo", "Leo", 87, 0, 5, Vector2(1700, 600)]]:
		p.friends[f[0]] = {"name": f[1], "level": f[2], "prestige": f[3], "boats": f[4], "hat": "straw", "biome": "River",
			"pos": f[5], "shown": Vector2.INF, "said": 0.0, "seen": 1e12, "msgs": []}
	await m._wait(0.6)
	m._mark("friends")
	p.friends.mia.pos = Vector2(1180, 760)
	p.friends.leo.pos = Vector2(1380, 560)
	await m._wait(2.2)
	m._toast("Mia caught a Rainbow Fish!", "quest")
	await m._wait(1.6)
	m._mark("friends_wave")
	p.friends.leo.said = 3.0
	m._toast("Leo waves at you!", "quest")
	await m._wait(2.6)
	for id in p.friends.keys(): p._unshow(p.friends[id])
	p.friends.clear()
	p.code = ""
	p.state = ""
	# 3. Reel it in!, a normal round with a funny fish
	VF.catch_mode = "reel"
	VF._last_cast_ms = -100000
	m._do_cast()
	for i in 900:
		await m.get_tree().process_frame
		if m.minigame != null and is_instance_valid(m.minigame):
			if m.minigame.auto == "": m.minigame.auto = "win"
			if m.minigame.phase == "play": break
	m._mark("reel")
	for i in 900:
		await m.get_tree().process_frame
		if m.minigame == null or not is_instance_valid(m.minigame): break
	m._mark("reel_won")
	await m._wait(2.4)
	VF.catch_mode = "relax"
	# 4. the Fishing Derby: rounds on the clock, then the score
	m.derby.start()
	for i in 3000:
		await m.get_tree().process_frame
		if m.minigame != null and is_instance_valid(m.minigame):
			if m.minigame.auto == "": m.minigame.auto = "win"
			if m.minigame.phase == "play" and m.derby.rounds >= 3 and m.derby.score > 0: break
	m._mark("derby")
	await m._wait(3.0)
	m.derby._end()
	await m._wait(0.8)
	m._mark("derby_result")
	await m._wait(2.4)
	m._close_panel()
	# 5. a shiny
	await m._wait(0.6)
	m._mark("shiny")
	celebrate("Pufferfish", 42, 2958)
	await m._wait(4.6)
	# 6. other worlds: the Sky at sunset, the Volcanic at night, Space
	go.call("Sky", 0.565)
	hud_on.call(false)
	await m._wait(1.6)
	m._mark("sky")
	await m._wait(3.0)
	go.call("Volcanic", 0.78)
	hud_on.call(false)
	await m._wait(1.6)
	m._mark("volcanic")
	await m._wait(3.0)
	go.call("Space", 0.4)
	hud_on.call(false)
	await m._wait(1.6)
	m._mark("space")
	await m._wait(3.0)
	# 7. the Derby Cup on his head, back home
	go.call("River", 0.5)
	VF.hat = "derby_cup"
	VF.changed.emit()
	hud_on.call(false)
	await m._wait(1.6)
	m._mark("cup")
	await m._wait(3.2)
	RenderingServer.frame_pre_draw.disconnect(enforce)
	print("REEL11 done")
	m.get_tree().quit()


func reel10() -> void:
	VF.autosave = false
	AudioManager.music_on = true
	AudioManager.sfx_on = true
	AudioManager.apply_settings()
	VF.sail_hint = true
	m._veteran("Ocean")
	VF.sail_hint = true
	VF.tutorial = 99
	VF.player_name = "Fisher"
	for f in ["Rainbow Fish", "Cod", "Tropical Fish", "Space Fish", "Shark", "Pufferfish", "Turtle", "Galactic Crab"]:
		VF.add_shiny(f, 37 + f.length() * 97)
	VF.stars = 420
	VF.pearls = 650
	VF.event_fish = {"Golden Koi": 4, "Frenzy Piranha": 2, "Meteor Fish": 1, "Treasure Crab": 3}
	VF.changed.emit()
	m._coach_show()
	for l in m.find_children("*", "Label", true, false):
		if l.text.begins_with("fosh&fish "): l.visible = false          # the version label
	var got := []
	var on_trip := func(res: Dictionary):
		if String(res.get("event_fish", "")) != "": got.append(res.event_fish)
	VF.trip_done.connect(on_trip)
	await m._wait(1.2)
	# calm opening
	for i in 2:
		await m._wait(0.3)
		m._mark("hero")
		m._cast_tap()
		await m._wait(1.8)
	# Golden Hour, until a Golden Koi bites
	m._mark("golden_start")
	VF.start_event("golden_hour")
	await m._wait(2.8)
	VF.rng.seed = 4
	for i in 16:
		m._mark("golden_cast")
		m._cast_tap()
		await m._wait(1.3)
		if not got.is_empty():
			m._mark("koi")
			break
	await m._wait(2.2)
	# sell: the coins fly into the money
	m._mark("sell")
	m._do_sell()
	await m._wait(2.2)
	VF._ev_end(true)
	await m._wait(2.0)
	# a shiny
	m._mark("shiny")
	celebrate("Rainbow Fish", 42, 2958)
	await m._wait(4.8)
	# Fish Frenzy
	m._mark("frenzy_start")
	VF.start_event("frenzy")
	await m._wait(2.8)
	for i in 4:
		m._mark("frenzy_cast")
		m._cast_tap()
		await m._wait(1.0)
	VF._ev_end(true)
	await m._wait(1.0)
	# Treasure Tide
	m._mark("treasure_start")
	VF.start_event("treasure_tide")
	await m._wait(2.8)
	for i in 3:
		m._mark("treasure_cast")
		m._cast_tap()
		await m._wait(1.5)
	VF._ev_end(true)
	# Meteor Shower, in space
	m._veteran("Space")
	await m._wait(2.5)
	m._mark("meteor_start")
	VF.start_event("meteor_shower")
	await m._wait(2.8)
	for i in 2:
		m._mark("meteor_cast")
		m._cast_tap()
		await m._wait(1.6)
	VF._ev_end(true)
	# the boss, in the Volcanic sea: two catches wear it down, a reel-in win lands it
	m._veteran("Volcanic")
	await m._wait(2.5)
	m._mark("boss_start")
	VF.start_event("boss")
	await m._wait(3.2)
	VF.ev_boss_hp = 4
	for i in 2:
		m._mark("boss_hit")
		m._cast_tap()
		await m._wait(1.7)
	VF.set_catch_mode("reel")
	m._refresh_mode_pill()
	await m._wait(0.5)
	m._mark("boss_cast")
	m._cast_tap()
	while m.minigame == null:
		await m.get_tree().process_frame
	var mg = m.minigame
	mg.auto = "win"
	await m._wait(0.4)
	m._mark("boss_mg")
	while is_instance_valid(mg) and mg.phase != "end":
		await m.get_tree().process_frame
	m._mark("boss_win")
	while m.minigame != null:
		await m.get_tree().process_frame
	m._mark("boss_caught")
	await m._wait(3.5)
	VF.set_catch_mode("relax")
	m._refresh_mode_pill()
	# the Ocean again: the shops and the book
	m._veteran("Ocean")
	await m._wait(2.5)
	var was: String = Store.mode
	Store.mode = "play"
	Store.online = true
	Store.message = ""
	m._open_panel("store", "Packs")
	m._mark("store")
	await m._wait(2.6)
	m._open_panel("store", "Pearl Shop")
	m._mark("pearlshop")
	await m._wait(2.2)
	Store.mode = was
	m._open_panel("events", "Event Shop")
	m._mark("eventshop")
	await m._wait(2.2)
	var bs: String = Backend.state
	Backend.state = "signed_in"
	m._open_panel("inventory", "Shiny")
	m._mark("book")
	await m._wait(2.6)
	Backend.state = bs
	m._close_panel()
	await m._wait(0.8)
	# the Starfall Rod in hand
	if not "Starfall Rod" in VF.owned_rods: VF.owned_rods.append("Starfall Rod")
	VF.rod = "Starfall Rod"
	VF.changed.emit()
	await m._wait(0.6)
	for i in 2:
		m._mark("starfall")
		m._cast_tap()
		await m._wait(1.8)
	m._mark("end")
	await m._wait(4.0)
	VF.trip_done.disconnect(on_trip)
	m.get_tree().quit()
