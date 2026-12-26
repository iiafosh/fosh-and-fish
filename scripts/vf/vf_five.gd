extends RefCounted
## Today's Five (DERIVED, not in the bot): five Reel it in! rounds a day, the same five fish at the same difficulty for everyone in
## the world, one go at each. The result is five coloured squares you can post. Missing a day costs nothing: the gifts count the days
## you played, not days in a row. The rules are VF.five_* and VFData.FIVE_*; the rounds are the Derby's (one fair rod for all).
## Daily (top right) -> Today's Five, or the link foshfish.xyz/play/?five.

const MG := "res://scripts/vf/vf_minigame.gd"
const TAB := "Today's Five"
const COLS := [Color("#2f86bd"), Color("#1f9a5c"), Color("#f7bd1e")]      # still in the water, caught, perfect
const SQUARES := ["🟦", "🟩", "🟨"]
const ICONS := ["drop", "check", "star"]
const VERDICTS := ["The fish won today. They'll be unbearable.", "One! The other four are laughing.", "Two. That's dinner.", "Three of five. Respectable.", "Four! So close.", "All five! Now you're just showing off."]

var m                                   # vf_main
var running := false
var _day := 0                           # the day this run is for (it may run past midnight)
var _fish: Array = []
var _gap := 0.0
var _mg: Control
var _layer: CanvasLayer
var _hud: PanelContainer
var _link := -1                         # 1: the page was opened with ?five, and the panel hasn't come up yet
var _fresh := false                     # the run just ended: say how it went

func _init(main) -> void:
	m = main

func waiting() -> bool:
	return m.unlocked(TAB) and VF.five_left() > 0

# ===================================================================== the run
func start() -> void:
	if running or VF.five_left() <= 0: return
	m._close_panel()
	running = true
	_day = VF.five_now()
	_fish = VFData.five_fish(_day)
	_gap = 0.5
	_layer = CanvasLayer.new()
	_layer.layer = 6                       # (above the mini-game)
	m.add_child(_layer)
	_show_hud()
	AudioManager.play_click()

func tick(delta: float) -> void:
	if _link != 0: _check_link()
	if running and is_instance_valid(_hud): _place_hud()        # (the phone may be turned)
	if not running or (_mg != null and is_instance_valid(_mg)): return
	_gap -= delta
	if _gap > 0.0: return
	if VF.five_res(_day).size() >= 5: _end()
	else: _next_round()

func _next_round() -> void:
	var tier: int = VF.five_res(_day).size()
	var mg: Control = load(MG).new()
	mg.setup_derby(m, _fish[tier], tier)
	mg.resolved.connect(func(won: bool):
		var pay: int = VF.five_result(_day, won, mg.perfect)
		mg.derby_note = ("+%s" % m.money_str(pay)) if won else "Still in the water"
		_show_hud())
	mg.tree_exited.connect(func():
		if _mg == mg: _mg = null
		if m.minigame == mg: m.minigame = null
		_gap = 0.3)
	_mg = mg
	m.minigame = mg
	m.add_child(mg)

func _end() -> void:
	running = false
	if is_instance_valid(_layer): _layer.queue_free()
	_fresh = true
	m._open_panel("quests", TAB)
	_fresh = false
	AudioManager.play_success()
	m.stage.burst("confetti", m.stage.boat_pos)
	if VF.five_gift > 0:
		m._banner("%d days of Today's Five!" % int(VF.five.days), "+%d Pearls" % VF.five_gift, m.v1.pearl_tex(), Color("#7c5cd6"))
		VF.five_gift = 0

## the five squares while you play (top, where the Derby has its clock)
func _show_hud() -> void:
	if is_instance_valid(_hud): _hud.queue_free()
	_hud = PanelContainer.new()
	_hud.add_theme_stylebox_override("panel", m.sbox(Color("#10303a", 0.92), 14, 2, Color("#ffd75e"), 7))
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_strip(30))
	_layer.add_child(_hud)
	_place_hud()

func _place_hud() -> void:
	_hud.reset_size()
	_hud.position = Vector2((m.size.x - _hud.size.x) * 0.5, 2.0 if m.compact() else 10.0)
	if m.upright(): _hud.position = Vector2(m.size.x - _hud.size.x - 14.0, 134.0 + m.notch())

func _strip(px: int) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var res: Array = VF.five_res(_day)
	for i in 5:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", m.sbox(COLS[int(res[i])] if i < res.size() else Color(1, 1, 1, 0.22 if i == res.size() else 0.08), 8, 0, Color.TRANSPARENT, 2))
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(m.icon(m.icon_for("fish", _fish[i]), px))
		h.add_child(p)
	return h

# ===================================================================== the panel
## Quests & Daily -> Today's Five
func panel() -> void:
	_day = VF.five_now()
	_fish = VFData.five_fish(_day)
	var res: Array = VF.five_res(_day)
	var caught := res.filter(func(r): return int(r) > 0).size()
	var done := res.size() >= 5
	var head: Label = m.lbl(VERDICTS[caught] if done else "Five fish. One go at each.", 24)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	m.panel_body.add_child(head)
	var left := int(VF.five_ends_in())
	_note("Day %d  ·  everyone in the world gets the same five today  ·  new ones in %dh %02dm" % [_day, left / 3600, (left % 3600) / 60])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6 if m.upright() else 12)
	for i in 5: row.add_child(_tile(i, res))
	m.panel_body.add_child(row)
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 12)
	acts.alignment = BoxContainer.ALIGNMENT_CENTER
	if not done:
		var go: Button = m._act("Reel them in!" if res.is_empty() else "Keep going (%d of 5)" % (res.size() + 1), Color("#d4920f"), func(): start(); return "")
		go.custom_minimum_size = Vector2(240, 54)
		acts.add_child(go)
	else:
		var sh: Button = m._act("Share your five", Color("#7c5cd6"), func(): share(); return "")
		sh.icon = m.ph("share-fat")
		sh.add_theme_constant_override("icon_max_width", 20)
		sh.custom_minimum_size = Vector2(240, 54)
		acts.add_child(sh)
	m.panel_body.add_child(acts)
	if _fresh: _pop_in(row)
	var next: Array = VFData.five_next(int(VF.five.days))
	_note("You've played %d day%s. At %d days: %d Pearls. Skip a day and nothing happens, the fish don't mind." % [int(VF.five.days), "" if int(VF.five.days) == 1 else "s", next[0], next[1]])

func _tile(i: int, res: Array) -> Control:
	var played := i < res.size()
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", m.sbox(COLS[int(res[i])] if played else m.C_PANEL2, 16, 3 if i == res.size() else 0, Color("#f5b301"), 6))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var pic: TextureRect = m.icon(m.icon_for("fish", _fish[i]), 58 if m.upright() else 116)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(pic)
	var n: Label = m.lbl(_fish[i], 12 if m.upright() else 15, Color.WHITE if played and int(res[i]) < 2 else m.C_TEXT)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.custom_minimum_size.y = 34 if m.upright() else 22
	v.add_child(n)
	var mark: TextureRect = m.icon(m.ph(ICONS[int(res[i])] if played else "fish"), 22)
	mark.modulate = (Color.WHITE if int(res[i]) < 2 else m.C_TEXT) if played else Color(m.C_MUTED, 0.35)
	mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(mark)
	p.tooltip_text = "%s: %s" % [_fish[i], ["got away", "caught", "perfect!"][int(res[i])] if played else "not played yet"]
	return p

## one after the other they turn over, each with a pop a little higher
func _pop_in(row: Control) -> void:
	await m.get_tree().process_frame
	for i in 5:
		if not is_instance_valid(row): return
		var c: Control = row.get_child(i)
		c.pivot_offset = c.size * 0.5
		c.scale = Vector2(0.2, 1.0)
		c.modulate.a = 0.0
		var tw := c.create_tween()
		tw.tween_interval(0.14 * i)
		tw.tween_property(c, "modulate:a", 1.0, 0.05)
		tw.parallel().tween_property(c, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_callback(func(): AudioManager.play_fun("pop", -14.0, 0.8 + 0.16 * i))

func _note(text: String) -> void:
	var l: Label = m.lbl(text, 14, m.C_MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	m.panel_body.add_child(l)

# ===================================================================== showing it off
func share_text() -> String:
	var res: Array = VF.five_res(_day)
	return "fosh&fish, Today's Five, day %d: %d/5\n%s\nSame five fish for everyone. Your turn: %s/?five" % [_day, res.filter(func(r): return int(r) > 0).size(),
		"".join(res.map(func(r): return SQUARES[int(r)])), m.share.LINK]

func share() -> void:
	var res: Array = VF.five_res(_day)
	var best := 4                          # the picture's star: the hardest one you caught
	while best > 0 and int(res[best]) == 0: best -= 1
	var caught := res.filter(func(r): return int(r) > 0).size()
	await m.share._go(m.icon_for("fish", _fish[best]), "TODAY'S FIVE  ·  DAY %d" % _day, "%d of 5" % caught, "Same five fish. Your turn!", share_text(), "todays_five_%d" % _day, _strip(84))

## the page was opened with ?five: the panel comes up as soon as there's room for it (a newcomer learns to fish first)
func _check_link() -> void:
	if _link < 0:
		_link = 1 if "--five-link" in OS.get_cmdline_user_args() else 0
		if OS.has_feature("web") and str(JavaScriptBridge.eval("""(function () {
	var p = new URLSearchParams(window.location.search); if (!p.has('five')) return 'no';
	p.delete('five'); var q = p.toString();
	window.history.replaceState(null, '', window.location.pathname + (q ? '?' + q : '') + window.location.hash);
	return 'yes'; })()""", true)) == "yes": _link = 1
	if _link != 1 or VF.tutorial < 99 or m.launcher_open() or m.overlay.visible or m.minigame != null or is_instance_valid(m.idle.back_card): return
	_link = 0
	m._open_panel("quests", TAB)

# ===================================================================== tests
## godot --path . --resolution 1280x720 -- --capture=DIR --five-test [--touch --ui-dp=390] : the panel, the five rounds (played by the
## mini-game's own winner and loser), the result, the picture to share. Prints FIVE lines. Never saves.
func capture_test(dir: String) -> void:
	VF._apply(VF._defaults.duplicate(true))
	m._veteran("River")
	VF.tutorial = 99
	VF.player_name = "afosh"
	VF.five = {"day": VF.five_now() - 2, "res": [2, 2, 1, 0, 1], "days": 2}
	VF.changed.emit()
	await m._wait(0.8)
	var money0: int = VF.money
	var trips0: int = VF.stats.trips
	m._dock_check_named("FIVE", waiting() and VF.five_left() == 5, "yesterday's go is over, there are five new ones")
	m._open_panel("quests", TAB)
	await m._wait(0.6)
	await m._shot(dir + "/five_1_panel.png")
	start()
	var plan := ["win", "win", "lose", "win", "win"]
	var shot := false
	var cast_blocked := true
	while running:
		if _mg != null and is_instance_valid(_mg):
			if _mg.auto == "":
				_mg.auto = plan[mini(4, VF.five_res(_day).size())]
				if _mg.auto == "lose": _mg.time_limit = 0.4       # (the clumsy bot gets lucky now and then)
			if not shot and _mg.phase == "play" and VF.five_res(_day).size() == 3:
				shot = true
				await m._shot(dir + "/five_2_round.png")
		else:
			m._do_cast()
			if VF.stats.trips != trips0: cast_blocked = false
		await m.get_tree().process_frame
	await m._wait(1.6)
	await m._shot(dir + "/five_3_result.png")
	var res: Array = VF.five_res(VF.five_now())
	m._dock_check_named("FIVE", res.size() == 5 and int(res[2]) == 0, "five rounds, the third got away: %s" % str(res))
	m._dock_check_named("FIVE", VF.money > money0 and VF.five_left() == 0 and int(VF.five.days) == 3, "it pays (%s), it's done for today, day %d" % [m.money_str(VF.money - money0), int(VF.five.days)])
	m._dock_check_named("FIVE", cast_blocked, "no casting between the rounds")
	m._dock_check_named("FIVE", m.overlay.visible and m._panel_tab == TAB, "the result opens by itself")
	start()
	m._dock_check_named("FIVE", not running, "one go a day")
	print("FIVE text:\n" + share_text())
	m.share.test_dir = dir
	await share()
	print("FIVE done")
