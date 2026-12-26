extends Control
## Main screen: Blender-rendered biome + boat, Virtual Fisher (bot) style catch
## card, and panels for every system (shop, biomes, charms, pets, boosts,
## quests, prestige, buffs). All art comes from assets/vf (see
## tools/blender/render_assets.py).

const ART := "res://assets/vf/"
var VERSION: String = Updater.version + (" beta" if Updater.version.begins_with("0.") else "")    # 1.0+: no "beta"
const FEEDBACK_URL := "https://github.com/iiafosh/fosh-and-fish/issues/new"
const C_BG := Color("#cfe8ec")
const C_PANEL := Color("#f8f3e9")          # warm paper: easy on the eye next to all that blue
const C_PANEL2 := Color("#efe9dc")         # cards inside panels
const C_TEXT := Color("#2b3a40")
const C_MUTED := Color("#6d7c7d")
const C_GOOD := Color("#2c9a73")
const C_GOLD := Color("#c98b1c")
const C_BAD := Color("#d5604f")
const C_NEUTRAL := Color("#ece6d9")
const C_TEAL := Color("#238b9c")
const C_DARK := Color(0.05, 0.16, 0.19, 0.62)   # dark sea glass (numbers)
const C_LIGHT := Color(0.975, 0.955, 0.91, 0.84)   # light paper glass (actions)
const C_LIGHT_HOVER := Color(1.0, 0.985, 0.95, 0.95)
const C_SHADOW := Color(0.02, 0.1, 0.14, 0.15)

var manifest := {}
var _tex_cache := {}

# stage
var stage
var sail                     # vf_sail.gd: steering, sea lanes to other biomes, travel wipe
var fx_layer: Control

# hud
var lvl_label: Label
var xp_bar: ProgressBar
var xp_label: Label
var money_label: Label
var exotic_labels := {}
var hooks_label: Label
var prestige_label: Label
var wallet_btn: Button
var wallet: PanelContainer
var goal_box: PanelContainer
var goal_label: Label
var goal_bar: ProgressBar
var _goal := {}
var card: PanelContainer
var _card_tw: Tween

# catch card
var card_accent: ColorRect
var card_title: Label
var card_body: VBoxContainer
var toast_box: VBoxContainer

# dock
var fish_btn: Button
var _hold_btn := false       # FISH button held down
var _hold_water := false     # finger / mouse held on the water
var sell_btn: Button
var doors := {}             # Shop, Map, Fish Book: the three big buttons, bottom left
var bait_btn: Button        # what's on the hook (only once you've had bait)
var side_pills: VBoxContainer   # the small pills beside the cast button: bait, Auto, Relax
var boost_label: Label

# panel
var overlay: Control
var panel_title: Label
var panel_close: Button
var skin                                 # vf_skin.gd: the look of the panels, the pills and the buttons (1.1)
var panel_tabs: VBoxContainer
var panel_body: VBoxContainer
var _panel_kind := ""
var _panel_tab := ""

var _save_timer := 0.0
var update_pill: Button
var xp_ring: Control
var boost_pill: PanelContainer
var level_pill: PanelContainer
var cast_ring: Control
var mode_pill: Button        # Relax / Reel it in! catch mode (next to the cast button)
var minigame: Control        # vf_minigame.gd while a "Reel it in!" round is on
var _reel_wait_until := 0    # ticks ms: the line is out in Reel mode, the mini-game opens when it lands
var top_right: HBoxContainer
var phone_btn: Button
var menu_btn: Button
var panel_back: Button
var tabs_track: PanelContainer
var _update_announced := false
var account_ui                 # scripts/net/account_ui.gd (Menu -> Account)
var v1                         # scripts/vf/vf_v1_ui.gd (1.0: Store, Events, shinies, the event pill)
var idle                       # scripts/vf/vf_idle_ui.gd (auto-fish, the Fleet, welcome back, daily rewards)
var radio                      # scripts/vf/vf_radio.gd (what's playing, the Radio, just listening)
var notify                     # scripts/vf/vf_notify.gd (reminders while the game is in the background)
var hud_row: HBoxContainer     # level / money / wallet pills (top left)
var hud_col: VBoxContainer     # the top-left column under them
var panel_box: PanelContainer
var panel_scroll: ScrollContainer
var _drag := {}                # finger drag-to-scroll on a menu (phones), see _input
var _fling := 0.0              # px/s the menu keeps scrolling after a flick
var _drag_cancel := false      # while sending the synthetic "pointer left" events
var ui_k := 1.0                # interface scale (bigger on phones, see _update_ui_scale)
var _sim_notch := 0.0          # --notch=N: pretend a front camera takes N px at the top (captures)
var _sim_touch := false        # --touch: behave like a phone (captures on a desktop)
var _sim_dp := 0.0             # --ui-dp=N: pretend the screen's short side is N dp (captures)
var launcher: Control          # the title screen (vf_launcher.gd) until the player presses Play
var fun                        # vf_fun.gd: what's there to poke, what floats by, what the captain mutters
var world                      # vf_world.gd: the weather, hot spots on the water, a rainbow's end, falling stars
var collect                    # vf_collect_ui.gd: the WANTED board, finds, achievements, the aquarium, hats
var story                      # vf_story.gd: the fisherman's story, a page for every biome (Menu -> Story)
var derby                      # vf_derby.gd: the Fishing Derby (3-minute runs, the weekly board)
var visitors                   # vf_visitors.gd: real players' boats sailing through your bay
var share                      # vf_share.gd: share cards (a shiny, a Derby score) to post anywhere
var five                       # vf_five.gd: Today's Five
var sizes                      # vf_sizes.gd: how long it was (the ruler, giants, a fish's page in the Fish Book)
var party                      # vf_party.gd: fish with friends, live (a party code, their boats in your bay)
var _calm_idle := 0.0
var _calm_a := 1.0

func _ready() -> void:
	_load_manifest()
	for a in OS.get_cmdline_user_args():
		if a == "--touch": _sim_touch = true
		elif a.begins_with("--ui-dp="): _sim_dp = float(a.substr(8))
		elif a.begins_with("--notch="): _sim_notch = float(a.substr(8))
	_update_ui_scale()
	get_window().size_changed.connect(_update_ui_scale)
	_build()
	account_ui = load("res://scripts/net/account_ui.gd").new(self)
	v1 = load("res://scripts/vf/vf_v1_ui.gd").new(self)
	v1.build_hud()
	v1.setup_juice()
	idle = load("res://scripts/vf/vf_idle_ui.gd").new(self)
	radio = load("res://scripts/vf/vf_radio.gd").new(self)
	idle.build_hud()
	radio.build_hud()
	fun = load("res://scripts/vf/vf_fun.gd").new(self)
	world = load("res://scripts/vf/vf_world.gd").new(self)
	collect = load("res://scripts/vf/vf_collect_ui.gd").new(self)
	story = load("res://scripts/vf/vf_story.gd").new(self)
	derby = load("res://scripts/vf/vf_derby.gd").new(self)
	visitors = load("res://scripts/vf/vf_visitors.gd").new(self)
	share = load("res://scripts/vf/vf_share.gd").new(self)
	sizes = load("res://scripts/vf/vf_sizes.gd").new(self)
	five = load("res://scripts/vf/vf_five.gd").new(self)
	party = load("res://scripts/vf/vf_party.gd").new(self)
	collect.build_hud()
	notify = load("res://scripts/vf/vf_notify.gd").new()
	VF.changed.connect(_refresh)
	VF.trip_done.connect(_on_trip)
	VF.trip_done.connect(_tok_on_trip)
	VF.order_new.connect(func(o: Dictionary): _toast("The merchant wants %s" % VF.order_text(o), "quest"))
	VF.leveled_up.connect(func(lvl: int, _money: int):
		if lvl % 5 == 0: tok_react("level", {"n": lvl, "biome": VF.biome}))
	stage.night_changed.connect(func(_on): AudioManager.music_place(VF.biome, stage.night_music()))
	VF.leveled_up.connect(_on_level_up)
	VF.leveled_up.connect(func(lvl: int, _money: int): _on_unlock_level(lvl))
	VF.toast.connect(_toast)
	VF.charms_found.connect(_on_charms_found)
	VF.chest_found.connect(_on_chest_found)
	VF.goal_done.connect(_on_goal_done)
	stage.merchant_clicked.connect(func(): _open_panel("shop", "Rods"))
	_refresh()
	_apply_biome()
	var title := _wants_launcher()
	if not title:
		_card_intro()
		idle.on_shown.call_deferred()          # (else when the title screen closes)
	_build_coach()
	if title: _open_launcher()
	_check_capture()
	Updater.boot_ok()
	_build_update_pill()
	Updater.status_changed.connect(_on_update_status)
	if Updater.skipped_patch != "":
		_toast("Update %s didn't start, so you're on the previous version. A fix is coming!" % Updater.skipped_patch, "warn")
	if title and not _capturing():
		# the title screen shows the result. (Not in the very first frame: on the web a request made while the
		# game is still starting fails without ever reaching the network - "can't reach the update server".)
		get_tree().create_timer(0.8).timeout.connect(Updater.check)
	elif not _capturing() and not Backend.RECORDING_FLAGS.any(func(f): return f in OS.get_cmdline_user_args()):
		get_tree().create_timer(4.0).timeout.connect(Updater.check)

# ============================================================ title screen
## The title screen comes first (sign in, updates, Play) - except in captures and recordings,
## unless --launcher asks for it. --no-launcher skips it. A brand-new player goes straight to the water (the loading
## screen has just shown them the same painting); signing in is in the Menu.
func _wants_launcher() -> bool:
	var args := OS.get_cmdline_user_args()
	if "--launcher" in args or "--tour" in args: return true
	if "--no-launcher" in args: return false
	if VF.tutorial == 0 and VF.level == 1 and VF.xp == 0 and not Backend.has_session(): return false
	return not _capturing() and not Backend.RECORDING_FLAGS.any(func(f): return f in args)

func _open_launcher() -> void:
	launcher = load("res://scripts/vf/vf_launcher.gd").new()
	launcher.setup(self)
	add_child(launcher)                        # on top of the game; panels it opens are raised above it
	stage.visible = false                      # (hidden under the picture anyway: save the GPU)
	if _coach: _coach.visible = false

func launcher_open() -> bool:
	return launcher != null and is_instance_valid(launcher) and not launcher.is_queued_for_deletion() and not launcher._leaving

## Play was pressed: the game shows up under the fading title screen
func _launcher_closing() -> void:
	_close_panel()
	stage.visible = true
	launcher.z_index = 1                       # stays on top while it fades
	_card_intro()
	idle.on_shown()                            # what the crews caught while you were away
	_coach_show()
	_on_update_status()                        # (the update pill waits for the game)

## A few seconds after you last reached for it, the interface around the edges fades back so you can look at the water.
## Tapping the water to fish doesn't count as reaching for it.
func _calm_tick(delta: float) -> void:
	if "--play-shots" in OS.get_cmdline_user_args() or Backend.RECORDING_FLAGS.any(func(f): return f in OS.get_cmdline_user_args()): return
	_calm_idle += delta
	var want := 0.7 if _calm_idle > 7.0 and not overlay.visible and minigame == null else 1.0
	_calm_a = move_toward(_calm_a, want, delta * (0.4 if want < 1.0 else 6.0))
	for n in [hud_col, side_pills]:            # (never the ways to somewhere: people lost the Shop when it faded)
		if n and is_instance_valid(n): n.modulate.a = _calm_a

func _calm_near_hud(at: Vector2) -> bool:
	var vs := get_viewport_rect().size
	return at.y < 120.0 or at.y > vs.y - 150.0 or at.x < vs.x * 0.2 or at.x > vs.x * 0.86

func _process(delta: float) -> void:
	_calm_tick(delta)
	_save_timer += delta
	if _save_timer > 20.0:
		_save_timer = 0.0
		VF.save_game()
	var cd: float = VF.cooldown()
	var left: float = VF.cooldown_left()
	cast_ring.queue_redraw()
	_process_hold()
	if v1: v1.tick(delta)
	if fun: fun.tick(delta)
	if world: world.tick(delta)
	if idle: idle.tick(delta)
	if derby: derby.tick(delta)
	if five: five.tick(delta)
	if Engine.get_process_frames() % 30 == 0:
		_refresh_boosts()
		pill_badge(phone_btn, VF.tok_badge() + tok_react_unseen)     # FishTok: rewards / challenge / new today / posts about you
		if collect: collect.refresh_badges()       # achievements to claim
	_process_coach(delta)
	if _fling != 0.0:
		if panel_scroll and overlay.visible:
			panel_scroll.scroll_vertical += int(_fling * delta)
			_fling *= exp(-4.5 * delta)
		if absf(_fling) < 40.0 or not overlay.visible: _fling = 0.0

## Phones: a finger drag anywhere on a menu scrolls it, with a flick at the end. (Cards and buttons used to
## swallow the drag, so only the thin scrollbar moved it.) A drag that becomes a scroll cancels the button
## it started on, so scrolling never presses anything.
func _input(event: InputEvent) -> void:
	if event is InputEventKey or ((event is InputEventMouseMotion or event is InputEventMouseButton) and _calm_near_hud(event.position)):
		_calm_idle = 0.0
	if _drag_cancel or not is_touch() or panel_scroll == null or not overlay.visible: return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_fling = 0.0
			_drag = {}
			if panel_scroll.get_global_rect().has_point(event.position):
				_drag = {"y": event.position.y, "v": panel_scroll.scroll_vertical, "on": false,
					"t": Time.get_ticks_msec(), "last": event.position.y, "vel": 0.0}
		elif not _drag.is_empty():
			if _drag.on:
				_fling = clampf(_drag.vel, -4000.0, 4000.0)
				get_viewport().set_input_as_handled()     # (the press was already let go when the scroll began)
			_drag = {}
	elif event is InputEventMouseMotion and not _drag.is_empty():
		var dy: float = event.position.y - _drag.y
		if not _drag.on and absf(dy) > 12.0:
			_drag.on = true
			_release_press()
		if _drag.on:
			panel_scroll.scroll_vertical = int(_drag.v - dy)
			var now := Time.get_ticks_msec()
			var dt := maxf(0.008, (now - int(_drag.t)) / 1000.0)
			_drag.vel = lerpf(float(_drag.vel), -(event.position.y - float(_drag.last)) / dt, 0.6)
			_drag.t = now
			_drag.last = event.position.y
			get_viewport().set_input_as_handled()

## the finger turned a press into a scroll: tell the pressed control the pointer left it and let go,
## so its click is cancelled (buttons fire on release only while the pointer is still on them)
func _release_press() -> void:
	_drag_cancel = true
	var away := InputEventMouseMotion.new()
	away.position = Vector2(-10000, -10000)
	away.global_position = away.position
	away.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(away)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = away.position
	up.global_position = away.position
	get_viewport().push_input(up)
	_drag_cancel = false

## hold the FISH button, Space/F, or a finger on the water to keep casting
func _process_hold() -> void:
	if launcher_open(): return
	if _hold_water and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_hold_water = false
	var held := _hold_btn or _hold_water or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_F)
	if VF.catch_mode != "relax" or minigame != null: return     # hold-to-keep-fishing is a Relax thing
	if held and not overlay.visible and not _phone_open() and not phone_owns_keys() and VF.cooldown_left() <= 0.0 and VF.can_cast() == "":
		_do_cast()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		VF.save_game()
		if notify: notify.schedule()
		Backend.on_quit()          # signed in: upload the last progress before the window closes
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		VF.save_game()             # (a phone may close a game in the background without asking)
		if notify: notify.schedule()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if notify: notify.cancel()

func _unhandled_input(event: InputEvent) -> void:
	if launcher_open():
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and overlay.visible:
			_close_panel()
		return                                 # the title screen is up: no casting, no menu keys
	if _reel_card != null:
		if event is InputEventKey and event.pressed and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
			_reel_choice(VF.catch_mode)
		return                                 # one question at a time
	# tap / click anywhere on the scene to cast (mobile friendly)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not overlay.visible \
			and get_global_rect().has_point(event.position):          # (not on the strip the docked phone stands in)
		if VF.tutorial >= 99 and world.tap(event.position): return   # a falling star, a rainbow's end (vf_world.gd)
		if VF.tutorial >= 99 and stage.poke(event.position, not world.on_spot(event.position)): return  # a crab, a gull, a bottle... (in the tutorial a tap is a cast)
		_hold_water = true
		stage.set_aim(event.position)          # the line lands where you tap
		_do_cast()
		return
	if event is InputEventMouseMotion and _hold_water and not overlay.visible:
		stage.set_aim(event.position)          # drag while holding to move the spot
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE, KEY_F:
				if overlay.visible: return
				_do_cast()
			KEY_E:                                 # (S is "sail down" now: WASD steers the boat)
				if not overlay.visible: _do_sell()
			KEY_H:
				if not overlay.visible: fun.honk()
			KEY_ESCAPE:
				if overlay.visible: _close_panel()
				else: _open_panel("menu")
			KEY_TAB:
				if overlay.visible and _panel_kind == "inventory": _close_panel()
				else: _open_panel("inventory")
			KEY_P:
				_open_phone()
			KEY_O:
				if overlay.visible and _panel_kind == "settings": _close_panel()
				else: _open_panel("settings")
			KEY_G:
				if overlay.visible and _panel_kind == "guide": _close_panel()
				else: _open_panel("guide")
			KEY_L:
				if overlay.visible and _panel_kind == "leaderboard": _close_panel()
				else: _open_panel("leaderboard")
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
				var kinds := ["shop", "biomes", "inventory", "charms", "pets", "boosts", "quests", "prestige", "stats"]   # (6: the Shop's Boosts)
				var home: Array = _panel_home(kinds[event.keycode - KEY_1], "")
				if overlay.visible and _panel_kind == home[0] and (home[1] == "" or _panel_tab == home[1]): _close_panel()
				else: _open_panel(home[0], home[1])

# ================================================================ helpers
func _load_manifest() -> void:
	var f := FileAccess.open(ART + "manifest.json", FileAccess.READ)
	if f:
		manifest = JSON.parse_string(f.get_as_text())

func tex(path: String) -> Texture2D:
	if _tex_cache.has(path): return _tex_cache[path]
	var t: Texture2D = null
	if ResourceLoader.exists(ART + path):
		t = load(ART + path)
	elif FileAccess.file_exists(ART + path):
		var img := Image.load_from_file(ProjectSettings.globalize_path(ART + path))
		if img: t = ImageTexture.create_from_image(img)
	_tex_cache[path] = t
	return t

func icon_for(kind: String, name: String) -> Texture2D:
	match kind:
		"fish": return tex("fish/%s.png" % VFData.slug(name))
		"rod": return tex("rods/%s.png" % VFData.slug(name))
		"boat": return tex("boats/%s.png" % VFData.slug(name))
		"bait": return tex("baits/%s.png" % VFData.slug(name))
		"exotic": return tex("exotics/%s.png" % name)
		"pet": return tex("pets/%s.png" % VFData.slug(name))
		"charm": return tex("charms/%s.png" % name)
		"chest": return tex("chests/%s.png" % name)
		"ui": return tex("ui/%s.png" % name)
		"biome": return tex("scenes/%s.png" % VFData.slug(name))
	return null

func sbox(bg: Color, radius := 12, border := 0, border_col := Color.TRANSPARENT, pad := 10, shadow := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	if shadow > 0:
		s.shadow_size = shadow
		s.shadow_color = C_SHADOW
		s.shadow_offset = Vector2(0, shadow * 0.5)
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = border_col
	s.set_content_margin_all(pad)
	s.anti_aliasing = true
	return s

const UI := "res://assets/third_party/kenney_ui/"

func tbox(name: String, margin := 20.0, pad := 14.0) -> StyleBoxTexture:
	var t := StyleBoxTexture.new()
	t.texture = load(UI + name + ".png")
	t.set_texture_margin_all(margin)
	t.set_content_margin_all(pad)
	return t

func lbl(text: String, size := 15, color := C_TEXT, outline := 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	return l

func icon(t: Texture2D, size := 40) -> TextureRect:
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size, size)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## a green tick for done things (an icon: the game font has no ✓, which showed as a box on the web)
func _tick() -> TextureRect:
	var t := icon(ph("check"), 24)
	t.modulate = C_GOOD
	return t

func btn(text: String, color := Color("#2f8f9e"), size := 15, min_w := 0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	var fc := C_TEXT if color.get_luminance() > 0.55 else Color.WHITE
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fc)
	b.add_theme_color_override("font_disabled_color", Color(C_TEXT, 0.35))
	if color == C_NEUTRAL:
		b.add_theme_stylebox_override("normal", sbox(Color("#fbf7ee"), 14, 1, Color("#d9d2c2"), 8))
		b.add_theme_stylebox_override("hover", sbox(Color("#fffaf0"), 14, 2, C_TEAL.lightened(0.3), 8))
		b.add_theme_stylebox_override("pressed", sbox(Color("#ece6d9"), 14, 1, C_TEAL, 8))
	else:
		var n := sbox(color, 14, 0, Color.TRANSPARENT, 9)
		n.border_width_bottom = 3
		n.border_color = color.darkened(0.25)
		b.add_theme_stylebox_override("normal", n)
		var h := n.duplicate()
		h.bg_color = color.lightened(0.12)
		b.add_theme_stylebox_override("hover", h)
		var pr := n.duplicate()
		pr.bg_color = color.darkened(0.12)
		pr.border_width_bottom = 1
		b.add_theme_stylebox_override("pressed", pr)
	b.add_theme_stylebox_override("disabled", sbox(Color("#e4ecef"), 14, 0, Color.TRANSPARENT, 9))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if min_w > 0: b.custom_minimum_size.x = min_w
	if skin != null and skin.on(): skin.style_btn(b, color)      # (glossy, in the new look)
	b.pressed.connect(func(): AudioManager.play_click())
	return b

# ------------------------------------------------------- pill UI kit (0.2)
const PH := "res://assets/third_party/phosphor/"

## a Phosphor icon (white, tint it with modulate / icon colors)
func ph(name: String) -> Texture2D:
	var path := PH + name + ".svg"
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[path]

func is_touch() -> bool:
	return _sim_touch or OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")

## Phones show the game's 1280x720 layout at about half size (7-8 px text, buttons smaller than a
## finger), so there the whole interface is scaled up to read like it does on a desktop. The stage
## covers whatever size it gets, so the world is framed the same either way.
func _update_ui_scale() -> void:
	var k := (VFData.ui_scale_for(_short_side_dp()) if is_touch() else 1.0) * AudioManager.ui_size
	var win := DisplayServer.window_get_size()
	if is_touch() and win.y > win.x: k = minf(k * 1.6, 1280.0 / 500.0)       # upright: as big as sideways, and never under 500 wide
	if not is_equal_approx(get_window().content_scale_factor, k):
		get_window().content_scale_factor = k
	ui_k = k
	_layout_panel.call_deferred()
	_layout_upright.call_deferred()
	_hud_words.call_deferred()
	if overlay != null and overlay.visible and _panel_kind == "settings": _render_panel.call_deferred()      # (its rows fit the width)

## 1.1, phones: the top-right pills are just their icons and badges (with their words the top of the screen was busy)
func _hud_words() -> void:
	var words: bool = not (is_touch() and compact())
	for pair in [[phone_btn, "Phone"], [menu_btn, "Menu"], [idle.gift_btn if idle else null, "Daily"]]:
		if pair[0] != null and is_instance_valid(pair[0]): (pair[0] as Button).text = pair[1] if words else ""

func _short_side_dp() -> float:
	if _sim_dp > 0.0: return _sim_dp
	if OS.has_feature("web"):
		var css: Variant = JavaScriptBridge.eval("Math.min(window.innerWidth, window.innerHeight)", true)
		if css != null and float(css) > 0.0: return float(css)
	var win := Vector2(DisplayServer.window_get_size())
	var dpi := DisplayServer.screen_get_dpi()
	return minf(win.x, win.y) * 160.0 / float(dpi if dpi > 0 else 160)

## Phones: small print (11-12 px descriptions) would still be ~9 px on the glass, so text gets a floor.
## Nodes under something tagged "fixed_fonts" (the FishTok phone, drawn as a tiny phone) keep their sizes.
const PHONE_MIN_FONT := 13

func _min_font(n) -> void:                     # (not typed: a label freed before this deferred call couldn't even get in)
	if not is_instance_valid(n) or not n.is_inside_tree(): return
	var p: Node = n
	while p != null and p != self:
		if p.has_meta("fixed_fonts"): return
		p = p.get_parent()
	var key := "normal_font_size" if n is RichTextLabel else "font_size"
	if n.has_theme_font_size_override(key) and n.get_theme_font_size(key) < PHONE_MIN_FONT:
		n.add_theme_font_size_override(key, PHONE_MIN_FONT)

## A short screen (a phone), or a game squeezed in beside the docked FishTok phone: panels become a full-screen
## sheet instead of a 960x590 window.
func compact() -> bool:
	return get_viewport_rect().size.y < 640.0 or size.x < 1000.0

func _layout_panel() -> void:
	if panel_box == null: return
	var sb := panel_box.get_theme_stylebox("panel") as StyleBoxFlat
	if compact():
		panel_box.anchor_left = 0.0
		panel_box.anchor_right = 1.0
		panel_box.anchor_top = 0.0
		panel_box.anchor_bottom = 1.0
		panel_box.offset_left = 8
		panel_box.offset_right = -8
		panel_box.offset_top = 6 + notch()
		panel_box.offset_bottom = -6
		if sb: sb.set_content_margin_all(14)
	else:
		panel_box.anchor_left = 0.5
		panel_box.anchor_right = 0.5
		panel_box.anchor_top = 0.5
		panel_box.anchor_bottom = 0.5
		panel_box.offset_left = -480
		panel_box.offset_right = 480
		var tall: bool = skin != null and skin.on()
		panel_box.offset_top = -322 if tall else -300
		panel_box.offset_bottom = 330 if tall else 290
		if sb: sb.set_content_margin_all(22)

## A phone held upright (most people hold it like that): the bottom row goes in two storeys, Sell above the big buttons,
## messages above that, and the catch card under the goal instead of beside it.
func upright() -> bool:
	return is_touch() and get_viewport_rect().size.y > get_viewport_rect().size.x

## Android draws the game behind the front camera: upright, what's at the top starts below it
func notch() -> float:
	if not upright(): return 0.0
	if OS.get_name() != "Android": return _sim_notch
	return DisplayServer.get_display_safe_area().position.y * get_viewport_rect().size.y / maxf(1.0, DisplayServer.window_get_size().y)

func _layout_upright() -> void:
	var up := upright()
	hud_col.position.y = 12 + notch()
	top_right.offset_top = 12 + notch()
	# (at the left over the big buttons: in the middle it would lie under the small pills beside the cast button)
	sell_btn.grow_horizontal = Control.GROW_DIRECTION_END if up else Control.GROW_DIRECTION_BOTH
	sell_btn.anchor_left = 0.0 if up else 0.5
	sell_btn.anchor_right = sell_btn.anchor_left
	sell_btn.offset_left = 14 if up else 0
	sell_btn.offset_right = sell_btn.offset_left
	sell_btn.offset_bottom = -140 if up else -16
	sell_btn.offset_top = sell_btn.offset_bottom
	toast_box.offset_bottom = -198 if up else -78
	card.offset_top = 134 + notch() if up else 62.0

func pill_box(light: bool, pad_h := 12, pad_v := 6) -> StyleBoxFlat:
	if skin.on(): return skin.pill_box(light, pad_h, pad_v)
	var sb := sbox(C_LIGHT if light else C_DARK, 999, 1, Color(1, 1, 1, 0.3) if light else Color(1, 1, 1, 0.06), 0, 5)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb

## small keyboard hint chip ("Tab", "Esc"); hidden on phones
func keycap(text: String) -> Control:
	var p := PanelContainer.new()
	var sb := sbox(Color("#e9e3d6"), 6, 1, Color("#d3ccbc"), 0)
	sb.content_margin_left = 5
	sb.content_margin_right = 5
	sb.content_margin_top = 0
	sb.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(lbl(text, 11, Color("#5b6d75")))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.visible = not is_touch()
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return p

## a clickable pill: [icon] text (+ optional badge); its keyboard key is in the tooltip
func pill_button(icon_name: String, text: String, key := "", light := true) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size.y = 40
	b.text = text
	b.add_theme_font_size_override("font_size", 14)
	var fc := C_TEXT if light else Color.WHITE
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fc)
	for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		b.add_theme_color_override(k, fc)
	if icon_name != "":
		b.icon = ph(icon_name)
		b.add_theme_constant_override("icon_max_width", 18)
		b.add_theme_constant_override("h_separation", 7)
	if key != "" and not is_touch(): b.tooltip_text = "%s  [%s]" % [text, key]
	var sb := pill_box(light, 13, 6)
	b.add_theme_stylebox_override("normal", sb)
	var hv := sb.duplicate()
	hv.bg_color = C_LIGHT_HOVER if light else C_DARK.lightened(0.1)
	hv.border_color = C_TEAL.lightened(0.45) if light else Color(1, 1, 1, 0.2)
	if skin.on():
		hv.bg_color = Color.WHITE if light else sb.bg_color.lightened(0.12)
		hv.border_color = skin.RIM
	b.add_theme_stylebox_override("hover", hv)
	var pr := sb.duplicate()
	pr.bg_color = C_NEUTRAL if light else C_DARK.darkened(0.2)
	b.add_theme_stylebox_override("pressed", pr)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var badge := PanelContainer.new()
	badge.name = "Badge"
	var bsb := sbox(Color("#e3735f"), 999, 0, Color.TRANSPARENT, 0)
	bsb.content_margin_left = 5
	bsb.content_margin_right = 5
	badge.add_theme_stylebox_override("panel", bsb)
	badge.add_child(lbl("", 11, Color.WHITE))
	badge.position = Vector2(-6, -7)
	badge.visible = false
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(badge)
	b.pressed.connect(func(): AudioManager.play_click())
	return b

func pill_text(b: Button, text: String) -> void:
	b.text = text

func pill_badge(b: Button, n: int) -> void:
	var bd: PanelContainer = b.get_node("Badge")
	bd.visible = n > 0
	(bd.get_child(0) as Label).text = str(n) if n < 100 else "99+"

func accent() -> Color:
	return VFData.BIOMES[VF.biome].accent

func money_str(n: float) -> String:
	return "$" + VF.fmt(n)

# ================================================================== build
func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new()
	# The game UI is built left-to-right. Phones set to Arabic (or any RTL language) would
	# otherwise mirror every container and anchor - the map even slid off-screen.
	# Arabic text that players type (names, comments, feedback) still shapes and reads RTL inside its line.
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	# The game's text is English: use English text rules everywhere, whatever the phone's language
	# (on Arabic phones, drawn text like the FishTok "+50%" sticker came out as "50%+").
	TranslationServer.set_locale("en")
	# text boxes follow what the player types: Arabic runs right-to-left, English left-to-right
	get_tree().node_added.connect(func(n: Node):
		if n is LineEdit or n is TextEdit: (n as Control).text_direction = Control.TEXT_DIRECTION_AUTO
		if ui_k > 1.01 and (n is Label or n is Button or n is RichTextLabel): _min_font.call_deferred(n))
	var font: Font = load("res://assets/third_party/fonts/Fredoka.ttf")
	if font.fallbacks.is_empty():
		font.fallbacks = [load("res://assets/third_party/fonts/Cairo.ttf")]   # Arabic glyphs (Fredoka has none)
	var fv := FontVariation.new()
	fv.base_font = font
	fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 500}     # (the axis by its tag: a plain "wght" key did nothing, and the game was drawn at the font's lightest for a year)
	th.default_font = fv
	th.set_color("font_color", "Label", C_TEXT)
	theme = th
	skin = load("res://scripts/vf/vf_skin.gd").new(self)      # the look of every box and button (1.1)
	var bg := ColorRect.new()
	bg.color = C_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE      # clicks must reach the water (tap to cast)
	add_child(bg)
	_build_stage()
	_build_hud()
	_build_card()
	_build_dock()
	_build_overlay()

func _build_stage() -> void:
	stage = load("res://scripts/vf/vf_stage.gd").new()
	add_child(stage)
	_click_through.call_deferred(stage)
	# sailing: takes presses that start on the boat (drag to sail) before _unhandled_input
	# below sees them; every other tap still casts
	sail = load("res://scripts/vf/vf_sail.gd").new()
	sail.setup(self, stage)
	add_child(sail)
	fx_layer = Control.new()
	fx_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fx_layer)

# every stage layer lets clicks fall through to _unhandled_input (tap the water to cast),
# except the merchant's hitbox
func _click_through(n: Node) -> void:
	if n is Control and n != stage.merchant_hit:
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		_click_through(c)

## a light box on the main screen: the wallet, the goal, the catch card, the gear
func hud_box(radius: int, pad: int, shadow: int, rim := Color(1, 1, 1, 0.3)) -> StyleBoxFlat:
	if skin.on(): return skin.hud_box(radius, pad, shadow)
	return sbox(C_LIGHT, radius, 1, rim, pad, shadow)

func _build_hud() -> void:
	# ---- top-left: who you are + what you have (dark glass = numbers)
	var col := VBoxContainer.new()
	col.position = Vector2(14, 12)
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	hud_row = row
	hud_col = col
	# level: XP ring around the number
	var lv := PanelContainer.new()
	lv.add_theme_stylebox_override("panel", pill_box(false, 6, 4))
	level_pill = lv
	var lvh := HBoxContainer.new()
	lvh.add_theme_constant_override("separation", 8)
	lv.add_child(lvh)
	xp_ring = Control.new()
	xp_ring.custom_minimum_size = Vector2(32, 32)
	xp_ring.draw.connect(_draw_xp_ring)
	xp_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lvh.add_child(xp_ring)
	var lvv := VBoxContainer.new()
	lvv.add_theme_constant_override("separation", -4)
	lvv.alignment = BoxContainer.ALIGNMENT_CENTER
	lvl_label = lbl("Lv 1", 16, Color.WHITE)
	xp_label = lbl("0 / 100 XP", 10, Color(1, 1, 1, 0.7))
	lvv.add_child(lvl_label)
	lvv.add_child(xp_label)
	lvh.add_child(lvv)
	var pad := Control.new()
	pad.custom_minimum_size.x = 4
	lvh.add_child(pad)
	row.add_child(lv)
	xp_bar = ProgressBar.new()            # kept for the ring's value; never shown
	xp_bar.visible = false
	add_child(xp_bar)
	# money
	var mp := PanelContainer.new()
	mp.add_theme_stylebox_override("panel", pill_box(false, 12, 6))
	mp.tooltip_text = "Money"
	var mh := HBoxContainer.new()
	mh.add_theme_constant_override("separation", 6)
	var coin := icon(ph("coins"), 18)
	coin.modulate = Color("#ffcf4a")
	mh.add_child(coin)
	money_label = lbl("$0", 16, Color.WHITE)
	mh.add_child(money_label)
	mp.add_child(mh)
	row.add_child(mp)
	# exotic fish wallet (click to open)
	wallet_btn = pill_button("diamond", "0", "", false)
	wallet_btn.tooltip_text = "Wallet: exotic fish, hooks and azure fish"
	wallet_btn.pressed.connect(_toggle_wallet)
	row.add_child(wallet_btn)
	prestige_label = lbl("P0", 15, Color("#ffcf4a"), 4)
	prestige_label.tooltip_text = "Prestige"
	prestige_label.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(prestige_label)
	# wallet popover
	wallet = PanelContainer.new()
	wallet.add_theme_stylebox_override("panel", hud_box(16, 12, 8, Color.WHITE))
	wallet.visible = false
	var wg := GridContainer.new()
	wg.columns = 3
	wg.add_theme_constant_override("h_separation", 18)
	wallet.add_child(wg)
	for k in ["gold", "emerald", "lava", "diamond", "azure"]:
		var h := HBoxContainer.new()
		h.add_child(icon(icon_for("exotic", k), 26))
		var l := lbl("0", 15)
		h.add_child(l)
		h.tooltip_text = VFData.EXOTICS[k].name
		exotic_labels[k] = l
		wg.add_child(h)
	var hk := HBoxContainer.new()
	hk.add_child(icon(icon_for("ui", "hooks"), 26))
	hooks_label = lbl("0", 15)
	hk.add_child(hooks_label)
	hk.tooltip_text = "Hooks (league currency)"
	wg.add_child(hk)
	col.add_child(wallet)
	# goal: one quiet line + thin progress, click to jump to it
	goal_box = PanelContainer.new()
	goal_box.add_theme_stylebox_override("panel", hud_box(14, 10, 6))
	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", 4)
	goal_label = lbl("", 13)
	goal_bar = ProgressBar.new()
	goal_bar.show_percentage = false
	goal_bar.custom_minimum_size = Vector2(230, 5)
	goal_bar.add_theme_stylebox_override("background", sbox(Color("#e2dccd"), 3, 0, Color.TRANSPARENT, 0))
	goal_bar.add_theme_stylebox_override("fill", sbox(C_GOLD, 3, 0, Color.TRANSPARENT, 0))
	gv.add_child(goal_label)
	gv.add_child(goal_bar)
	goal_box.add_child(gv)
	goal_box.mouse_filter = Control.MOUSE_FILTER_STOP
	goal_box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	goal_box.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: _open_goal())
	goal_box.tooltip_text = "Your next goal. Click to go there."
	col.add_child(goal_box)
	# active buffs: one small dark pill under the goal (hidden when nothing is active)
	boost_pill = PanelContainer.new()
	boost_pill.add_theme_stylebox_override("panel", pill_box(false, 10, 4))
	boost_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	boost_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 6)
	var bolt := icon(ph("lightning"), 14)
	bolt.modulate = Color("#ffcf4a")
	bh.add_child(bolt)
	boost_label = lbl("", 12, Color.WHITE)
	bh.add_child(boost_label)
	boost_pill.add_child(bh)
	col.add_child(boost_pill)

	# ---- top-right: where you can go (light glass = actions)
	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", 8)
	tr.anchor_left = 1.0
	tr.anchor_right = 1.0
	tr.offset_right = -14
	tr.offset_top = 12
	tr.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tr.alignment = BoxContainer.ALIGNMENT_END
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	top_right = tr
	phone_btn = pill_button("device-mobile", "Phone", "P")
	phone_btn.pressed.connect(_open_phone)
	tr.add_child(phone_btn)
	menu_btn = pill_button("dots-nine", "Menu", "Esc")
	menu_btn.pressed.connect(func(): _open_panel("menu"))
	tr.add_child(menu_btn)

func _draw_xp_ring() -> void:
	var c := xp_ring.size * 0.5
	var r := minf(c.x, c.y) - 3.0
	var k := clampf(xp_bar.value / maxf(1.0, xp_bar.max_value), 0.0, 1.0)
	xp_ring.draw_arc(c, r, 0, TAU, 40, Color(1, 1, 1, 0.18), 4.0, true)
	if k > 0.0:
		xp_ring.draw_arc(c, r, -PI / 2, -PI / 2 + TAU * k, 40, Color("#7ef0c6"), 4.0, true)
	xp_ring.draw_circle(c, r - 4.5, Color(1, 1, 1, 0.12))

func _toggle_wallet() -> void:
	wallet.visible = not wallet.visible

func _build_card() -> void:
	card = PanelContainer.new()
	card.add_theme_stylebox_override("panel", hud_box(18, 0, 8))
	card.anchor_left = 1.0
	card.anchor_right = 1.0
	card.offset_left = -314
	card.offset_right = -14
	card.offset_top = 62
	card.custom_minimum_size.x = 300
	card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(card)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 0)
	card.add_child(h)
	card_accent = ColorRect.new()
	card_accent.custom_minimum_size = Vector2(5, 0)
	h.add_child(card_accent)
	var mc := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + side, 10)
	mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(mc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	mc.add_child(v)
	card_title = lbl("", 16)
	v.add_child(card_title)
	card_body = VBoxContainer.new()
	card_body.add_theme_constant_override("separation", 2)
	v.add_child(card_body)
	toast_box = VBoxContainer.new()
	toast_box.anchor_left = 0.5
	toast_box.anchor_right = 0.5
	toast_box.anchor_top = 1.0
	toast_box.anchor_bottom = 1.0
	toast_box.offset_left = -230
	toast_box.offset_right = 230
	toast_box.offset_bottom = -78
	toast_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toast_box.add_theme_constant_override("separation", 4)
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_box)

func _show_card() -> void:
	if radio.listening: return
	if compact() and _banner_busy:             # phones: no room for both, the news goes first (_next_banner brings this back)
		_card_waits = true
		card.visible = false
		return
	var popping := not card.visible or card.modulate.a < 0.35
	var sb := card.get_theme_stylebox("panel") as StyleBoxFlat
	if sb: sb.bg_color.a = 1.0 if compact() else C_LIGHT.a       # (phones: it lies over the lane signs, they mustn't show through)
	card.modulate.a = 1.0
	card.visible = true
	if popping: v1.pop_card()
	if _card_tw: _card_tw.kill()
	_card_tw = card.create_tween()
	_card_tw.tween_interval(3.5 if compact() else 6.0)          # (phones: it covers more of the water)
	_card_tw.tween_property(card, "modulate:a", 0.0, 0.8)

var _bottom: HBoxContainer
var gear_box: HBoxContainer

func _build_dock() -> void:
	# ---- bottom-left: the three places you go all the time, big, with a picture and a word
	gear_box = HBoxContainer.new()
	gear_box.add_theme_constant_override("separation", 8)
	gear_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear_box.anchor_top = 1.0
	gear_box.anchor_bottom = 1.0
	gear_box.offset_left = 14
	gear_box.offset_bottom = -14
	gear_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(gear_box)
	for d in DOORS: gear_box.add_child(_door(d[0], d[1], d[2], d[3]))
	# ---- bottom-centre: sell (only when the hold has fish) + buffs
	sell_btn = btn("", C_GOLD.lightened(0.1), 16, 0)
	sell_btn.icon = ph("hand-coins")
	sell_btn.add_theme_constant_override("icon_max_width", 22)
	sell_btn.add_theme_color_override("icon_normal_color", Color.WHITE)
	sell_btn.add_theme_color_override("icon_hover_color", Color.WHITE)
	sell_btn.add_theme_color_override("icon_pressed_color", Color.WHITE)
	for st in ["normal", "hover", "pressed"]:
		if skin.on():
			var g: StyleBoxTexture = skin.gloss(Color("#f5a623").lightened(0.1 if st == "hover" else 0.0).darkened(0.1 if st == "pressed" else 0.0), 22, 5)
			sell_btn.add_theme_stylebox_override(st, skin._pad(g, 24, 7, 24, 12))
			continue
		var sb: StyleBoxFlat = sell_btn.get_theme_stylebox(st).duplicate()
		sb.set_corner_radius_all(999)
		sb.content_margin_left = 20
		sb.content_margin_right = 20
		sb.shadow_size = 8
		sb.shadow_color = C_SHADOW
		sell_btn.add_theme_stylebox_override(st, sb)
	sell_btn.custom_minimum_size.y = 48
	sell_btn.anchor_left = 0.5
	sell_btn.anchor_right = 0.5
	sell_btn.anchor_top = 1.0
	sell_btn.anchor_bottom = 1.0
	sell_btn.offset_bottom = -16
	sell_btn.grow_horizontal = Control.GROW_DIRECTION_BOTH
	sell_btn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	sell_btn.pressed.connect(_do_sell)
	sell_btn.tooltip_text = "Sell every fish in your hold  [E]"
	add_child(sell_btn)
	# ---- bottom-right: the cast button with a cooldown ring
	fish_btn = Button.new()
	fish_btn.focus_mode = Control.FOCUS_NONE
	fish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var fb := sbox(C_TEAL, 999, 3, Color(1, 1, 1, 0.75), 0, 8)
	if skin.on():
		fb.border_color = skin.RIM
		fb.set_border_width_all(4)
	fish_btn.add_theme_stylebox_override("normal", fb)
	var fbh := fb.duplicate()
	fbh.bg_color = C_TEAL.lightened(0.12)
	fish_btn.add_theme_stylebox_override("hover", fbh)
	var fbp := fb.duplicate()
	fbp.bg_color = C_TEAL.darkened(0.15)
	fish_btn.add_theme_stylebox_override("pressed", fbp)
	fish_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	fish_btn.icon = ph("fish")
	fish_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fish_btn.expand_icon = false
	fish_btn.add_theme_constant_override("icon_max_width", 34)
	fish_btn.custom_minimum_size = Vector2(82, 82)
	fish_btn.anchor_left = 1.0
	fish_btn.anchor_right = 1.0
	fish_btn.anchor_top = 1.0
	fish_btn.anchor_bottom = 1.0
	fish_btn.offset_left = -100
	fish_btn.offset_right = -18
	fish_btn.offset_top = -100
	fish_btn.offset_bottom = -18
	fish_btn.pressed.connect(_do_cast)
	fish_btn.button_down.connect(func(): _hold_btn = true)
	fish_btn.button_up.connect(func(): _hold_btn = false)
	fish_btn.tooltip_text = "Cast — or just tap the water. Hold to keep fishing  [Space]"
	add_child(fish_btn)
	cast_ring = Control.new()
	cast_ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cast_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cast_ring.draw.connect(_draw_cast_ring)
	fish_btn.add_child(cast_ring)
	# ---- the small pills left of the cast button, one above the other: what's playing, bait, Auto, the catch mode
	side_pills = VBoxContainer.new()
	side_pills.add_theme_constant_override("separation", 6)
	side_pills.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side_pills.anchor_left = 1.0
	side_pills.anchor_right = 1.0
	side_pills.anchor_top = 1.0
	side_pills.anchor_bottom = 1.0
	side_pills.offset_right = -112
	side_pills.offset_bottom = -39
	side_pills.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	side_pills.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(side_pills)
	bait_btn = pill_button("", "")
	bait_btn.icon = icon_for("bait", "Worms")
	bait_btn.add_theme_constant_override("icon_max_width", 24)
	bait_btn.add_theme_constant_override("h_separation", 6)
	bait_btn.pressed.connect(func(): AudioManager.play_click(); _open_panel("shop", "Bait"))
	bait_btn.visible = false
	add_side_pill(bait_btn)
	mode_pill = pill_button("hourglass-medium", "Relax")
	mode_pill.pressed.connect(func(): _set_catch_mode("relax" if VF.catch_mode == "reel" else "reel"))
	add_side_pill(mode_pill)
	_refresh_mode_pill()

## top: 0 for the highest place in the column
func add_side_pill(p: Control, at := -1) -> void:
	p.size_flags_horizontal = Control.SIZE_SHRINK_END
	side_pills.add_child(p)
	if at >= 0: side_pills.move_child(p, at)

func _set_catch_mode(m: String) -> void:
	VF.set_catch_mode(m)
	_refresh_mode_pill()
	if m == "reel":
		_toast("Reel it in! Win the mini-game for +%d%% fish and a %ss cooldown" % [int(round(VFData.MINIGAME_FISH_BONUS * 100.0)), str(VFData.MINIGAME_COOLDOWN)], "quest")
	else:
		_toast("Relax: cast and wait for the cooldown. Hold to keep fishing", "quest")

func _refresh_mode_pill() -> void:
	if mode_pill == null: return
	var reel: bool = VF.catch_mode == "reel"
	mode_pill.text = "Reel it in!" if reel else "Relax"
	mode_pill.icon = ph("lightning" if reel else "hourglass-medium")
	var fc := Color.WHITE if reel else C_TEXT
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		mode_pill.add_theme_color_override(k, fc)
	for st in ["normal", "hover", "pressed"]:
		var sb: StyleBoxFlat = pill_box(true, 13, 6)
		if reel: sb.bg_color = C_TEAL.lightened(0.1 if st == "hover" else 0.0).darkened(0.12 if st == "pressed" else 0.0)
		elif st == "hover": sb.bg_color = C_LIGHT_HOVER
		mode_pill.add_theme_stylebox_override(st, sb)
	mode_pill.tooltip_text = ("Catch mode: Reel it in! - play a quick mini-game after each bite: win for +%d%% fish, a %ss cooldown and better odds of a chest. Click for Relax." if reel
		else "Catch mode: Relax - cast and wait for the cooldown. Click for Reel it in! (mini-game: +%d%% fish, %ss cooldown, better chest odds)") % [int(round(VFData.MINIGAME_FISH_BONUS * 100.0)), str(VFData.MINIGAME_COOLDOWN)]

func _draw_cast_ring() -> void:
	var c := cast_ring.size * 0.5
	var r := minf(c.x, c.y) + 5.0
	var cd: float = VF.cur_cooldown()
	var left: float = VF.cooldown_left()
	if left > 0.0 and cd > 0.0:
		cast_ring.draw_arc(c, r, 0, TAU, 48, Color(1, 1, 1, 0.35), 5.0, true)
		cast_ring.draw_arc(c, r, -PI / 2, -PI / 2 + TAU * (1.0 - left / cd), 48, Color.WHITE, 5.0, true)
	else:
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 640.0)
		cast_ring.draw_arc(c, r + pulse * 2.0, 0, TAU, 48, Color(1, 1, 1, 0.22 + 0.2 * pulse), 2.5, true)

## the places you go all the time: [panel, word, picture (assets/vf/ui/menu), key]
const DOORS := [["shop", "Shop", "shop", "1"], ["biomes", "Map", "map", "2"], ["inventory", "Fish Book", "fish_book", "Tab"]]

func _door(kind: String, word: String, pic: String, key: String) -> Button:
	var b := pill_button("", word, key)          # (a pill's colours and its badge)
	var t: Texture2D = icon_for("ui", "menu/" + pic)
	if t:                                        # (the picture without its empty edges)
		var at := AtlasTexture.new()
		at.atlas = t
		var img := t.get_image()
		if img.is_compressed(): img.decompress()
		var u := img.get_used_rect()
		var side := maxi(u.size.x, u.size.y)      # (square, so the three words sit on one line)
		at.region = Rect2(u.get_center() - Vector2i(side, side) / 2, Vector2(side, side))
		b.icon = at
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.add_theme_constant_override("icon_max_width", 64)
	b.add_theme_constant_override("h_separation", 0)
	b.add_theme_font_size_override("font_size", 16)
	if skin.on(): b.add_theme_font_override("font", skin.bold())
	for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]: b.add_theme_color_override(k, Color.WHITE)
	for st in ["normal", "hover", "pressed"]:
		var sb: StyleBoxFlat = b.get_theme_stylebox(st).duplicate()
		sb.set_corner_radius_all(20)
		sb.set_content_margin_all(5)
		b.add_theme_stylebox_override(st, sb)
	b.custom_minimum_size = Vector2(92, 92)
	b.pressed.connect(func(): AudioManager.play_click(); _open_panel(kind))
	doors[kind] = b
	return b

## something in the Shop you could buy right now and don't have: the next boat, or a better rod
func _shop_news() -> int:
	var n := 0
	var nb: String = VF.next_boat()
	if nb != "" and VF.level >= VFData.BOATS[nb].level and VF.money >= VFData.BOATS[nb].cost: n += 1
	var best := 0.0
	for r in VF.owned_rods: best = maxf(best, float(VFData.RODS[r].get("cost", 0)))
	for r in VFData.ROD_ORDER:
		var d: Dictionary = VFData.RODS[r]
		if not VFData.is_exclusive_rod(r) and not (r in VF.owned_rods) and d.cost > best and d.cost <= VF.money and VF.level >= d.level: n += 1
	return n

func _build_overlay() -> void:
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.visible = false
	add_child(overlay)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.1, 0.14, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: _close_panel())
	overlay.add_child(dim)
	var p := PanelContainer.new()
	var psb := sbox(Color(C_PANEL, 0.97), 26, 1, Color.WHITE, 22, 28)
	psb.shadow_offset = Vector2(0, 10)
	p.add_theme_stylebox_override("panel", psb)
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = -480
	p.offset_right = 480
	p.offset_top = -300
	p.offset_bottom = 290
	overlay.add_child(p)
	panel_box = p
	_layout_panel()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	panel_back = pill_button("caret-left", "Menu", "", true)
	panel_back.pressed.connect(func(): _open_panel("menu"))
	head.add_child(panel_back)
	panel_title = lbl("", 26, C_TEXT)
	panel_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(panel_title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var close := pill_button("x", "Close", "Esc", true)
	close.pressed.connect(_close_panel)
	head.add_child(close)
	panel_close = close
	v.add_child(head)
	skin.build(head)
	tabs_track = PanelContainer.new()
	tabs_track.add_theme_stylebox_override("panel", sbox(Color("#e8e1d2"), 999, 0, Color.TRANSPARENT, 4))
	tabs_track.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel_tabs = VBoxContainer.new()                 # rows of tabs: a second one when they don't fit across (the Shop on a phone)
	panel_tabs.add_theme_constant_override("separation", 2)
	tabs_track.add_child(panel_tabs)
	v.add_child(tabs_track)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	panel_scroll = scroll
	panel_body = VBoxContainer.new()
	panel_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_body.add_theme_constant_override("separation", 8)
	scroll.add_child(panel_body)

# ================================================================== stage
func _apply_biome() -> void:
	stage.set_biome(VF.biome)
	stage.set_boat(VF.current_boat() if VF.current_boat() != "" else "Rowboat")
	AudioManager.music_place(VF.biome, stage.night_music())
	card_accent.color = accent()

# ================================================================ actions
## the Derby or Today's Five is on, also between its rounds
func in_run() -> bool:
	return (derby != null and derby.running) or (five != null and five.running)

## auto: an auto-fish cast (vf_idle_ui): always a Relax cast, no mini-game
func _do_cast(auto := false) -> void:
	if in_run(): return                            # (a Derby run brings its own fish, round after round)
	if sail.busy() or minigame != null or _reel_card != null or Time.get_ticks_msec() < _reel_wait_until: return  # not while steering, between biomes or reeling
	var why: String = VF.can_cast()
	if why == "cooldown":
		return
	if why != "":
		_toast(why, "warn")
		return
	AudioManager.play_cast()
	var cast_start := Time.get_ticks_msec()
	VF._last_cast_ms = cast_start              # cooldown starts the moment you cast
	var rival: bool = not auto and VF.gerald_due() and not overlay.visible and not _phone_open()    # Gerald bites in either mode
	var reel: bool = (VF.catch_mode == "reel" or rival) and not auto
	if reel: _reel_wait_until = cast_start + 3000
	stage.cast(func():
		AudioManager.play_splash()
		world.cast_landed(reel and rival)      # in a hot spot? (vf_world.gd; an outlaw's bite isn't a catch, the spot waits)
		if reel:
			_reel_wait_until = 0
			_start_minigame(cast_start, rival)
			return
		VF._last_cast_ms = -100000
		VF.auto_cast = auto
		VF.cast()
		VF.auto_cast = false
		VF._last_cast_ms = cast_start)         # keep counting from the cast, not the catch

## "Reel it in!" mode: the fish bites -> mini-game (vf_minigame.gd) -> VF.cast_reel(won).
## With a panel or the phone open there's no mini-game, just the normal catch.
func _start_minigame(cast_start: int, rival := false) -> void:
	if overlay.visible or _phone_open():
		VF.cast_reel(false, cast_start)
		return
	var script: GDScript = load("res://scripts/vf/vf_minigame.gd")
	var mg: Control = script.new()
	if rival:
		mg.setup_rival(self)
		mg.resolved.connect(func(won: bool): fun.rival_result(mg, won))
	else:
		var biter: Array = script.pick_biter()
		mg.setup(self, biter[0], biter[1])
		mg.resolved.connect(func(won: bool):
			_reel_ask = VF.reel_rounds == VFData.ROOKIE_ROUNDS      # (it's been counted: the last easy round ends with a question, after the catch)
			VF.cast_reel(won, cast_start, String(biter[0])))        # (won: the one you fought is in the catch)
	mg.tree_exited.connect(func():
		if minigame == mg: minigame = null
		if is_instance_valid(stage): stage.reel_in())   # the catch comes in once the card closes
	minigame = mg
	add_child(mg)

func _do_sell() -> void:
	v1.stop_hold()                             # (the last catch may still be counting up)
	var earned: int = VF.sell_all()
	if earned > 0 and VF.tutorial == 1:
		_coach_next(2)
	if earned > 0:
		AudioManager.play_success()
		_float_text("+%s" % money_str(earned), sell_btn.get_global_rect().get_center() + Vector2(0, -40), C_GOLD)
		v1.coins_to_wallet(sell_btn.get_global_rect().get_center(), earned)

func _on_trip(res: Dictionary) -> void:
	_hold_waits += 1                             # (the Sell button counts these once they've landed)
	if is_instance_valid(minigame):              # (the mini-game has its own ending: the fish comes in after it)
		await minigame.tree_exited
	var landing: float = stage.show_catch(res)
	stage.react_trip(res)                        # fisher cheers / dances / facepalms after reeling in
	if VF.tutorial == 0:
		_coach_next(1)
	if landing > 0.0:
		await get_tree().create_timer(landing).timeout
	_reveal_trip(res)

## the fish is on deck: the catch card and the news
func _reveal_trip(res: Dictionary) -> void:
	_hold_waits = maxi(0, _hold_waits - 1)
	v1.fish_to_hold(res)
	_show_catch(res)
	sizes.news(res)
	if int(res.get("count", 0)) > 1:
		_float_text("+%s" % VF.commas(res.count), stage.deck_screen() + Vector2(0, -44), Color.WHITE)
	for f in res.get("new_species", []):
		_banner("New fish discovered!", "%s  ·  %d / %d in your collection" % [f, VF.discovered.size(), VFData.FISH_ORDER.size()],
			icon_for("fish", f), Color("#2f8f9e"))
		stage.burst("sparkle", stage._bobber)
	if int(res.get("order_pay", 0)) > 0:           # the merchant's order is filled (VF._order_catch)
		var o: Dictionary = VF.order
		_banner("Order filled!", "%s\n+%s and %d Event Stars" % [VF.order_text(o), money_str(int(res.order_pay)), VFData.ORDER_STARS],
			icon_for("fish", String(o.get("fish", ""))), C_GOLD)
		AudioManager.play_success()
		tok_react("order", {"fish": String(o.get("fish", "Cod")), "n": int(o.get("goal", 1)), "biome": String(o.get("biome", VF.biome))})
	elif not (res.get("order", []) as Array).is_empty():
		_float_text("Order %s/%s" % [VF.commas(int(res.order[0])), VF.commas(int(res.order[1]))], stage.deck_screen() + Vector2(0, -78), C_GOLD)
	if int(res.get("lucky", 0)) > 0:
		_float_text("Lucky splash!  +%s" % money_str(res.lucky), stage.bobber_screen() + Vector2(0, -70), C_GOLD)
		stage.burst("sparkle", stage._bobber)
		AudioManager.play_strike()
	if not res.chest.is_empty():
		AudioManager.play_strike()
		stage.burst("sparkle", stage._bobber)
	if res.pet != "":
		AudioManager.play_success()
		stage.burst("magic", stage._bobber)
	if _reel_ask: get_tree().create_timer(1.3).timeout.connect(_ask_reel)    # (a moment to see what you caught)

func _on_level_up(new_level: int, reward: int) -> void:
	AudioManager.play_levelup()
	stage.burst("confetti", stage.boat.position + stage.boat.pivot_offset)
	# a pill that pops in at the top-centre, then floats away
	var p := PanelContainer.new()
	var sb := sbox(Color(C_TEAL, 0.95), 999, 3, Color.WHITE, 0, 14)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	var star := icon(ph("star"), 26)
	star.modulate = Color("#ffcf4a")
	h.add_child(star)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -6)
	v.add_child(lbl("LEVEL UP", 13, Color(1, 1, 1, 0.8)))
	v.add_child(lbl("Level %s" % VF.commas(new_level), 28, Color.WHITE))
	h.add_child(v)
	if reward > 0:
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", pill_box(true, 10, 3))
		chip.add_child(lbl("+" + money_str(reward), 15, C_GOOD))
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(chip)
	p.add_child(h)
	fx_layer.add_child(p)
	await get_tree().process_frame
	if not is_instance_valid(p): return
	var vs := size                             # (the game's own area: with the phone docked that's not the whole window)
	p.pivot_offset = p.size * 0.5
	p.position = Vector2((vs.x - p.size.x) * 0.5, vs.y * (0.3 if upright() else 0.2))       # (upright: under the catch card)
	p.scale = Vector2(0.6, 0.6)
	var tw := p.create_tween()
	tw.tween_property(p, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.2)
	tw.tween_property(p, "position:y", p.position.y - 30, 0.6)
	tw.parallel().tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)

func _float_text(text: String, at: Vector2, color: Color) -> void:
	var l := lbl(text, 22, color, 6)
	l.position = at - Vector2(40, 0)
	fx_layer.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", at.y - 50, 1.0)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 1.0)
	tw.tween_callback(l.queue_free)

func _toast(text: String, kind: String) -> void:
	if launcher_open(): return
	var colors := {"warn": Color("#b45309"), "pet": Color("#be185d"), "unlock": Color("#7c3aed"), "quest": Color("#0f766e"),
		"prestige": Color("#1d4ed8"), "buy": Color("#15803d")}
	var p := PanelContainer.new()
	var sb := pill_box(false, 16, 7)
	sb.bg_color = Color(Color(colors.get(kind, Color("#334155"))).lerp(Color("#123a44"), 0.45), 0.84)
	p.add_theme_stylebox_override("panel", sb)
	var tl := lbl(text, 14, Color.WHITE)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(tl)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	toast_box.add_child(p)
	var room := minf(440.0, size.x - 40.0) if upright() else size.x - 2.0 * ((doors["inventory"] as Control).get_global_rect().end.x - global_position.x + 28.0)      # (between the buttons: a long one wraps)
	if tl.get_minimum_size().x > room:
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.custom_minimum_size.x = room
	while toast_box.get_child_count() > 3:
		toast_box.get_child(0).free()
	var tw := p.create_tween()
	tw.tween_interval(maxf(3.0, text.length() * 0.055))                    # (time to read it)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)

# ============================================================ charm & chest banners
## 1.1: every charm you get gets a banner (its tier, and how close the next one is), and so does a chest that wasn't
## from your own cast (a worker's, the Pearl Shop's, a reward's: the catch card shows a cast's). The onboarding's
## banner queue shows them, one at a time.

## VF.charms_found: charms came in (kind -> how many); chest: the chest they came from ("" for none)
func _on_charms_found(got: Dictionary, chest: String) -> void:
	if launcher_open(): return
	var cap: int = VFData.charm_tier_cap(VF.prestige)
	for id in got:
		var n := int(VF.charms.get(id, 0))
		var t: int = VF.charm_tier(id)
		var before: int = mini(int((sqrt(8.0 * (n - int(got[id])) + 1.0) - 1.0) / 2.0), cap)
		var line := ""
		if t >= cap: line = "Maxed: tier %d of %d!" % [t, cap]
		elif t > before: line = "Tier %d!  %s per tier" % [t, VFData.CHARMS[id].desc]
		else: line = "Tier %d  ·  %d of %d to tier %d" % [t, n - t * (t + 1) / 2, t + 1, t + 1]
		line += "
All your charms: %s / %s%s" % [VF.commas(VF.charms_total()), VF.commas(VFData.charm_total_cap(VF.prestige)),
			("  ·  from a %s chest" % chest.capitalize()) if chest != "" else ""]
		_banner("+%d %s" % [int(got[id]), VFData.CHARMS[id].name if int(got[id]) == 1 else VFData.CHARMS[id].name + "s"], line,
			icon_for("charm", id), Color("#8b5cf6"))

## VF.chest_found: a chest opened that wasn't from your own cast. from: worker | reward
func _on_chest_found(out: Dictionary, from: String) -> void:
	if launcher_open(): return
	var items: Dictionary = out.get("items", {})
	if not (items.get("charms", {}) as Dictionary).is_empty(): return      # (the charm's own banner says it)
	var what: String = VF.chest_text(out)
	if from == "worker": what += "
Your worker fished it up"
	_banner("%s chest!" % String(out.get("tier", "")).capitalize(), what, icon_for("chest", String(out.get("tier", "common"))), C_GOLD)

# ============================================================ catch card
func _clear(node: Node) -> void:
	for c in node.get_children():
		c.queue_free()

func _card_intro() -> void:
	if VF.tutorial < 99:
		card.visible = false    # the coach's bubble is all there is to read in the first minute; the first catch card follows
		return
	_show_card()
	card_title.text = "Welcome, %s!" % VF.player_name
	_clear(card_body)
	var guide := "The full guide is in the Menu." if is_touch() else "Press G for the full guide."
	for t in [guide, "Finish the goals under your level for rewards."]:
		var l := lbl("• " + t, 14, C_MUTED)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 320
		card_body.add_child(l)

func _show_catch(res: Dictionary) -> void:
	_show_card()
	card_accent.color = accent()
	card_title.text = "You caught %d fish!" % res.count if res.count > 0 else "Nothing bit this time..."
	_clear(card_body)
	var quip: String = fun.catch_line(res)
	if not (res.get("size", {}) as Dictionary).is_empty(): card_body.add_child(sizes.row(res.size))
	elif quip != "": card_body.add_child(lbl(quip, 13, C_MUTED))
	var names: Array = res.fish.keys()
	names.sort_custom(func(a, b): return VFData.FISH[a].price > VFData.FISH[b].price)
	if compact(): names = names.slice(0, 3)                  # (phones: the best three)
	for f in names:
		var row := HBoxContainer.new()
		row.add_child(icon(icon_for("fish", f), 34))
		row.add_child(lbl("%s × %s" % [f, VF.commas(res.fish[f])], 15))
		var val := lbl(money_str(res.fish[f] * VF.fish_price(f) * VF.sell_mult()), 13, C_GOLD if VF.is_trending(f) else C_MUTED)
		val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(val)
		card_body.add_child(row)
	if res.xp > 0: card_body.add_child(lbl("+%s XP" % VF.commas(res.xp), 14, C_GOOD))
	if res.get("reel", "") == "win":
		card_body.add_child(lbl("Reeled it in!  +%d%% fish" % int(round(VFData.MINIGAME_FISH_BONUS * 100.0)), 14, C_TEAL))
	elif res.get("reel", "") == "lose":
		card_body.add_child(lbl("It got away... normal catch", 13, C_MUTED))
	if String(res.get("spot", "")) != "":          # a hot spot (vf_world.gd)
		var bull := ""
		if res.get("bull", false): bull = "  ·  bullseye!" if int(res.get("streak", 0)) < 2 else "  ·  bullseye x%d!" % int(res.streak)
		card_body.add_child(lbl("Hot spot: %s%s" % [VFData.SPOTS[res.spot].name, bull], 13, C_TEAL))
	if not res.chest.is_empty():
		var c: Dictionary = res.chest
		var row := HBoxContainer.new()
		row.add_child(icon(icon_for("chest", c.tier), 40))
		var txt := "%s chest!" % String(c.tier).capitalize()
		var bits := []
		for k in c.items:
			if k == "charms":
				for ch in c.items.charms:
					bits.append("%d %s" % [c.items.charms[ch], VFData.CHARMS[ch].name])
			elif k == "money": bits.append(money_str(c.items[k]))
			elif k == "xp": bits.append("%s XP" % VF.fmt(c.items[k]))
			else: bits.append("%d %s" % [c.items[k], VFData.EXOTICS[k].name])
		var l := lbl(txt + "  " + ", ".join(bits), 14, C_GOLD)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 220
		row.add_child(l)
		card_body.add_child(row)
	if res.pet != "":
		var row := HBoxContainer.new()
		row.add_child(icon(icon_for("pet", res.pet), 40))
		row.add_child(lbl("You found a %s!" % res.pet, 15, Color("#c0367a")))
		card_body.add_child(row)
	if res.bait_used != "" and not compact():                 # (phones: the bait chip says it)
		card_body.add_child(lbl("%s left: %s" % [res.bait_used, VF.commas(int(VF.bait_stock.get(res.bait_used, 0)))], 12, C_MUTED))

# ================================================================ refresh
func _refresh() -> void:
	if mode_pill and mode_pill.text != ("Reel it in!" if VF.catch_mode == "reel" else "Relax"):
		_refresh_mode_pill()             # catch mode changed by a loaded / cloud save
	_refresh_hold()
	if v1 == null or not v1.money_rolling(): money_label.text = money_str(VF.money)    # (a sale's coins roll it up)
	for k in exotic_labels:
		exotic_labels[k].text = VF.fmt(VF.exotics.get(k, 0))
	hooks_label.text = str(VF.hooks)
	pill_text(wallet_btn, VF.fmt(VF.exotics.gold + VF.exotics.emerald + VF.exotics.lava + VF.exotics.diamond))
	wallet_btn.visible = VF.exotics.gold + VF.exotics.emerald + VF.exotics.lava + VF.exotics.diamond + VF.hooks > 0
	prestige_label.text = "P%d" % VF.prestige
	prestige_label.visible = VF.prestige > 0
	level_pill.tooltip_text = "Your level. Fish to earn XP." + ("\nBeginner's Luck: ×%.1f XP until level %d" % [VF.beginner_mult(), VFData.BEGINNER_END] if VF.beginner_mult() > 1.0 else "")
	pill_badge(doors.shop, _shop_news() if VF.tutorial >= 99 else 0)
	doors.shop.tooltip_text = "Rods, bait, boats and more  [1]" + ("" if VF.rod_usable() else "\nYour rod doesn't work in %s!" % VF.biome)
	doors.biomes.tooltip_text = "You're in %s. Travel to other waters  [2]" % VF.biome
	bait_btn.visible = VF.has_bait() or VF.bait_stock.values().any(func(n): return int(n) > 0) or int(VF.stats.get("bait_casts", 0)) > 0
	bait_btn.icon = icon_for("bait", VF.bait) if VF.has_bait() else icon_for("bait", "Worms")
	bait_btn.text = ("×%s" % VF.fmt(VF.bait_stock[VF.bait])) if VF.has_bait() else "No bait"
	bait_btn.tooltip_text = ("%s: %s left" % [VF.bait, VF.commas(int(VF.bait_stock[VF.bait]))] if VF.has_bait() else "No bait on the hook") + "\nClick to buy or change bait"
	mode_pill.visible = VF.tutorial >= 99           # (one thing at a time)
	phone_btn.visible = unlocked("phone")
	_refresh_goal()
	_apply_biome()
	stage.set_rod(VF.rod)
	_refresh_boosts()
	if overlay.visible and _panel_kind != "account":   # the account forms keep their typing focus
		_render_panel()

## your level and the hold (the Sell button): all that crew trips change, so they refresh just this
func _refresh_hold() -> void:
	lvl_label.text = "Lv %s" % VF.commas(VF.level)
	var need: int = VF.xp_to_next()
	xp_bar.max_value = maxf(1.0, need)
	xp_bar.value = VF.xp
	xp_label.text = "%s / %s XP" % [VF.fmt(VF.xp), VF.fmt(need)]
	xp_ring.queue_redraw()
	var inv: int = VF.inventory_value()
	var nfish := 0
	for f in VF.inventory: nfish += int(VF.inventory[f])
	if _hold_waits == 0 and not v1.hold_rolling(): show_hold(nfish, inv)

var _hold_waits := 0                         # catches still in the air: the Sell button doesn't know them yet
var hold_shown := [0, 0]                     # what it says: [fish, money]

func show_hold(n: int, worth: int) -> void:
	hold_shown = [n, worth]
	sell_btn.text = "Sell %s fish  ·  %s" % [VF.commas(n), money_str(worth)]
	sell_btn.visible = worth > 0
	sell_btn.reset_size()

## The cheapest useful purchase you can't afford yet (next rod or boat),
## mirroring the Prestige 0 Guide's buying order.
func _refresh_goal() -> void:
	var sg: Dictionary = VF.current_goal()
	if not sg.is_empty():
		goal_box.visible = true
		_goal = {"starter": true, "goal": sg}
		var prog: int = mini(VF.goal_progress(sg), int(sg.goal))
		goal_label.text = "%s   %s/%s" % [sg.text, VF.commas(prog), VF.commas(sg.goal)]
		goal_box.tooltip_text = "Reward: %s. Click to go there." % VF.goal_reward_text(sg.reward)
		goal_bar.max_value = sg.goal
		goal_bar.value = prog
		return
	var best := {}
	for r in VFData.ROD_ORDER:
		var d: Dictionary = VFData.RODS[r]
		if r in VF.owned_rods or VFData.is_exclusive_rod(r) or VF.level < d.level: continue
		if d.cost > VF.money:
			best = {"name": r, "cost": d.cost, "panel": ["shop", "Rods"]}
			break
	var nb: String = VF.next_boat()
	if nb != "" and VF.level >= VFData.BOATS[nb].level and VFData.BOATS[nb].cost > VF.money:
		if best.is_empty() or VFData.BOATS[nb].cost < best.cost:
			best = {"name": nb, "cost": VFData.BOATS[nb].cost, "panel": ["shop", "Boats"]}
	if best.is_empty():
		goal_box.visible = false
		return
	goal_box.visible = true
	_goal = best
	var have: float = VF.money + VF.inventory_value()
	goal_label.text = "Next: %s   %s / %s" % [best.name, money_str(have), money_str(best.cost)]
	goal_bar.max_value = best.cost
	goal_bar.value = minf(have, best.cost)

func _open_goal() -> void:
	if _goal.is_empty(): return
	if _goal.get("starter", false):
		match String(_goal.goal.stat):
			"rods": _open_panel("shop", "Rods")
			"boats": _open_panel("shop", "Boats")
			"bait_casts": _open_panel("shop", "Bait")
			"species": _open_panel("inventory")
			"sells": _do_sell()
			"crews": _open_panel("fleet")
			_: _open_panel("guide", "Basics")
		return
	_open_panel(_goal.panel[0], _goal.panel[1])

func _refresh_boosts() -> void:
	var names := []
	var tips := []
	for k in ["fish", "treasure", "worker"]:
		if VF.is_boost_active(k):
			names.append(k.capitalize())
			tips.append("%s boost: %s left" % [k.capitalize(), _clock(VF.boost_left(k))])
	if Time.get_unix_time_from_system() < VF.personal_until:
		names.append("Personal")
		tips.append("Personal booster: %s left" % _clock(VF.personal_until - Time.get_unix_time_from_system()))
	if VF.money2x_left() > 0.0:
		names.append("x2 Money")
		tips.append("Double Money: %s left" % _clock(VF.money2x_left()))
	if VF.shiny_lure > 0:
		names.append("Shiny Lure %d" % VF.shiny_lure)
		tips.append("Shiny Lure: shiny fish 3x as often for %d more catches" % VF.shiny_lure)
	boost_label.text = "  ·  ".join(names)
	boost_pill.visible = not names.is_empty()
	boost_label.tooltip_text = "
".join(tips) if tips else "Average fish per cast with your current setup"
	boost_label.mouse_filter = Control.MOUSE_FILTER_STOP

func _clock(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]

func _avg_fish() -> float:
	var r: Dictionary = VFData.RODS[VF.rod]
	var v: float = (r.min + r.max) / 2.0 * VF.fish_catch_mult() + VF.boats_owned
	if VF.has_bait(): v += round(float(VFData.BAITS[VF.bait].get("fish", 0)) * VF.bait_eff())
	return v * VFData.BIOMES[VF.biome].catch_rate * float(r.get("biome_mult", {}).get(VF.biome, 1.0)) * VF.booster_buff()

# ================================================================= panels
const PANEL_TABS := {
	"shop": ["Rods", "Bait", "Boats", "Fleet", "Upgrades", "Boosts", "Hats", "Pearls"],
	"events": ["Events", "Event Shop"],
	"inventory": ["Fish", "Finds", "Shiny", "Event fish", "Aquarium"],
	"prestige": ["Prestige", "Shop", "Guide"],
	"quests": ["Quests", "Calendar", "Spin", "Today's Five"],
	"leaderboard": ["Top fishers", "Derby"],
	"guide": VFGuide.TAB_ORDER,
}
const STORE_TABS := [["Pearl Shop", "Pearl Shop"], ["Packs", "Packs"], ["Pearls", "Get Pearls"], ["Free", "Free"]]   # the Shop's Pearls tab: [vf_v1_ui tab, its name here]
var store_tab := "Pearl Shop"

## Panels that live inside another one now (1.1): the Shop has the boosts, the fleet and the Store; Quests has the daily
## rewards; the Fish Book has the aquarium; the leaderboard has a panel of its own. Old links (HUD pills, the phone,
## goals, hotkeys, the launcher) land in the right place. -> [kind, tab]
func _panel_home(kind: String, tab: String) -> Array:
	match kind:
		"shop": if tab in ["Special", "League"]: return ["shop", "Upgrades"]
		"boosts": return ["shop", "Boosts"]
		"fleet": return ["shop", "Fleet"]
		"store":
			for st in STORE_TABS: if st[0] == tab: store_tab = tab
			return ["shop", "Pearls"]
		"daily": return ["quests", tab if tab in ["Calendar", "Spin"] else "Calendar"]
		"aquarium": return ["inventory", "Aquarium"]
		"account": return ["leaderboard", "Top fishers"] if tab == "Leaderboard" else ["account", "Account"]
	return [kind, tab]

## Places turn up one at a time, so a newcomer has a handful of things to look at and not thirty. (Only hidden from the
## Menu, the top row and the Shop's tabs: a link, a goal or a key still opens them.) -> [level, news title, news text]
## Levels go by fast at first (level 7 takes about 3 minutes, 10 about 7), so they leave a minute or two between new things.
const UNLOCKS := {
	"quests": [3, "", ""],                    # (vf_idle_ui.gd has the news for this one, and for Fleet)
	"Today's Five": [6, "Today's Five!", "Five fish, one go a day, the same for everyone. Tap Daily, top right"],
	"phone": [7, "Your phone buzzed!", "It's FishTok. It's always FishTok. Tap Phone, top right"],
	"Fleet": [5, "", ""],
	"achievements": [9, "Achievements!", "Goals, jokes and a few Pearls: they're in the Menu"],
	"Hats": [11, "Hats!", "The Shop sells hats now. They do nothing. You need one"],
	"Upgrades": [10, "", ""],
	"Boosts": [10, "", ""],
	"events": [12, "Events!", "Something odd happens every 10 minutes of fishing: see the Menu"],
	"derby": [14, "The Fishing Derby!", "3 minutes, same rules for everyone. It's in the Menu"],
	"Pearls": [16, "", ""],
	"charms": [20, "Charms!", "Good chests have charms in them now: see the Menu"],
	"pets": [25, "", ""],
	"prestige": [30, "Prestige", "One day you can start over, stronger. The Menu says how"],
}

func unlocked(what: String) -> bool:
	if not UNLOCKS.has(what) or VF.prestige > 0 or VF.level >= int(UNLOCKS[what][0]): return true
	match what:                                   # (or you already have some)
		"pets": return not VF.pets.is_empty()
		"Pearls": return VF.pearls > 0
		"events": return VF.stars > 0
		"Boosts": return VF.exotics.gold + VF.exotics.emerald > 0
	return false

## a new place: say so once, on the way up
func _on_unlock_level(lvl: int) -> void:
	if VF.prestige > 0: return
	for k in UNLOCKS:
		var u: Array = UNLOCKS[k]
		if int(u[0]) != lvl or u[1] == "": continue
		var pic: Texture2D = icon_for("ui", "menu/" + skin.ICONS[k]) if skin.ICONS.has(k) else ph("device-mobile" if k == "phone" else "storefront")
		_banner(u[1], u[2], pic, MENU_COLORS.get(k, C_TEAL))

func _tabs_of(kind: String) -> Array:
	return PANEL_TABS[kind].filter(func(t): return t == _panel_tab or unlocked(t))

func _open_panel(kind: String, tab: String = "") -> void:
	var home: Array = _panel_home(kind, tab)
	kind = home[0]
	tab = home[1]
	if VF.tutorial == 2 and kind == "shop":
		_coach_next(3)
	if kind == "shop": Backend.count_once("shop")       # (the anonymous count: has this player ever opened the Shop)
	var opening := not overlay.visible
	var fresh := opening or kind != _panel_kind or (tab != "" and tab != _panel_tab)
	_panel_kind = kind
	_panel_tab = tab if tab != "" else (PANEL_TABS[kind][0] if PANEL_TABS.has(kind) else "")
	overlay.visible = true
	if launcher_open(): move_child(overlay, get_child_count() - 1)    # over the title screen
	_render_panel()
	if fresh: panel_scroll.scroll_vertical = 0      # (another panel starts at its top, not where the Menu was scrolled to)
	if opening: v1.pop_panel()

func _close_panel() -> void:
	if VF.tutorial == 3 and _panel_kind == "shop":
		_coach_next(4)
	overlay.visible = false
	_panel_kind = ""

func _render_panel() -> void:
	_clear(panel_tabs)
	_clear(panel_body)
	var titles := {"inventory": "Fish Book", "shop": "Shop", "biomes": "Map", "charms": "Charms", "pets": "Pets",
		"boosts": "Boosts", "quests": "Quests & Daily", "prestige": "Prestige", "stats": "Buffs & Odds", "guide": "Guide", "settings": "Settings", "update": "Updates", "menu": "Menu", "account": "Account",
		"store": "Store", "events": "Events", "fleet": "Fleet", "daily": "Daily Rewards", "radio": "Radio", "wanted": "Wanted",
		"achievements": "Achievements", "aquarium": "Aquarium", "derby": "Fishing Derby", "leaderboard": "Leaderboard",
		"party": "Fish with friends", "story": "The Story"}
	panel_title.text = titles.get(_panel_kind, "")
	skin.frame()
	var new_look: bool = skin.on()
	if PANEL_TABS.has(_panel_kind):
		var tabs: Array = _tabs_of(_panel_kind)
		var font: Font = get_theme_default_font()
		var widths := tabs.map(func(t): return maxf(86.0, font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 16.0) + 2.0)
		if new_look: widths = tabs.map(func(t): return maxf(92.0, skin.bold().get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 28.0) + 8.0)
		var room := maxf(300.0, (size.x - 16.0 - 28.0 if compact() else 916.0) - 8.0)
		var per_row := tabs.size()
		var total: float = widths.reduce(func(a, w): return a + w, 0.0)
		if total > room:                                 # two rows (or more), evenly split
			per_row = ceili(tabs.size() / ceilf(total / room))
		var radius := 999 if per_row >= tabs.size() else 20
		tabs_track.add_theme_stylebox_override("panel", StyleBoxEmpty.new() if new_look else sbox(Color("#e8e1d2"), radius, 0, Color.TRANSPARENT, 4))
		panel_tabs.add_theme_constant_override("separation", 6 if new_look else 2)
		var row: HBoxContainer
		for i in tabs.size():
			var t: String = tabs[i]
			if i % per_row == 0:
				row = HBoxContainer.new()
				row.add_theme_constant_override("separation", 8 if new_look else 2)
				panel_tabs.add_child(row)
			var b := Button.new()
			b.text = t
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(86, 34)
			b.add_theme_font_size_override("font_size", 14)
			var on: bool = t == _panel_tab
			b.add_theme_stylebox_override("normal", sbox(Color.WHITE if on else Color(1, 1, 1, 0), 999, 0, Color.TRANSPARENT, 6, 4 if on else 0))
			b.add_theme_stylebox_override("hover", sbox(Color.WHITE if on else Color(1, 1, 1, 0.5), 999, 0, Color.TRANSPARENT, 6))
			b.add_theme_stylebox_override("pressed", sbox(Color.WHITE, 999, 0, Color.TRANSPARENT, 6))
			b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			for k in ["font_color", "font_hover_color", "font_pressed_color"]:
				b.add_theme_color_override(k, C_TEXT if on else C_MUTED)
			if new_look: skin.style_tab(b, on)
			b.pressed.connect(func(): AudioManager.play_click(); _panel_tab = t; _render_panel(); panel_scroll.scroll_vertical = 0)
			row.add_child(b)
	tabs_track.visible = PANEL_TABS.has(_panel_kind)
	panel_back.visible = _panel_kind != "menu" and not launcher_open()   # from the title screen: just Close
	match _panel_kind:
		"inventory": collect.panel_aquarium() if _panel_tab == "Aquarium" else _panel_inventory()
		"shop": _panel_shop()
		"biomes": _panel_biomes()
		"charms": _panel_charms()
		"pets": _panel_pets()
		"boosts": _panel_boosts()
		"quests": idle.panel_daily(_panel_tab) if _panel_tab in ["Calendar", "Spin"] else five.panel() if _panel_tab == five.TAB else _panel_quests()
		"leaderboard": _panel_leaderboard()
		"prestige": _panel_prestige()
		"stats": _panel_stats()
		"guide": _panel_guide()
		"settings": _panel_settings()
		"update": _panel_update()
		"menu": _panel_menu()
		"account": _panel_account()
		"store": v1.panel_store(_panel_tab)
		"events": v1.panel_events(_panel_tab)
		"fleet": idle.panel_fleet(_panel_tab)
		"daily": idle.panel_daily(_panel_tab)
		"radio": radio.panel_radio()
		"wanted": collect.panel_wanted()
		"achievements": collect.panel_achievements()
		"aquarium": collect.panel_aquarium()
		"derby": derby.panel()
		"party": party.panel()
		"story": story.panel()
	skin.finish()

## Menu -> Account: sign in, cloud save (built by scripts/net/account_ui.gd)
func _panel_account() -> void:
	account_ui.build("Account")

## Menu -> Leaderboard: the top fishers of all time, and this week's Derby
func _panel_leaderboard() -> void:
	if _panel_tab == "Derby": derby.board_panel()
	else: account_ui.build("Leaderboard")

func _card(t: Texture2D, title: String, desc: String, right: Control = null, dim := false, icon_size := 64) -> PanelContainer:
	var p := PanelContainer.new()
	var new_look: bool = skin.on()                    # (cream, a golden rim, a bigger picture and bolder words)
	p.add_theme_stylebox_override("panel", skin.card_box() if new_look else sbox(C_PANEL2, 12, 0, Color.TRANSPARENT, 10))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)
	if t: h.add_child(icon(t, maxi(icon_size, 76) if new_look else icon_size))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var name_l := lbl(title, 19 if new_look else 17, skin.INK if new_look else C_TEXT)
	if new_look:
		name_l.add_theme_font_override("font", skin.bold())
		name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART      # (a long name takes a second line: it must never widen the window)
		v.custom_minimum_size.x = 100
	v.add_child(name_l)
	if desc != "":
		var d := lbl(desc, 14 if new_look else 13, skin.INK_SOFT if new_look else C_MUTED)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(d)
	h.add_child(v)
	if right:
		right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(right)
	if dim: p.modulate = Color(1, 1, 1, 0.55)
	return p

func _act(text: String, color: Color, cb: Callable, enabled := true) -> Button:
	var b := btn(text, color, 14, 130)
	b.disabled = not enabled
	b.pressed.connect(func():
		var r = cb.call()
		if r is String and r != "": _toast(r, "warn"))
	return b

func _grid(cols := 2) -> GridContainer:
	var g := GridContainer.new()
	var was := cols
	# a narrow game area (a small phone, or beside the docked FishTok phone) has room for fewer columns, or the panel
	# would be wider than the room and slide under the phone
	if cols >= 4 and size.x < 900.0: cols -= 1
	if cols >= 4 and size.x < 700.0: cols -= 1
	if cols == 3 and was <= 4 and size.x < 640.0: cols = 2          # (a phone held upright)
	if cols == 2 and size.x < 940.0 and was <= 2: cols = 1          # (two cards side by side need up to about 940: the Pearls tab's packs)
	g.columns = cols
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_body.add_child(g)
	return g

func _add_to(g: Node, c: Control) -> void:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_child(c)

func _panel_inventory() -> void:
	if _panel_tab == "Shiny":
		v1.tab_shiny()
		return
	if _panel_tab == "Event fish":
		v1.tab_event_fish()
		return
	if _panel_tab == "Finds":
		collect.tab_finds()
		return
	sizes.book()
	# the merchant's order of the day (VF.order_today): filled by catching the fish while it's biting best
	var o: Dictionary = VF.order_today()
	if not o.is_empty():
		panel_body.add_child(lbl("The merchant's order", 18))
		var how := "Filled! A new order comes tomorrow." if o.paid else "%s / %s  ·  pays about %s and %d Event Stars. Only your own catches count, and only then." % [
			VF.commas(int(o.prog)), VF.commas(int(o.goal)), money_str(VF.find_value(VFData.ORDER_PAY)), VFData.ORDER_STARS]
		var og := _grid(1)
		_add_to(og, _card(icon_for("fish", String(o.fish)), VF.order_text(o), how, null, bool(o.paid), 56))
	# the hold: what the Sell button sells
	var total: int = VF.inventory_value()
	var head := HBoxContainer.new()
	var l := lbl("In your hold: %s" % money_str(total) if total > 0 else "Your hold is empty. Go fish!", 18)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(l)
	if total > 0: head.add_child(_act("Sell all", Color("#e07a3a"), func(): _do_sell(); return ""))
	panel_body.add_child(head)
	var g := _grid(3)
	for f in VFData.FISH_ORDER:
		var n := int(VF.inventory.get(f, 0))
		if n <= 0: continue
		_add_to(g, _card(icon_for("fish", f), "%s × %s" % [f, VF.commas(n)],
			"%s each • %s total" % [money_str(VF.fish_price(f) * VF.sell_mult()), money_str(n * VF.fish_price(f) * VF.sell_mult())],
			_trend_tag() if VF.is_trending(f) else null, false, 56))

func _panel_shop() -> void:
	match _panel_tab:
		"Boosts":
			_panel_boosts()
		"Fleet":
			idle.panel_fleet("")                         # (crews, then their upgrades)
		"Pearls":
			var row := HFlowContainer.new()
			row.add_theme_constant_override("h_separation", 6)
			row.add_theme_constant_override("v_separation", 6)
			for st in STORE_TABS:
				var key: String = st[0]
				var b: Button = btn(st[1], Color("#7c5cd6") if key == store_tab else C_NEUTRAL, 14, 110)
				b.pressed.connect(func(): store_tab = key; _render_panel(); panel_scroll.scroll_vertical = 0)
				row.add_child(b)
			panel_body.add_child(row)
			v1.panel_store(store_tab)
		"Hats":
			collect.tab_hats()
		"Rods":
			var g := _grid(2)
			var later := 0                                 # (rods for a much higher level: just how many)
			var ahead := 0
			# the one in your hand and your best other one, then what you could buy, then the old ones
			var old: Array = VFData.ROD_ORDER.filter(func(r): return r in VF.owned_rods and r != VF.rod)
			old.reverse()
			for r in [VF.rod] + old.slice(0, 1) + VFData.ROD_ORDER.filter(func(r): return not r in VF.owned_rods) + old.slice(1):
				var d: Dictionary = VFData.RODS[r]
				if not (r in VF.owned_rods):
					if VFData.is_exclusive_rod(r) and not unlocked("Pearls"): continue
					if VF.level < d.level or (not VFData.is_exclusive_rod(r) and d.cost > VF.money): ahead += 1
					if ahead > 3 and VF.prestige == 0:
						later += 1
						continue
				var desc := "%d to %d fish a cast\n%s" % [d.min, d.max, "Works everywhere" if d.biomes.size() >= 7 else "For: " + ", ".join(d.biomes)]
				if d.tc > 0.05: desc += "\nMore treasure (%s%%)" % str(snappedf(d.tc * 100.0, 0.1))
				if VF.catch_mode == "reel" and VF.level >= 10: desc += "\nReel power %d of 10" % int(round(VFData.rod_reel_power(r) * 10.0))
				var right: Control
				if r in VF.owned_rods:
					right = _act("Equipped" if VF.rod == r else "Equip", C_GOOD if VF.rod == r else Color("#2f8f9e"),
						func(): VF.select_rod(r); return "", VF.rod != r)
				elif VFData.is_exclusive_rod(r):
					var src: String = {"pack": "Store", "pearl": "Store", "event": "Events"}[d.exclusive]
					var where: String = {"pack": "Packs", "pearl": "Pearl Shop", "event": "Event Shop"}[d.exclusive]
					right = _act({"pack": "Supporter Packs", "pearl": "Pearl Shop", "event": "Event Shop"}[d.exclusive], C_GOLD,
						func(): _open_panel(src.to_lower(), where); return "")
				elif VF.level < d.level:
					right = lbl("Level %d" % d.level, 14, C_MUTED)
				else:
					right = _act("Buy %s" % money_str(d.cost), Color("#3fae6a"), func(): return VF.buy_rod(r), VF.money >= d.cost)
				_add_to(g, _card(icon_for("rod", r), r, desc, right, VF.level < d.level and not (r in VF.owned_rods)))
			if later > 0: panel_body.add_child(_quiet("%d more rods when you're further along" % later))
		"Bait":
			var g := _grid(2)
			var closed := 0
			for b in VFData.BAIT_ORDER:
				var d: Dictionary = VFData.BAITS[b]
				var box := VBoxContainer.new()
				var locked: bool = VF.level < d.level
				if locked: closed += 1
				if closed > 2 and VF.prestige == 0 and int(VF.bait_stock.get(b, 0)) == 0: continue
				if locked:
					box.add_child(lbl("Level %d" % d.level, 14, C_MUTED))
				else:
					var hb := HBoxContainer.new()
					for amt in [10, 100]:
						var a := _act("+%d  %s" % [amt, money_str(d.cost * amt)], Color("#3fae6a"), func(): return VF.buy_bait(b, amt), VF.money >= d.cost * amt)
						a.custom_minimum_size.x = 0
						hb.add_child(a)
					box.add_child(hb)
					var eq := _act("Using" if VF.bait == b else "Use", C_GOOD if VF.bait == b else Color("#2f8f9e"),
						func(): VF.select_bait(b); return "", VF.bait != b and int(VF.bait_stock.get(b, 0)) > 0)
					box.add_child(eq)
				_add_to(g, _card(icon_for("bait", b), "%s  (×%s)" % [b, VF.fmt(VF.bait_stock.get(b, 0))], "%s\n%s" % [d.desc, _bait_fx(d)], box, locked))
		"Boats":
			panel_body.add_child(_quiet("Every boat: +1 fish a cast, a quarter second less to wait, and it sails faster. You have %d of %d." % [VF.boats_owned, VFData.BOAT_ORDER.size()]))
			var g := _grid(2)
			# the one you can buy first, then the next two, then the ones you have
			var order: Array = range(VF.boats_owned, mini(VF.boats_owned + 3, VFData.BOAT_ORDER.size()))
			order.append_array(range(VF.boats_owned - 1, -1, -1))
			for i in order:
				var b: String = VFData.BOAT_ORDER[i]
				var d: Dictionary = VFData.BOATS[b]
				var right: Control
				if i < VF.boats_owned: right = lbl("Owned", 15, C_GOOD)
				elif i == VF.boats_owned:
					right = lbl("Level %d" % d.level, 14, C_MUTED) if VF.level < d.level else \
						_act("Buy %s" % money_str(d.cost), Color("#3fae6a"), func(): return VF.buy_boat(), VF.money >= d.cost)
				else: right = lbl(money_str(d.cost), 14, C_MUTED)
				_add_to(g, _card(icon_for("boat", b), b, "Boat number %d" % (i + 1), right, i > VF.boats_owned, 80))
		"Upgrades":
			var g := _grid(2)
			for id in VFData.UPGRADE_ORDER:
				var d: Dictionary = VFData.UPGRADES[id]
				var c: int = VF.upgrade_cost(id)
				var right: Control = lbl("MAX", 15, C_GOLD) if c < 0 else _act(money_str(c), Color("#3fae6a"), func(): return VF.buy_upgrade(id), VF.money >= c)
				_add_to(g, _card(null, "%s  %d/%d" % [d.name, VF.up(id), d.max], d.desc, right))
			if VF.level >= 50 or VF.prestige > 0: _shop_special()
			if VF.hooks > 0 or VF.level >= 50 or VF.prestige > 0: _shop_league()

func _quiet(text: String) -> Label:
	var l := lbl(text, 14, C_MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART       # (one long line would make the whole panel that wide)
	return l

func _heading(text: String) -> void:
	var l := lbl(text, 20)
	if skin.on(): l.add_theme_font_override("font", skin.bold())
	panel_body.add_child(l)

## the Upgrades tab goes on: what exotic fish buy, and what Hooks buy
func _shop_special() -> void:
	_heading("For exotic fish")
	var g := _grid(2)
	for id in VFData.SPECIAL_ORDER:
		var d: Dictionary = VFData.SPECIALS[id]
		var c: int = VF.special_cost(id)
		var right: Control
		if VF.level < d.level: right = lbl("Level %d" % d.level, 14, C_MUTED)
		elif c < 0: right = lbl("MAX", 15, C_GOLD)
		else:
			right = _act("%d %s" % [c, VFData.EXOTICS[d.cur].name.split(" ")[0]], Color("#3fae6a"), func(): return VF.buy_special(id), VF.exotics[d.cur] >= c)
		_add_to(g, _card(icon_for("exotic", d.cur), "%s  %d/%d" % [d.name, VF.sp(id), d.max], d.desc, right, VF.level < d.level, 48))

func _shop_league() -> void:
	_heading("For Hooks")
	panel_body.add_child(_quiet("Hooks come from the daily league quest (+10) and from fishing (+10 every 500 trips, up to 100 a week). These upgrades never reset."))
	var g := _grid(2)
	for id in VFData.LEAGUE_ORDER:
		var d: Dictionary = VFData.LEAGUE[id]
		var c: int = VF.league_cost(id)
		var right: Control = lbl("MAX", 15, C_GOLD) if c < 0 else _act("%d Hooks" % c, Color("#3fae6a"), func(): return VF.buy_league(id), VF.hooks >= c)
		_add_to(g, _card(icon_for("ui", "hooks"), "%s  %d/%d" % [d.name, VF.lg(id), d.costs.size()], d.desc, right, false, 44))

func _bait_fx(d: Dictionary) -> String:
	var bits := []
	var names := {"fish": "Fish", "catch": "Fish Catch", "quality": "Quality", "tc": "Treasure", "tq": "Treasure Quality",
		"xp": "XP", "pet_chance": "Pet chance", "pet_eff": "Pet effect", "pet_xp": "Pet XP"}
	for k in names:
		if d.has(k):
			if k == "fish": bits.append("+%d fish" % d[k])
			else: bits.append("%+d%% %s" % [int(round(d[k] * 100)), names[k]])
	return " • ".join(bits)

func _panel_biomes() -> void:
	var g := _grid(1)
	for b in VFData.BIOME_ORDER:
		var d: Dictionary = VFData.BIOMES[b]
		var locked: bool = VF.level < d.level
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", sbox(C_PANEL2, 12, 3 if VF.biome == b else 0, d.accent, 8))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		p.add_child(h)
		var thumb := icon(icon_for("biome", b), 0)
		thumb.custom_minimum_size = Vector2(112 if upright() else 200, 112)
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		h.add_child(thumb)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(lbl("%s  •  Level %d" % [b, d.level], 18, d.accent.darkened(0.3)))
		var about := lbl("The most fish a cast" if d.catch_rate >= 1.0 else "Fewer fish a cast, worth much more  ·  %s s longer wait" % str(d.cd_add).trim_suffix(".0"), 13, C_MUTED)
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(about)
		var fr := HBoxContainer.new()
		for f in d.fish:
			var fi := icon(icon_for("fish", f), 36)
			fi.tooltip_text = f
			fi.mouse_filter = Control.MOUSE_FILTER_STOP
			fr.add_child(fi)
		v.add_child(fr)
		h.add_child(v)
		var right: Control
		if VF.biome == b: right = lbl("You are here", 14, C_GOOD)
		elif locked: right = lbl("Level %d" % d.level, 14, C_MUTED)
		else: right = _act("Travel", Color("#2f8f9e"), func(): _close_panel(); return sail.travel_to(b))
		right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(right)
		if locked: p.modulate = Color(1, 1, 1, 0.5)
		_add_to(g, p)

func _panel_charms() -> void:
	var cap: int = VFData.charm_tier_cap(VF.prestige)
	var total: int = VF.charms_total()
	var full: int = VFData.charm_total_cap(VF.prestige)
	var purple := Color("#7c3aed")
	# the big picture first: how far along you are, and the rules
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", sbox(Color("#f3edff"), 14, 2, Color("#c4b5fd"), 14))
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 6)
	head.add_child(hv)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	top.add_child(icon(ph("sparkle"), 30))
	(top.get_child(0) as TextureRect).modulate = purple
	top.add_child(lbl("%s / %s charms%s" % [VF.commas(total), VF.commas(full), "  ·  all maxed!" if total >= full else ""], 24, purple.darkened(0.2)))
	hv.add_child(top)
	var all_bar := ProgressBar.new()
	all_bar.show_percentage = false
	all_bar.custom_minimum_size = Vector2(0, 14)
	all_bar.max_value = maxi(1, full)
	all_bar.value = total
	all_bar.add_theme_stylebox_override("background", sbox(Color("#e4dcf7"), 7, 0, Color.TRANSPARENT, 0))
	all_bar.add_theme_stylebox_override("fill", sbox(Color("#8b5cf6"), 7, 0, Color.TRANSPARENT, 0))
	hv.add_child(all_bar)
	var odds := []
	for c in VFData.CHESTS:
		if c.drops.has("charm"):
			var sum := 0.0
			for k in c.drops: sum += float(c.drops[k])
			odds.append("%s %s%%" % [c.name, str(snappedf(100.0 * float(c.drops.charm) / sum, 0.1))])
	var rules := lbl(("Charms come from chests once you're level 20: a chest's chance of one is %s. Super Crates and your workers' crates can have them too. " +
		"Every kind goes up in tiers (tier n takes n charms), up to tier %d at Prestige %d. They make you a lot stronger, a rebirth needs every one of them maxed, and they start over when you prestige.") %
		[", ".join(odds), cap, VF.prestige], 14, C_TEXT)
	rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hv.add_child(rules)
	# (what finds more and better chests, as on Discord: the gear is the whole trick, and nobody would guess it)
	var hunt := lbl("Hunting charms? Magnet bait (Lv20) finds more chests, Artifact Magnet (Lv60) more and better ones; the More Chests and Better Chests upgrades, a Treasure boost, the Treasure Tide event, Dolphin and Axolotl, and won Reel it in! rounds all add up. You find a chest on %s%% of casts now, and %s%% of them are Rare or better." %
		[str(snappedf(100.0 * VF.treasure_chance(), 0.1)), str(snappedf(100.0 * VF.rare_or_better(), 0.1))], 13, Color("#6d28d9"))
	hunt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hv.add_child(hunt)
	if VF.level < 20:
		hv.add_child(lbl("You're level %d: chests start giving charms at level 20." % VF.level, 14, C_BAD))
	panel_body.add_child(head)
	var g := _grid(2)
	for id in VFData.CHARM_ORDER:
		var n := int(VF.charms.get(id, 0))
		var t: int = VF.charm_tier(id)
		var into := n - t * (t + 1) / 2
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(120, 10)
		bar.max_value = t + 1 if t < cap else 1
		bar.value = into if t < cap else 1
		bar.add_theme_stylebox_override("background", sbox(Color("#e4d6bb"), 5, 0, Color.TRANSPARENT, 0))
		bar.add_theme_stylebox_override("fill", sbox(C_GOLD, 5, 0, Color.TRANSPARENT, 0))
		var box := VBoxContainer.new()
		box.add_child(lbl("Tier %d / %d" % [t, cap], 14, C_GOOD if t >= cap else C_GOLD))
		box.add_child(bar)
		var next := "Maxed!" if t >= cap else "%d of %d to tier %d" % [into, t + 1, t + 1]
		_add_to(g, _card(icon_for("charm", id), VFData.CHARMS[id].name, "%s per tier\n%s" % [VFData.CHARMS[id].desc, next], box))

func _panel_pets() -> void:
	var pets_note := lbl("Pets can't be bought: each cast has a 1 in 10,000 chance (more with Support Bait and prestige). Max level %d." % VF.pet_level_cap(), 14, C_MUTED)
	pets_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART        # (one long line was wider than a small phone)
	panel_body.add_child(pets_note)
	var g := _grid(1)
	for p in VFData.PET_ORDER:
		if not VF.pets.has(p):
			var c := _card(icon_for("pet", p), "???", "Not found yet", null, true)
			(c.get_child(0).get_child(0) as TextureRect).modulate = Color(0, 0, 0, 0.8)
			_add_to(g, c)
			continue
		var d: Dictionary = VF.pets[p]
		var buffs := []
		for k in VFData.PETS[p].buffs:
			buffs.append("+%.1f%% %s" % [VF.pet_stat(k, p) * 100.0, {"catch": "Fish Catch", "quality": "Fish Quality", "xp": "XP", "tc": "Treasure Chance", "tq": "Treasure Quality"}[k]])
		var right := _act("Equipped" if VF.pet == p else "Equip", C_GOOD if VF.pet == p else Color("#2f8f9e"), func(): VF.select_pet(p); return "", VF.pet != p)
		_add_to(g, _card(icon_for("pet", p), "%s  •  Lv %d   (%s / %s XP)" % [p, d.level, VF.fmt(d.xp), VF.fmt(VF._pet_xp_needed(d.level))],
			VFData.PETS[p].desc + "\n" + "  ".join(buffs), right))

func _panel_boosts() -> void:
	if VF.level < 10:
		panel_body.add_child(lbl("Boosts unlock at level 10. Gold & Emerald Fish come from chests.", 15, C_MUTED))
	var info := {"fish": "×%.2f catch + bonus fish" % (1.05 + 0.01 * VF.lg("fishing_frenzy") + 0.01 * VF.sp("boost_booster")),
		"treasure": "×%.2f treasure chance" % (1.5 + 0.05 * VF.sp("boost_booster") + 0.05 * VF.lg("fishing_frenzy")),
		"worker": "fishes every %.1fs for you" % VF.worker_cooldown()}
	var g := _grid(2)
	for id in VFData.BOOST_ORDER:
		var d: Dictionary = VFData.BOOSTS[id]
		var right := _act("%d %s" % [d.cost, VFData.EXOTICS[d.cur].name.split(" ")[0]], Color("#3fae6a"), func(): return VF.buy_boost(id),
			VF.level >= 10 and VF.exotics[d.cur] >= d.cost)
		var active := "  (active %s)" % _clock(VF.boost_left(d.kind)) if VF.is_boost_active(d.kind) else ""
		_add_to(g, _card(icon_for("exotic", d.cur), "%s %dm%s" % [d.name, d.secs / 60, active], info[d.kind], right, false, 48))
	var pb := _act("Use (%d)" % VF.personal_boosters, Color("#7c3aed"), func(): return VF.use_personal_booster(), VF.personal_boosters > 0)
	panel_body.add_child(_card(icon_for("ui", "boosts"), "Personal Booster", "+75% fish for 10 minutes. 10% chance from /daily.", pb, false, 48))

func _panel_quests() -> void:
	for q in VFData.QUESTS:
		var claimed := int(VF.quest_claimed.get(q.id, 0))
		var prog := int(VF.quest_progress.get(q.stat, 0))
		var goal: int = q.goals[mini(claimed, q.goals.size() - 1)]
		var done: bool = claimed >= q.goals.size()
		panel_body.add_child(_card(icon_for("ui", "quests"), "%s  (%d/%d)" % [q.name, claimed, q.goals.size()],
			"Done for today!" if done else "%s / %s" % [VF.commas(prog), VF.commas(goal)], _tick() if done else null, done, 48))
	var sq: Dictionary = VF.special_quest()
	var sp := int(VF.quest_progress.get(sq.stat, 0))
	panel_body.add_child(_card(icon_for("ui", "hooks"), "League quest: %s" % sq.name, "%s / %s  ·  +10 Hooks" % [VF.commas(mini(sp, sq.goal)), VF.commas(sq.goal)],
		_tick() if VF.quest_claimed.get("special", false) else null, false, 48))
	panel_body.add_child(_card(icon_for("ui", "hooks"), "Weekly trips: %s" % VF.commas(VF.week_trips), "+10 Hooks every 500 trips (max 100/week). Earned this week: %d" % VF.week_hooks, null, false, 48))
	var daily := _act("Open", Color("#f59e0b"), func(): _open_panel("daily"); return "")
	panel_body.add_child(_card(icon_for("ui", "daily"), "Daily rewards", "The 7-day calendar and the daily spin (from level %d)" % VFData.DAILY_LEVEL, daily, false, 48))

func _req_row(name: String, have: float, need: float, money := false) -> Control:
	var ok := have >= need
	var h := HBoxContainer.new()
	var mark := icon(ph("check" if ok else "x"), 18)         # (the game font has no ✓ / ✗: boxes on the web)
	mark.modulate = C_GOOD if ok else C_BAD
	h.add_child(mark)
	var l := lbl(name, 16, C_GOOD if ok else C_BAD)
	l.custom_minimum_size.x = 138
	h.add_child(l)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.custom_minimum_size.y = 14
	bar.max_value = 1.0
	bar.value = clampf(have / need, 0.0, 1.0) if need > 0 else 1.0
	bar.add_theme_stylebox_override("background", sbox(Color("#e4d6bb"), 6, 0, Color.TRANSPARENT, 0))
	bar.add_theme_stylebox_override("fill", sbox(C_GOOD if ok else Color("#2f8f9e"), 6, 0, Color.TRANSPARENT, 0))
	h.add_child(bar)
	var f := money_str(have) + " / " + money_str(need) if money else VF.commas(int(have)) + " / " + VF.commas(int(need))
	var r := lbl(f, 14, C_MUTED)
	r.custom_minimum_size.x = 200
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(r)
	return h

func _panel_prestige() -> void:
	match _panel_tab:
		"Prestige":
			var c: Dictionary = VF.prestige_check()
			panel_body.add_child(lbl("Prestige %d » %d" % [VF.prestige, VF.prestige + 1], 20, C_GOLD))
			panel_body.add_child(_req_row("Level", c.level[0], c.level[1]))
			panel_body.add_child(_req_row("Money", c.money[0], c.money[1], true))
			if c.charms[1] > 0: panel_body.add_child(_req_row("Charms", c.charms[0], c.charms[1]))
			if c.charms[0] < c.charms[1]:                # (as on Discord: the treasure gear is how you fill them)
				var tip := lbl("Every charm maxed, as on Discord. They come from chests: Magnet bait (Lv20) and Artifact Magnet (Lv60), the More Chests and Better Chests upgrades and a Treasure boost find many more. Menu - Charms shows how close you are.", 13, Color("#6d28d9"))
				tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				panel_body.add_child(tip)
			var note := lbl("Prestiging resets level, money, fish, rods, boats, bait, shop & special upgrades, exotic fish and charms. You keep pets, hooks, league upgrades and prestige perks, and gain 1 Azure Fish. Every rebirth asks for a little more than the last.", 13, C_MUTED)
			note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			panel_body.add_child(note)
			var b := _act("PRESTIGE", C_GOLD, func(): return VF.do_prestige(), c.ok)
			b.custom_minimum_size = Vector2(220, 52)
			b.add_theme_font_size_override("font_size", 20)
			panel_body.add_child(b)
		"Shop":
			var tip: Dictionary = VFData.prestige_guide(VF.prestige)
			panel_body.add_child(lbl("Azure Fish: %d   •   perk cap %d (1 + P/5)   •   Guide pick for P%d: %s%s" % [VF.exotics.azure, VF.perk_cap(), VF.prestige, tip.main,
				("  (Max: %s)" % tip.max) if tip.max != "" else ""], 15, C_GOLD))
			var g := _grid(1)
			for id in VFData.PERK_ORDER:
				var d: Dictionary = VFData.PRESTIGE_PERKS[id]
				var locked: bool = VF.prestige < d.unlock
				var right: Control = lbl("Prestige %d" % d.unlock, 14, C_MUTED) if locked else \
					_act("1 Azure", C_TEAL, func(): return VF.buy_perk(id), VF.exotics.azure >= 1 and VF.pk(id) < VF.perk_cap())
				_add_to(g, _card(icon_for("exotic", "azure"), "%s [%s]  %d/%d" % [d.name, d.short, VF.pk(id), VF.perk_cap()], d.desc, right, locked, 48))
		"Guide":
			var intro := lbl("Community Prestige Shop buy order (IT International Ties, FW Fish Whisperer, AO Ancient One, BE Business Education, VF Virtual Fisher). \"Max\" only if you want to reach P160 level 25k.", 13, C_MUTED)
			intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			panel_body.add_child(intro)
			var g := _grid(4)
			var rows := []
			for p in range(1, 17): rows.append([str(p), p])
			rows += [["17-85 (x1/x6)", 21], ["17-85 (x0/x5)", 20], ["86-100 (x1,2,6,7)", 91], ["86-100 (x0/x5)", 90], ["101", 101],
				["102-140 (x1/x6)", 106], ["102-140 (x0/x5)", 110], ["141", 141], ["142", 142], ["145", 145],
				["146-155 (x1,2,6,7)", 146], ["146-155 (x0/x5)", 150], ["156", 156], ["157", 157], ["160", 160]]
			for r in rows:
				var gd: Dictionary = VFData.prestige_guide(r[1])
				var hl: bool = r[1] == VF.prestige
				var p := PanelContainer.new()
				p.add_theme_stylebox_override("panel", sbox(C_GOLD.lerp(C_PANEL2, 0.6) if hl else C_PANEL2, 8, 0, Color.TRANSPARENT, 6))
				var cell := lbl("P%s: %s%s" % [r[0], gd.main, (" / Max: " + gd.max) if gd.max != "" else ""], 13)
				cell.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART       # (a long one wraps instead of making the grid wider than the room)
				cell.custom_minimum_size.x = 70
				p.add_child(cell)
				_add_to(g, p)
			panel_body.add_child(lbl("Other prestiges in each range ending in 2,3,4,7,8,9 (or 3,4,8,9): SKIP and save Azure Fish.", 13, C_MUTED))

func _panel_stats() -> void:
	var rows := [
		["Fish Catch", "×%.2f" % VF.fish_catch_mult()], ["Fish Quality", "×%.2f" % VF.fish_quality_mult()],
		["Sell Price", "×%.2f" % VF.sell_mult()], ["XP", "×%.2f" % VF.xp_mult()],
		["Treasure Chance", "%.2f%%" % (VF.treasure_chance() * 100.0)], ["Treasure Quality", "×%.2f" % VF.treasure_quality()],
		["Cooldown", "%.2fs" % VF.cooldown()], ["Avg fish / cast", "%.1f" % _avg_fish()],
		["Bait effectiveness", "×%.2f" % VF.bait_eff()], ["Duplicate chance", "%.0f%%" % (VF.duplicate_chance() * 100.0)],
		["Trips", VF.commas(VF.stats.trips)], ["Fish caught", VF.commas(VF.stats.fish)], ["Chests", VF.commas(VF.stats.chests)],
		["Money earned", money_str(VF.stats.money_earned)], ["Rubber ducks", VF.commas(VF.ducks)]]
	var g := _grid(4)
	for r in rows:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", sbox(C_PANEL2, 10, 0, Color.TRANSPARENT, 8))
		var v := VBoxContainer.new()
		v.add_child(lbl(r[0], 12, C_MUTED))
		v.add_child(lbl(r[1], 18))
		p.add_child(v)
		_add_to(g, p)
	if VF.beginner_mult() > 1.0:
		panel_body.add_child(lbl("Beginner's Luck: ×%.1f XP (included above) — fades out by level %d" % [VF.beginner_mult(), VFData.BEGINNER_END], 14, C_GOOD))
	panel_body.add_child(lbl("Catch odds: %s in %s" % [VF.rod, VF.biome], 17))
	if not VF.rod_usable():
		panel_body.add_child(lbl("This rod can't be used here.", 14, C_BAD))
		return
	var odds: Array = VF.species_odds()
	var fish: Array = VFData.BIOMES[VF.biome].fish
	var og := _grid(5)
	for i in 5:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", sbox(C_PANEL2, 10, 0, Color.TRANSPARENT, 6))
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(icon(icon_for("fish", fish[i]), 56))
		var n := lbl(fish[i], 13)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(n)
		var pc := lbl("%.2f%%" % (odds[i] * 100.0), 16, C_GOLD)
		pc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(pc)
		p.add_child(v)
		_add_to(og, p)

# ============================================================ capture mode
## godot --path . -- --capture=DIR [--demo=BIOME] : plays a few casts, saves
## screenshots of the main screen and key panels, then quits. Never saves.
func _check_capture() -> void:
	if "--trailer" in OS.get_cmdline_user_args():
		_trailer()
		return
	if "--reelyt" in OS.get_cmdline_user_args():
		_reel_yt()
		return
	if "--reel10" in OS.get_cmdline_user_args():
		v1.reel10()
		return
	if "--reel11" in OS.get_cmdline_user_args():
		v1.reel11()
		return
	if "--reel05" in OS.get_cmdline_user_args():
		_reel05()
		return
	if "--reel" in OS.get_cmdline_user_args():
		_reel()
		return
	var dir := ""
	var demo := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--capture="): dir = a.substr(10)
		if a.begins_with("--demo="): demo = a.substr(7)
	if dir == "": return
	VF.autosave = false
	# A capture run is a real window. On a PC somebody is using it would take the keyboard, and their keys and clicks would
	# land in the test (a stray cast, a poked gull, a closed panel). So it can't be focused and it stands off the screen;
	# the pictures come out the same. --watch keeps it where you can see it.
	if not "--watch" in OS.get_cmdline_user_args():
		get_window().unfocusable = true
		get_window().position = Vector2i(-8000, -8000)
	if "--update-test" in OS.get_cmdline_user_args():
		# exported-build test of in-game updates (tools/release.py --local + a local web server):
		# download -> verify -> restart, then report what is running. Writes user://update_test.txt
		VF.autosave = false
		Updater.status_changed.connect(_update_test_step)
		Updater.check()
		return
	if "--backend-test" in OS.get_cmdline_user_args():
		# accounts + cloud save end to end against tools/mock_supabase.py (see scripts/net/backend_test.gd)
		var bt = load("res://scripts/net/backend_test.gd").new()
		await bt.run(self, dir)
		get_tree().quit(1 if bt.fails > 0 else 0)
		return
	if "--sea-clip" in OS.get_cmdline_user_args():
		await sail.sea_clip()
		get_tree().quit()
		return
	if "--sea-test" in OS.get_cmdline_user_args():
		await sail.sea_test(dir)
		get_tree().quit()
		return
	if "--sail-test" in OS.get_cmdline_user_args():
		# steer with keys and a drag, cast from the new spot, sail through lanes, Map travel,
		# every biome's exits (the scenario lives in vf_sail.gd)
		VF._apply(VF._defaults.duplicate(true))
		VF.catch_mode = "relax"
		VF.tutorial = 99
		VF.level = 120
		VF.changed.emit()
		_coach_show()
		await sail.capture_test(dir)
		get_tree().quit()
		return
	if "--tour" in OS.get_cmdline_user_args():
		await fun.tour()
		get_tree().quit()
		return
	for a in OS.get_cmdline_user_args():
		if a == "--shorts" or a.begins_with("--shorts="):     # the clips for social media (vf_fun.shorts); =a,b records only those
			await fun.shorts(a.substr(9).split(",", false))
			get_tree().quit()
			return
	if "--story-test" in OS.get_cmdline_user_args():
		await story.capture_test(dir)
		get_tree().quit()
		return
	if "--fun-test" in OS.get_cmdline_user_args():
		VF._apply(VF._defaults.duplicate(true))
		VF.tutorial = 99
		VF.level = 40
		VF.changed.emit()
		_coach_show()
		await fun.capture_test(dir)
		get_tree().quit()
		return
	if "--alive-test" in OS.get_cmdline_user_args():
		await fun.alive_test(dir)
		get_tree().quit()
		return
	if "--five-test" in OS.get_cmdline_user_args():
		await five.capture_test(dir)
		get_tree().quit()
		return
	if "--sizes-test" in OS.get_cmdline_user_args():
		await sizes.capture_test(dir)
		get_tree().quit()
		return
	if "--world-test" in OS.get_cmdline_user_args():
		VF._apply(VF._defaults.duplicate(true))
		VF.catch_mode = "relax"
		VF.tutorial = 99
		VF.level = 40
		VF.changed.emit()
		_coach_show()
		await world.capture_test(dir)
		get_tree().quit()
		return
	if "--gerald-test" in OS.get_cmdline_user_args():
		await fun.gerald_test(dir)
		get_tree().quit()
		return
	if "--finds-test" in OS.get_cmdline_user_args():
		await fun.finds_test(dir)
		get_tree().quit()
		return
	if "--hats-test" in OS.get_cmdline_user_args():
		await stage.hats_test(self, dir)
		get_tree().quit()
		return
	if "--rebirth-test" in OS.get_cmdline_user_args():
		await fun.rebirth_test(dir)
		get_tree().quit()
		return
	if "--turn-test" in OS.get_cmdline_user_args():
		VF._apply(VF._defaults.duplicate(true))
		VF.tutorial = 99
		VF.level = 120
		VF.boats_owned = VFData.BOAT_ORDER.find("Cruise Ship") + 1
		VF.changed.emit()
		_coach_show()
		await sail.turn_test()
		get_tree().quit()
		return
	if "--rtl-test" in OS.get_cmdline_user_args():
		# run with `--language ar`: the layout must stay put and Arabic text must render (not boxes)
		VF.player_name = "صيّاد السمك"
		VF.changed.emit()
		_card_intro()
		_toast("مرحبا! هذا اختبار للنص العربي", "quest")
		await get_tree().create_timer(1.2).timeout
		await _shot(dir + "/rtl_main.png")
		_open_panel("guide", "Feedback")
		await get_tree().process_frame
		if _fb_text: _fb_text.text = "اللعبة جميلة جداً، شكراً! The game is great 123"
		await get_tree().create_timer(0.4).timeout
		await _shot(dir + "/rtl_feedback.png")
		get_tree().quit()
		return
	if "--aim-test" in OS.get_cmdline_user_args():
		# tap three different spots; the bobber must land on each (within a few px)
		VF._apply(VF._defaults.duplicate(true))
		VF.catch_mode = "relax"
		VF.tutorial = 99
		VF.changed.emit()
		_coach_show()
		await get_tree().create_timer(1.0).timeout
		var vs := get_viewport_rect().size
		var spots := [vs * Vector2(0.75, 0.62), vs * Vector2(0.45, 0.78), vs * Vector2(0.79, 0.32), vs * Vector2(0.72, 0.21), vs * Vector2(0.3, 0.2)]
		for i in spots.size():
			VF._last_cast_ms = -100000
			_tap(spots[i])
			await get_tree().create_timer(1.2).timeout
			print("AIM tap=%s bobber=%s" % [spots[i].round(), stage.bobber_screen().round()])
			await _shot(dir + "/aim%d.png" % i)
		get_tree().quit()
		return
	if "--tok-test" in OS.get_cmdline_user_args():
		await _tok_test(dir)
		get_tree().quit()
		return
	if "--fish-test" in OS.get_cmdline_user_args():
		await _fish_test(dir)
		get_tree().quit()
		return
	if "--minigame-test" in OS.get_cmdline_user_args():
		await _minigame_test(dir)
		get_tree().quit()
		return
	if "--phone-test" in OS.get_cmdline_user_args():
		await _phone_test(dir)
		get_tree().quit()
		return
	if "--dock-test" in OS.get_cmdline_user_args():
		await _dock_test(dir)
		get_tree().quit()
		return
	if "--derby-test" in OS.get_cmdline_user_args():
		await _derby_test(dir)
		get_tree().quit()
		return
	if "--visitors-test" in OS.get_cmdline_user_args():
		await visitors.test(dir)
		get_tree().quit()
		return
	if "--share-test" in OS.get_cmdline_user_args():
		await share.test(dir)
		get_tree().quit()
		return
	if "--party-test" in OS.get_cmdline_user_args():
		await party.test(dir)
		get_tree().quit()
		return
	if "--launcher" in OS.get_cmdline_user_args() and launcher:
		# the title screen: as it opens, its update states, signing in over it, after Play
		# (--launcher-hold=SECONDS: a longer look first, for recording the movement)
		var hold := 3.0
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--launcher-hold="): hold = float(a.substr(16))
		await _shot(dir + "/launcher_opening.png")
		Updater.check()
		await _wait(hold)
		await _shot(dir + "/launcher.png")
		print("LAUNCHER logo=%s panel=%s size=%s" % [launcher.logo.get_rect(), launcher._panel_w(), launcher.size])
		Updater.latest = {"version": "1.0"}
		for st in ["available", "downloading", "ready", "error"]:
			Updater.state = st
			Updater.progress = 0.4
			Updater.status_changed.emit()
			await _wait(0.3)
			await _shot(dir + "/launcher_update_%s.png" % st)
		Updater.state = "idle"
		Updater.status_changed.emit()
		launcher._open_form("sign_in")
		await _wait(0.6)
		await _shot(dir + "/launcher_signin.png")
		launcher._open_form("sign_up")
		await _wait(0.4)
		await _shot(dir + "/launcher_signup.png")
		if Backend.configured() and "--launcher-signup" in OS.get_cmdline_user_args():
			# create an account right in the panel (against tools/mock_supabase.py) -> "Welcome back"
			launcher._typed = {"name": "Tester", "email": "t%d@example.com" % (Time.get_ticks_usec() % 100000), "password": "hunter22"}
			launcher._submit()
			var t0 := Time.get_ticks_msec()
			while Backend.state != "signed_in" and Time.get_ticks_msec() - t0 < 8000:
				await get_tree().process_frame
			await _wait(0.6)
			print("LAUNCHER signed_in=%s form='%s' sync=%s" % [Backend.state == "signed_in", launcher.form, Backend.sync_state])
			await _shot(dir + "/launcher_signed_in.png")
		launcher._open_form("")
		await _wait(0.3)
		launcher.play()
		await _wait(0.25)
		await _shot(dir + "/launcher_leaving.png")
		await _wait(1.2)
		await _shot(dir + "/launcher_after_play.png")
		print("LAUNCHER closed=%s stage=%s" % [not launcher_open(), stage.visible])
		get_tree().quit()
		return
	if "--collect-test" in OS.get_cmdline_user_args():
		await collect.capture_test(dir)
		get_tree().quit()
		return
	if "--v1-test" in OS.get_cmdline_user_args():
		await v1.capture_test(dir)
		get_tree().quit()
		return
	if "--idle-test" in OS.get_cmdline_user_args():
		await idle.capture_test(dir)
		get_tree().quit()
		return
	if "--boats-test" in OS.get_cmdline_user_args():
		await _boats_test(dir)
		get_tree().quit()
		return
	if "--preview" in OS.get_cmdline_user_args():
		await _preview_clip()
		get_tree().quit()
		return
	if "--catch-test" in OS.get_cmdline_user_args():
		await _catch_test(dir)
		get_tree().quit()
		return
	if "--scenes-test" in OS.get_cmdline_user_args():
		await _scenes_test(dir)
		get_tree().quit()
		return
	if "--play-shots" in OS.get_cmdline_user_args():
		await v1.play_shots(dir)
		get_tree().quit()
		return
	if "--scroll-test" in OS.get_cmdline_user_args():
		await _scroll_test(dir)
		get_tree().quit()
		return
	if "--onboarding" in OS.get_cmdline_user_args():
		# a new player's first minute, with real taps on the water: each cast waits for its round of the mini-game to end
		VF._apply(VF._defaults.duplicate(true))
		VF.tutorial = 0
		VF.changed.emit()
		_card_intro()
		_coach_show()
		await get_tree().create_timer(1.0).timeout
		await _shot(dir + "/on0_cast.png")
		print("START: welcome card %s, coach %s" % [card.visible, _coach.visible])
		var trips_before: int = VF.stats.trips
		await _onboarding_round(dir, "on1_first_round.png")
		print("TAP_CASTS %d, tutorial %d, rounds %d" % [VF.stats.trips - trips_before, VF.tutorial, VF.reel_rounds])
		await get_tree().create_timer(2.0).timeout
		await _shot(dir + "/on2_sell.png")
		_do_sell()
		await get_tree().create_timer(2.6).timeout
		await _shot(dir + "/on3_merchant.png")
		stage.merchant_clicked.emit()
		await get_tree().create_timer(0.6).timeout
		await _shot(dir + "/on4_shop.png")
		_close_panel()
		await get_tree().create_timer(0.8).timeout
		while _banner_busy: await get_tree().process_frame
		await get_tree().create_timer(0.3).timeout
		await _shot(dir + "/on5_goals.png")
		print("LAST STEP: tutorial %d, coach %s" % [VF.tutorial, _coach.visible])
		_open_panel("inventory")
		await get_tree().create_timer(0.5).timeout
		await _shot(dir + "/on6_collection.png")
		_close_panel()
		_open_panel("menu")
		await get_tree().create_timer(0.5).timeout
		panel_scroll.scroll_vertical = 100000      # (the credit's at the very end)
		await get_tree().create_timer(0.1).timeout
		await _shot(dir + "/on7_menu.png")
		_close_panel()
		await _onboarding_round(dir, "on8_second_round.png")
		print("ROUND 2: coach %s, question %s" % [_coach.visible, _reel_ask])
		await get_tree().create_timer(1.0).timeout
		await _onboarding_round(dir)
		print("ROUND 3: rounds %d, question due %s" % [VF.reel_rounds, _reel_ask])
		var t0 := Time.get_ticks_msec()
		while _reel_card == null and Time.get_ticks_msec() - t0 < 6000:
			await get_tree().process_frame
		if _reel_card == null:
			print("QUESTION: never came")
			get_tree().quit()
			return
		await get_tree().create_timer(0.6).timeout
		await _shot(dir + "/on9_question.png")
		for b in _reel_card.find_children("*", "Button", true, false):
			if b.text == "Just relax": b.pressed.emit()
		await get_tree().create_timer(0.6).timeout
		await _shot(dir + "/on10_relax.png")
		print("JUST RELAX: mode %s, card gone %s" % [VF.catch_mode, _reel_card == null])
		VF.set_catch_mode("reel")
		_reel_ask = true
		_ask_reel()
		await get_tree().create_timer(0.3).timeout
		for b in _reel_card.find_children("*", "Button", true, false):
			if b.text.begins_with("Keep reeling"): b.pressed.emit()
		await get_tree().create_timer(0.4).timeout
		print("KEEP REELING: mode %s, card gone %s" % [VF.catch_mode, _reel_card == null])
		await _onboarding_round(dir)
		print("ROUND 4: rounds %d, question due %s" % [VF.reel_rounds, _reel_ask])
		get_tree().quit()
		return
	if demo != "":
		_veteran(demo)
	await get_tree().create_timer(0.6).timeout
	for i in 3:
		VF._last_cast_ms = -100000
		_do_cast()
		await get_tree().create_timer(0.9).timeout
	await get_tree().create_timer(0.3).timeout
	if "--clean" in OS.get_cmdline_user_args():
		for c in get_children():
			if c is CanvasItem and c != stage and c != fx_layer and not (c is ColorRect):
				c.visible = false
		await get_tree().create_timer(1.2).timeout
		await _shot(dir + "/clean.png")
		get_tree().quit()
		return
	await _shot(dir + "/main.png")
	var shots := [["menu", ""], ["shop", "Rods"], ["biomes", ""], ["prestige", "Guide"], ["stats", ""], ["charms", ""], ["guide", "Basics"], ["guide", "Credits"], ["guide", "Feedback"], ["settings", ""], ["account", "Account"], ["update", ""]]
	if "--all-panels" in OS.get_cmdline_user_args():
		shots = []
		for k in ["menu", "inventory", "shop", "biomes", "charms", "pets", "quests", "leaderboard", "prestige", "stats", "events", "derby", "account", "guide", "settings", "update", "party", "radio", "wanted", "achievements", "story"]:
			for t in PANEL_TABS.get(k, [""]):
				if k == "shop" and t == "Pearls":
					for st in STORE_TABS: shots.append(["store", st[0]])     # (each part of the Store, in the Shop's Pearls tab)
				else: shots.append([k, t])
	var docked_run := "--dock" in OS.get_cmdline_user_args()       # --dock: FishTok stands beside the game, so every panel has to fit in the room that's left
	if docked_run:
		VF.tok_dock = true
		VF.tok_dock_tip = true
		_open_phone()
		await _wait(1.0)
	for p in shots:
		_open_panel(p[0], p[1])
		await get_tree().create_timer(0.4).timeout
		if docked_run or upright():
			var pbx: Rect2 = panel_box.get_global_rect()
			var fits: bool = pbx.end.x <= size.x + 1.0 and pbx.position.x >= -1.0
			print("DOCKPANEL %s %s/%s (%d..%d of %d)" % ["PASS" if fits else "FAIL", p[0], p[1], int(pbx.position.x), int(pbx.end.x), int(size.x)])
			if not fits:                  # what's making it too wide: the widest things in it
				var wide: Array = panel_body.find_children("*", "Control", true, false).filter(func(c): return c.is_visible_in_tree())
				wide.sort_custom(func(a, b): return a.get_combined_minimum_size().x > b.get_combined_minimum_size().x)
				for c in wide.slice(0, 4):
					print("DOCKPANEL     %s '%s' needs %d px" % [c.get_class(), str(c.get("text")) if c.get("text") != null else c.name, int(c.get_combined_minimum_size().x)])
		if not compact() and panel_box.size.x > 961.0:           # a window that grew: something in it won't shrink
			print("WIDEPANEL %s/%s is %d px wide" % [p[0], p[1], int(panel_box.size.x)])
			var big: Array = panel_body.find_children("*", "Control", true, false).filter(func(c): return c.is_visible_in_tree())
			big.sort_custom(func(a, b): return a.get_combined_minimum_size().x > b.get_combined_minimum_size().x)
			for c in big.slice(0, 5):
				print("WIDEPANEL     %s '%s' needs %d px" % [c.get_class(), str(c.get("text")) if c.get("text") != null else c.name, int(c.get_combined_minimum_size().x)])
		await _shot(dir + "/panel_%s%s.png" % [p[0], ("_" + p[1].to_lower().replace(" / ", "_")) if p[1] != "" else ""])
	get_tree().quit()

## --onboarding: a tap on open water, then hands off until that round of the mini-game is over
func _onboarding_round(dir: String, shot := "") -> void:
	var at := get_viewport_rect().size * Vector2(0.55, 0.62)
	var tries := 0
	while minigame == null and tries < 5:
		tries += 1
		VF._last_cast_ms = -100000
		_tap(get_viewport().get_final_transform() * at)
		at += Vector2(70.0, -30.0)                 # (past the tutorial a gull or a toy can be in the way, and it gets poked instead)
		var t0 := Time.get_ticks_msec()
		while minigame == null and Time.get_ticks_msec() - t0 < 2500:
			await get_tree().process_frame
	if tries > 1: print("ONBOARDING: took %d taps to start a round" % tries)
	if minigame == null:
		print("ONBOARDING: the tap started no round. can_cast='%s' mode=%s sail=%s overlay=%s(%s) question=%s phone=%s wait=%d back=%s tutorial=%d at=%s" % [VF.can_cast(), VF.catch_mode,
			sail.state, overlay.visible, _panel_kind, _reel_card != null, _phone_open(), _reel_wait_until - Time.get_ticks_msec(), idle.back_card != null, VF.tutorial, at])
		await _shot(dir + "/on_no_round.png")
		return
	await get_tree().create_timer(1.0).timeout
	if shot != "": await _shot(dir + "/" + shot)
	while minigame != null:
		await get_tree().process_frame

## Reel-it-in mode end to end: toggle, cast, play the mini-game to a WIN and to a LOSS (simulated input)
## godot --path . --resolution 1280x720 -- --capture=DIR --tok-test : FishTok's posts about you (one of each kind, the comments
## under one, one arriving while you watch) and every skit at four moments. Never saves.
func _tok_test(dir: String) -> void:
	var Tok: GDScript = load("res://scripts/vf/vf_fishtok.gd")
	VF.autosave = false
	VF._apply(VF._defaults.duplicate(true))
	VF.tok_dock = false
	VF.tutorial = 99
	VF.player_name = "afosh"
	_veteran("Ocean")
	VF.changed.emit()
	await _wait(1.0)
	for kind in Tok.REACTS:
		_react_at = -1000000
		tok_react(kind, {"fish": "Shark", "n": 500 if kind == "union" else (120 if kind == "level" else 24), "biome": "Ocean", "tier": "epic"})
		var it: Dictionary = tok_reacts[0]
		print("TOK react %s: @%s: %s | sticker '%s' | %s" % [kind, it.who.handle, it.caption, it.v.sticker, it.say])
	print("TOK kept %d, unseen %d" % [tok_reacts.size(), tok_react_unseen])
	_open_phone()
	await _wait(1.6)
	print("TOK feed opens with: %s (unseen now %d)" % [phone.feed.items[0].get("kind", ""), tok_react_unseen])
	await _shot(dir + "/tok_react_0.png")
	phone.open_comments(phone.feed.items[0])
	await _wait(0.6)
	await _shot(dir + "/tok_react_1_comments.png")
	phone._close_sheet()
	phone.feed.go(1, false)
	await _wait(0.4)
	_react_at = -1000000
	tok_react("haul", {"fish": "Cod", "n": 31, "biome": "Ocean"})      # ... while you're watching
	await _wait(0.9)
	print("TOK live: next up is %s, the feed stayed on %d" % [phone.feed.items[2].get("kind", ""), phone.feed.index])
	await _shot(dir + "/tok_react_2_live.png")
	phone.feed.go(2)
	await _wait(0.9)
	await _shot(dir + "/tok_react_3_next.png")
	var rng := RandomNumberGenerator.new()
	var items := []
	for sk in Tok.SKITS:
		var it: Dictionary = Tok.skit_post(rng, sk)
		it["id"] = "skit:" + String(sk.id)
		it["seed"] = 7
		items.append(it)
	for i in phone.feed.views: phone.feed.views[i].queue_free()
	phone.feed.views.clear()
	phone.feed.items = items
	phone.feed.index = 0
	phone.feed.track.position.y = 0
	phone.feed._sync()
	for i in items.size():
		phone.feed.go(i, false)
		await _wait(0.2)
		var post = phone.feed.current()
		var caps := []
		for k in 4:
			post._t = float(items[i].v.len) * [0.12, 0.42, 0.68, 0.9][k]
			await _wait(0.35)
			caps.append(String(post._cap_now).replace("
", " "))
			await _shot(dir + "/tok_skit_%s_%d.png" % [items[i].v.skit, k])
		print("TOK skit %s: %s" % [items[i].v.skit, " / ".join(caps)])


## godot --path . --resolution 1280x720 -- --capture=DIR --fish-test : the fish made from the owner's picture
## (tools/art/make_fish.py) where you meet them: Reel it in!, the Fish Book, the aquarium. Never saves.
func _fish_test(dir: String) -> void:
	var trial := ["Tropical Fish", "Hot Cod", "Squid", "Guardian", "Galactic Crab", "Dark Tuna"]
	VF._apply(VF._defaults.duplicate(true))
	VF.tutorial = 99
	_veteran("Ocean")
	VF.changed.emit()
	await get_tree().create_timer(1.0).timeout
	var script: GDScript = load("res://scripts/vf/vf_minigame.gd")
	for f in trial:
		var mg: Control = script.new()
		mg.setup(self, f, 2)
		minigame = mg
		add_child(mg)
		await get_tree().create_timer(1.7).timeout
		print("FISH %s: own face=%s" % [f, mg._sp.get("own", false)])
		await _shot(dir + "/fish_mg_%s.png" % VFData.slug(f))
		mg.queue_free()
		minigame = null
		await get_tree().create_timer(0.3).timeout
	_open_panel("inventory", "Fish")
	await get_tree().create_timer(0.5).timeout
	await _shot(dir + "/fish_book.png")
	for f in VFData.FISH_ORDER: VF.discovered[f] = 40
	_open_panel("aquarium")
	await get_tree().create_timer(1.6).timeout
	await _shot(dir + "/fish_aquarium.png")
	for s in collect._swim: s.act = "nap"              # everyone asleep: every eyelid where its eye is
	for s in collect._swim: s.act_t = 5.0
	await get_tree().create_timer(0.5).timeout
	await _shot(dir + "/fish_aquarium_asleep.png")


func _minigame_test(dir: String) -> void:
	VF._apply(VF._defaults.duplicate(true))
	VF.tutorial = 99
	VF.changed.emit()
	_coach_show()
	await get_tree().create_timer(1.0).timeout
	# a new game is already in this mode, and its first round is close to impossible to lose: nobody touches anything here
	print("MG new game: mode=%s rounds=%d" % [VF.catch_mode, VF.reel_rounds])
	_do_cast()
	while minigame == null:
		await get_tree().process_frame
	var first = minigame
	await get_tree().create_timer(1.3).timeout
	await _shot(dir + "/mg_first_round.png")
	while is_instance_valid(first) and first.phase != "end":
		await get_tree().process_frame
	print("MG first round, hands off: won=%s after %.1fs, rounds=%d" % [first.won, first.play_t, VF.reel_rounds])
	while minigame != null:
		await get_tree().process_frame
	VF.reel_rounds = VFData.ROOKIE_ROUNDS        # from here on: the normal game
	_set_catch_mode("reel")
	await get_tree().create_timer(1.0).timeout
	await _shot(dir + "/mg0_toggle.png")
	for outcome in ["win", "lose"]:
		var trips: int = VF.stats.trips
		var fish: int = VF.stats.fish
		VF._last_cast_ms = -100000
		_do_cast()
		while minigame == null:
			await get_tree().process_frame
		var mg = minigame
		mg.auto = outcome
		await get_tree().create_timer(0.3).timeout
		await _shot(dir + "/mg_%s_1intro.png" % outcome)
		await get_tree().create_timer(1.6).timeout
		await _shot(dir + "/mg_%s_2play.png" % outcome)
		while is_instance_valid(mg) and mg.phase != "end":
			await get_tree().process_frame
		var t_end := Time.get_ticks_msec()
		await get_tree().create_timer(0.12).timeout
		await _shot(dir + "/mg_%s_3pop.png" % outcome)
		await get_tree().create_timer(0.45).timeout
		await _shot(dir + "/mg_%s_4gag.png" % outcome)
		print("MG %s: trips +%d fish +%d cooldown_left %.2f (cur_cooldown %.2f) took %.1fs" % [outcome, VF.stats.trips - trips,
			VF.stats.fish - fish, VF.cooldown_left(), VF.cur_cooldown(), mg.play_t])
		await get_tree().create_timer(0.75 if outcome == "win" else 1.2).timeout
		await _shot(dir + "/mg_%s_4poster.png" % outcome)
		while minigame != null:
			await get_tree().process_frame
		print("MG %s: closed %.2fs after the result" % [outcome, (Time.get_ticks_msec() - t_end) / 1000.0])
		await get_tree().create_timer(0.3).timeout
		await _shot(dir + "/mg_%s_5after.png" % outcome)
	# fast-skip: a tap during the end gag closes it right away
	VF._last_cast_ms = -100000
	_do_cast()
	while minigame == null:
		await get_tree().process_frame
	var m2 = minigame
	m2.auto = "win"
	# every gag, on a fish it suits
	for p in [["Cod", "disguise"], ["Raw Salmon", "selfie"], ["Tropical Fish", "dead"], ["Raw Fish", "nap"], ["Rainbow Fish", "shark"], ["Hot Cod", "banana"],
			["Space Fish", "rocket"], ["Alien Fish", "boot"], ["Artifact Fish", "dance"], ["Dark Tuna", "bribe"], ["Pufferfish", "puff"], ["Squid", "ink"],
			["Turtle", "closed"], ["Dolphin", "flip"], ["Shark", "chomp"], ["Galactic Crab", "snip"]]:
		m2.test_gag(p[0], p[1])
		await get_tree().create_timer(0.72).timeout
		await _shot(dir + "/mg_gag_%s.png" % p[1])
	m2.time_limit = 999.0
	m2.progress = 0.99
	m2.zone_y = clampf(m2.fish_y - m2.zone_h * 0.5, 0.0, 1.0 - m2.zone_h)
	m2.auto = "win"
	while is_instance_valid(m2) and m2.phase != "end":
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	_tap(get_viewport_rect().size * 0.5)
	await get_tree().create_timer(0.25).timeout
	print("MG skip: closed=%s" % str(minigame == null))
	_open_panel("settings")
	await get_tree().create_timer(0.4).timeout
	await _shot(dir + "/mg6_settings.png")

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)

## godot --path . --resolution 1920x1080 -- --capture=DIR --boats-test : the fisher on every boat, close up
## (sitting, then casting), for checking seats, scale and how he sits. Never saves.
func _boats_test(dir: String) -> void:
	VF._apply(VF._defaults.duplicate(true))
	_veteran("River")
	VF.tutorial = 99
	_close_panel()
	for n in [card, sell_btn, fish_btn, side_pills, top_right, hud_col, gear_box]:
		n.visible = false
	for b in VFData.BOAT_ORDER:
		VF.boats_owned = VFData.BOAT_ORDER.find(b) + 1
		_apply_biome()
		stage.play_anim("idle")
		sail.set_process(false)                       # (it would swing the boat back side-on)
		for yaw in [0.0, 15.0, -60.0, 120.0]:         # side on, then turned: the pictures must line up
			stage.boat_yaw = yaw
			await _wait(0.5 if yaw == 0.0 else 0.15)
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			var c: Vector2 = stage.boat_screen() * Vector2(img.get_size()) / get_viewport_rect().size   # (layout -> image px)
			var half := Vector2i(330, 240)
			var r := Rect2i(Vector2i(c) - half, half * 2).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
			img.get_region(r).save_png(dir + "/boat_%02d_%s_%d.png" % [VFData.BOAT_ORDER.find(b) + 1, VFData.slug(b), int(yaw)])
		sail.set_process(true)

## godot --path . --resolution 1600x900 --write-movie OUT.avi --fixed-fps 30 -- --capture=DIR --preview : about a minute
## of the game with its sound, for showing what it's like: fishing by day, the menus fade, sunset, night and a big one. Never saves.
func _preview_clip() -> void:
	VF._apply(VF._defaults.duplicate(true))
	_veteran("River")
	VF.tutorial = 99
	_close_panel()
	_apply_biome()
	stage.set_time_of_day(0.3)
	AudioManager.music_volume = 0.8
	AudioManager.apply_settings()
	card.visible = false
	for t in toast_box.get_children(): t.free()
	var fishes: Array = VFData.BIOMES["River"].fish
	var play := func(seconds: float, from_day: float, to_day: float, force := {}):
		var left := seconds
		var next_cast := 0.4
		var total := seconds
		while left > 0.0:
			var step := 1.0 / 30.0
			await get_tree().process_frame
			left -= step
			next_cast -= step
			stage.set_time_of_day(lerpf(from_day, to_day, 1.0 - left / total))
			if next_cast <= 0.0:
				next_cast = randf_range(2.9, 3.8)
				if not force.is_empty() and left < total * 0.6:
					var big: Dictionary = force
					force = {}
					stage.cast(func():
						stage._last_big_show = -100.0
						stage.show_catch(big))
				else:
					VF._last_cast_ms = -100000
					_do_cast()
	await play.call(12.0, 0.3, 0.32)
	radio.start_listening()
	VF.set_auto(false)
	await play.call(10.0, 0.32, 0.5, {"fish": {fishes.back(): 2, fishes[0]: 12}, "count": 14, "chest": {}})
	await play.call(14.0, 0.5, 0.62)
	await play.call(20.0, 0.62, 0.8, {"fish": {fishes.back(): 1}, "count": 1, "chest": {}, "new_species": [fishes.back()]})

## godot --path . --resolution 1280x720 --write-movie OUT.avi --fixed-fps 30 -- --capture=DIR --catch-test : the three sizes
## of catch show in a row, for watching them in a recording (with the game's sound). Never saves.
func _catch_test(_dir: String) -> void:
	VF._apply(VF._defaults.duplicate(true))
	_veteran("River")
	VF.tutorial = 99
	_close_panel()
	_apply_biome()
	for n in [card, sell_btn, fish_btn, side_pills, top_right, hud_col, gear_box]:
		n.visible = false
	await _wait(1.0)
	var fishes: Array = VFData.BIOMES["River"].fish
	var tests := [{"fish": {fishes[0]: 9, fishes[1]: 5}, "count": 14, "chest": {}}, {"fish": {fishes.back(): 3, fishes[0]: 20}, "count": 23, "chest": {}},
		{"fish": {fishes.back(): 1}, "count": 1, "chest": {}, "new_species": [fishes.back()]}]
	for lv in 3:
		stage.cast(func():
			stage._last_big_show = -100.0
			stage.show_catch(tests[lv]))
		await _wait([3.0, 3.5, 5.0][lv])

## godot --path . --resolution 1920x1080 -- --capture=DIR --scenes-test : every biome with the HUD on and no
## catch card or toasts, for checking the backdrops and what the HUD covers. Never saves.
func _scenes_test(dir: String) -> void:
	VF._apply(VF._defaults.duplicate(true))
	VF.tutorial = 99
	_close_panel()
	for b in VFData.BIOMES:
		_veteran(b)
		_apply_biome()
		stage.play_anim("idle")
		card.visible = false
		for t in toast_box.get_children(): t.free()
		stage.set_time_of_day(0.3)
		await _wait(1.5)
		await _shot(dir + "/scene_%s.png" % VFData.slug(b))
		stage.set_time_of_day(0.565)
		await _wait(0.4)
		await _shot(dir + "/scene_%s_dusk.png" % VFData.slug(b))
		stage.set_time_of_day(0.76)
		await _wait(0.4)
		await _shot(dir + "/scene_%s_night.png" % VFData.slug(b))
	# the shop's tap area: the building opens the shop, the water in the corner of its box doesn't
	_veteran("River")
	_apply_biome()
	await _wait(0.5)
	var shop: Rect2 = stage._shop_rect()
	var aim0: Vector2 = stage.aim
	var to_window := get_viewport().get_final_transform()
	_tap(to_window * stage.to_screen(shop.position + shop.size * Vector2(0.97, 0.97)))
	await _wait(0.5)
	print("SHOP TEST water beside it: panel='", _panel_kind, "' aim moved=", stage.aim != aim0)
	_close_panel()
	_tap(to_window * stage.to_screen(shop.position + shop.size * Vector2(0.5, 0.55)))
	await _wait(0.6)
	print("SHOP TEST the building: panel='", _panel_kind, "'")
	await _shot(dir + "/scene_shop_open.png")
	_close_panel()
	print("MUSIC TEST track=", AudioManager.track, " playing=", AudioManager.music_is_playing())
	_open_panel("radio")
	await _wait(0.5)
	await _shot(dir + "/scene_radio.png")
	AudioManager.music_choose("moonlight")
	await _wait(0.5)
	print("MUSIC TEST picked=", AudioManager.track, " pick=", AudioManager.music_pick)
	radio.start_listening()
	await _wait(1.5)
	await _wait(3.0)
	await _shot(dir + "/scene_listening.png")
	radio.stop_listening()
	AudioManager.music_follow_place()
	await _wait(1.0)
	print("MUSIC TEST back=", AudioManager.track, " pick=", AudioManager.music_pick)
	await _shot(dir + "/scene_back.png")

# ================================================================== guide
func _capturing() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--capture="): return true
	return false

func _build_update_pill() -> void:
	update_pill = btn("Update available", Color("#2f8f9e"), 14, 0)
	update_pill.icon = ph("arrow-circle-up")
	update_pill.add_theme_constant_override("icon_max_width", 18)
	update_pill.add_theme_constant_override("h_separation", 6)
	for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		update_pill.add_theme_color_override(k, Color.WHITE)
	update_pill.custom_minimum_size = Vector2(0, 34)
	update_pill.anchor_left = 1.0
	update_pill.anchor_right = 1.0
	update_pill.anchor_top = 1.0
	update_pill.anchor_bottom = 1.0
	update_pill.offset_left = -230
	update_pill.offset_right = -16
	update_pill.offset_top = -142
	update_pill.offset_bottom = -108
	update_pill.visible = false
	update_pill.pressed.connect(func(): _open_panel("update"))
	add_child(update_pill)

func _panel_guide() -> void:
	if _panel_tab == "Feedback":
		_panel_feedback()
		return
	if _panel_tab == "Credits":
		_panel_credits()
		return
	for entry in VFGuide.TABS.get(_panel_tab, []):
		var ic: Array = entry[1]
		var c := _card(icon_for(ic[0], ic[1]), entry[0], entry[2], null, false, 52)
		_add_to(panel_body, c)
	if _panel_tab == "Basics":
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_END
		var go := btn("Start fishing!", Color("#3fae6a"), 16, 180)
		go.pressed.connect(_close_panel)
		row.add_child(go)
		panel_body.add_child(row)

var _fb_kind := "Idea"
var _fb_text: TextEdit

func _panel_feedback() -> void:
	var intro := lbl("Thanks for playing the %s! Tell us what you liked, what broke, or what you want next. Your message opens as a GitHub issue (free account needed) with your game version and platform filled in — no personal data." % VERSION, 14, C_MUTED)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel_body.add_child(intro)
	var kinds := HBoxContainer.new()
	kinds.add_theme_constant_override("separation", 6)
	for k in ["Bug", "Idea", "Balance", "Art / UI", "Other"]:
		var b := btn(k, accent().darkened(0.2) if k == _fb_kind else C_NEUTRAL, 14, 90)
		b.pressed.connect(func():
			_fb_kind = k
			var keep := _fb_text.text if _fb_text else ""
			_render_panel()
			_fb_text.text = keep)
		kinds.add_child(b)
	panel_body.add_child(kinds)
	_fb_text = TextEdit.new()
	_fb_text.placeholder_text = "What happened / what would you like? (For bugs: what did you do, what did you expect?)"
	_fb_text.custom_minimum_size = Vector2(0, 180)
	_fb_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_fb_text.add_theme_stylebox_override("normal", sbox(Color("#fffaf0"), 10, 1, Color("#dccaa8"), 10))
	_fb_text.add_theme_stylebox_override("focus", sbox(Color("#fffaf0"), 10, 2, Color("#c9a86a"), 10))
	_fb_text.add_theme_color_override("font_color", C_TEXT)
	_fb_text.add_theme_color_override("font_placeholder_color", C_MUTED)
	panel_body.add_child(_fb_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_END
	var copy := btn("Copy report", C_NEUTRAL, 14, 140)
	copy.tooltip_text = "Copy the report to paste it anywhere (Discord, itch.io comments…)"
	copy.pressed.connect(func():
		DisplayServer.clipboard_set(_feedback_body())
		_toast("Report copied to clipboard", "quest"))
	row.add_child(copy)
	var send := btn("Send feedback", Color("#3fae6a"), 15, 170)
	send.pressed.connect(_send_feedback)
	row.add_child(send)
	panel_body.add_child(row)

func _feedback_body() -> String:
	var lines := [
		(_fb_text.text.strip_edges() if _fb_text else ""),
		"",
		"---",
		"Version: %s" % VERSION,
		"Platform: %s" % OS.get_name(),
		"Progress: level %d, prestige %d, biome %s, rod %s, boats %d, trips %d" % [VF.level, VF.prestige, VF.biome, VF.rod, VF.boats_owned, VF.stats.trips],
	]
	return "\n".join(lines)

func _send_feedback() -> void:
	var text := _fb_text.text.strip_edges() if _fb_text else ""
	if text.length() < 5:
		_toast("Write a few words first", "warn")
		return
	var title := "[%s] %s" % [_fb_kind, text.split("\n")[0].left(60)]
	var url := "%s?labels=%s&title=%s&body=%s" % [FEEDBACK_URL, ("feedback," + _fb_kind.to_lower().replace(" / ", "-")).uri_encode(),
		title.uri_encode(), _feedback_body().uri_encode()]
	OS.shell_open(url)
	_toast("Opening GitHub to send your feedback…", "quest")

func _panel_credits() -> void:
	var head := VBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	var t := lbl("fosh&fish", 34, C_TEXT)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(t)
	var by := lbl("Made by %s" % VFGuide.AUTHOR, 24, Color("#2f8f9e"))
	by.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(by)
	var ver := lbl("Version %s" % VERSION, 13, C_MUTED)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(ver)
	panel_body.add_child(head)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	for s in VFGuide.SOCIALS:
		var url: String = s[1]
		var b := btn("%s  »" % s[0], Color("#0a66c2") if s[0] == "LinkedIn" else Color("#24292f"), 16, 170)
		b.tooltip_text = url
		b.pressed.connect(func(): OS.shell_open(url))
		row.add_child(b)
	panel_body.add_child(row)
	var thanks := lbl("Thanks for testing! Follow afosh for updates, and send ideas or bugs from the Feedback tab.", 14, C_TEXT)
	thanks.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	thanks.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel_body.add_child(thanks)
	var assets := lbl(VFGuide.ASSET_CREDITS, 12, C_MUTED)
	assets.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	assets.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel_body.add_child(assets)

# =============================================================== settings
func _setting_row(title: String, sub: String, on: bool, on_key: String, vol: float = -1.0, vol_key: String = "") -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sbox(C_PANEL2, 12, 0, Color.TRANSPARENT, 12))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(lbl(title, 18))
	var sl_sub := lbl(sub, 13, C_MUTED)
	sl_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(sl_sub)
	h.add_child(v)
	if vol >= 0.0:
		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.value = vol
		sl.custom_minimum_size = Vector2(130 if upright() else 220, 28)
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sl.editable = on
		sl.add_theme_stylebox_override("slider", sbox(Color("#e4d6bb"), 6, 0, Color.TRANSPARENT, 4))
		sl.add_theme_stylebox_override("grabber_area", sbox(Color("#2f8f9e"), 6, 0, Color.TRANSPARENT, 4))
		sl.add_theme_stylebox_override("grabber_area_highlight", sbox(Color("#3aa5b5"), 6, 0, Color.TRANSPARENT, 4))
		sl.value_changed.connect(func(x): AudioManager.set_option(vol_key, x))
		sl.drag_ended.connect(func(_c): AudioManager.play_click())
		h.add_child(sl)
	var t := btn("ON" if on else "OFF", C_GOOD if on else Color("#9a8a74"), 15, 86)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.pressed.connect(func():
		AudioManager.set_option(on_key, not on)
		if on_key == "notify_on" and not on: notify.ask()
		if on_key == "vibration_on" and not on: VFHaptics.buzz("bite")
		_render_panel())
	h.add_child(t)
	panel_body.add_child(p)

## a setting with a few answers: `pick` gets the one that's tapped
func _choice_row(title: String, sub: String, options: Array, now, pick: Callable) -> void:
	var us := PanelContainer.new()
	us.add_theme_stylebox_override("panel", sbox(C_PANEL2, 12, 0, Color.TRANSPARENT, 12))
	var uh := HBoxContainer.new()
	uh.add_theme_constant_override("separation", 10)
	us.add_child(uh)
	var uv := VBoxContainer.new()
	uv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	uv.add_child(lbl(title, 18))
	var usub := lbl(sub, 13, C_MUTED)
	usub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	uv.add_child(usub)
	uh.add_child(uv)
	for o in options:
		var b := btn(o[1], C_TEAL if str(now) == str(o[0]) else C_NEUTRAL, 15, 76 if upright() else 96)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(func(): pick.call(o[0]))
		uh.add_child(b)
	panel_body.add_child(us)

func _panel_settings() -> void:
	var A = AudioManager
	# catch mode: Relax / Reel it in!
	var cm := PanelContainer.new()
	cm.add_theme_stylebox_override("panel", sbox(C_PANEL2, 12, 0, Color.TRANSPARENT, 12))
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 10)
	cm.add_child(ch)
	var cv := VBoxContainer.new()
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cv.add_child(lbl("How you catch", 18))
	var csub := lbl("Relax: cast and wait for the cooldown. Reel it in!: a quick mini-game - win for +%d%% fish, a %ss cooldown and better odds of a chest" % [int(round(VFData.MINIGAME_FISH_BONUS * 100.0)), str(VFData.MINIGAME_COOLDOWN)], 13, C_MUTED)
	csub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(csub)
	ch.add_child(cv)
	for m in [["relax", "Relax"], ["reel", "Reel it in!"]]:
		var on: bool = VF.catch_mode == m[0]
		var b := btn(m[1], C_TEAL if on else C_NEUTRAL, 15, 112)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var mode: String = m[0]
		b.pressed.connect(func():
			_set_catch_mode(mode)
			_render_panel())
		ch.add_child(b)
	panel_body.add_child(cm)
	if is_touch():
		_choice_row("Phone screen", "Auto turns with your phone", [["auto", "Auto"], ["up", "Upright"], ["side", "Sideways"]], A.phone_turn, func(v):
			A.set_option("phone_turn", v)
			_render_panel())
	_setting_row("Music", "The soundtrack by %s (pick tracks on the Radio, in the Menu)" % A.COMPOSER, A.music_on, "music_on", A.music_volume, "music_volume")
	_setting_row("Sound effects", "Casting, splashes, clicks, level-ups", A.sfx_on, "sfx_on", A.sfx_volume, "sfx_volume")
	if is_touch() and not OS.has_feature("web_ios"): _setting_row("Vibration", "A soft buzz for bites, catches and pokes", A.vibration_on, "vibration_on")   # (Safari can't vibrate)
	_setting_row("Scenery effects", "Wind, reflections, clouds, day and night. Turn off if the game runs slowly", A.scenery_fx, "scenery_fx")
	if OS.get_name() in ["Windows", "Linux", "macOS", "Web"]:
		_setting_row("Fullscreen", "Play in fullscreen (Esc closes menus)", A.fullscreen, "fullscreen")
	if notify.supported():
		var sub := "A note when your crews fill the cooler, or a daily reward or spin is ready (while this tab is in the background)"
		if notify.permission() == "denied": sub = "Notifications are blocked for this site: allow them in your browser's site settings"
		_setting_row("Reminders", sub, A.notify_on, "notify_on")
	# interface size: text, buttons and menus (the game world is framed the same)
	_choice_row("Interface size", "Text, buttons and menus", [[0.85, "Smaller"], [1.0, "Normal"], [1.15, "Bigger"]], A.ui_size, func(v):
		A.ui_size = v
		A.save_settings()
		_update_ui_scale())
	var keys := lbl("Shortcuts: Space/F cast · WASD/arrows sail · E sell · 1-9 menus · G guide · O settings · Esc close", 13, C_MUTED)
	keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel_body.add_child(keys)
	var urow := HBoxContainer.new()
	urow.add_theme_constant_override("separation", 12)
	urow.add_child(lbl("Version %s (build %d)%s" % [VERSION, Updater.build, "  ·  update installed" if Updater.patch_loaded else ""], 14))
	var ub := btn("Check for updates", Color("#2f8f9e"), 13, 170)
	ub.pressed.connect(func(): _open_panel("update"); Updater.check())
	urow.add_child(ub)
	panel_body.add_child(urow)
	var info := lbl("fosh&fish %s · made by afosh · your progress saves automatically" % VERSION, 12, C_MUTED)
	panel_body.add_child(info)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	var reset := btn("Reset save…", C_NEUTRAL, 12, 120)
	reset.tooltip_text = "Erase all progress (asks to confirm)"
	reset.pressed.connect(func():
		if reset.text == "Click again to erase everything":
			VF.reset_save()
			if party != null: party.leave(false)             # (say bye, so friends don't see two of you; you rejoin after)
			get_tree().reload_current_scene()
		else:
			reset.text = "Click again to erase everything"
			reset.add_theme_color_override("font_color", C_BAD)
			get_tree().create_timer(3.0).timeout.connect(func():
				if is_instance_valid(reset): reset.text = "Reset save…"))
	row.add_child(reset)
	panel_body.add_child(row)


# ============================================================== onboarding
var _banner_queue: Array = []
var _banner_busy := false
var _card_waits := false                     # a card is waiting for the banners to finish (phones)

func _banner(title: String, sub: String, tex: Texture2D, color: Color) -> void:
	_banner_queue.append([title, sub, tex, color])
	if not _banner_busy: _next_banner()

func _next_banner() -> void:
	if _banner_queue.is_empty():
		_banner_busy = false
		if _card_waits:
			_card_waits = false
			_show_card()
		return
	_banner_busy = true
	if compact() and card.visible and card.modulate.a > 0.35:
		_card_waits = true                     # (phones: no room for both. The card comes back after the news)
		card.visible = false
	var b: Array = _banner_queue.pop_front()
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sbox(Color(skin.CREAM if skin.on() else C_PANEL, 0.97), 18, 3, b[3], 14, 10))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	if b[2]:
		var bi := icon(b[2], 72)
		if String(b[2].resource_path).find("/phosphor/") >= 0: bi.modulate = b[3]    # white UI icons on the white banner
		h.add_child(bi)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(lbl(b[0], 24, b[3].darkened(0.15)))
	var more := lbl(b[1], 15, C_TEXT)
	if upright():
		more.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		more.custom_minimum_size.x = size.x - 170.0
	v.add_child(more)
	h.add_child(v)
	p.add_child(h)
	fx_layer.add_child(p)
	await get_tree().process_frame
	var vw := size.x
	p.position = Vector2((vw - p.size.x) * 0.5, -p.size.y - 10)
	AudioManager.play_success()
	var tw := p.create_tween()
	var below_goal: float = goal_box.get_global_rect().end.y + 8.0 if compact() else 0.0    # (phones: it's wide enough to be in the way)
	if upright(): below_goal = hud_col.global_position.y + hud_col.get_combined_minimum_size().y + 8.0      # (and wide enough to reach the weather)
	var y := maxf(112.0, below_goal)
	var said: Rect2 = stage.say_rect()                     # the captain's line (a find's, say): the banner goes round it
	if said.has_area() and Rect2(Vector2((vw - p.size.x) * 0.5, y), p.size).grow(6.0).intersects(said):
		y = said.end.y + 10.0 if said.end.y + 10.0 + p.size.y < get_viewport_rect().size.y - 110.0 else maxf(8.0, said.position.y - p.size.y - 10.0)
	tw.tween_property(p, "position:y", y, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.2)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	tw.tween_callback(p.queue_free)
	tw.tween_callback(_next_banner)

func _on_goal_done(text: String, reward: String, chest: Dictionary) -> void:
	_banner("Goal complete!", "%s  ·  %s" % [text, reward], icon_for("ui", "xp"), Color("#c9861a"))
	stage.burst("confetti", stage.boat.position + stage.boat.pivot_offset)
	if not chest.is_empty():
		_show_catch({"count": 0, "fish": {}, "xp": 0, "chest": chest, "pet": "", "bait_used": "", "new_species": []})
		card_title.text = "Goal reward!"

# ---- tutorial coach: a bouncing pointer + speech bubble that waits for you
var _coach: Control
var _coach_bubble: PanelContainer
var _coach_label: Label
var _coach_t := 0.0

const COACH_TEXT := {
	0: "Tap the water to cast your line!",
	1: "Nice catch! Your fish are in the hold.\nTap SELL to turn them into money.",
	2: "You have money! Spend it:\ntap SHOP.",
	3: "Better rods catch more and rarer fish.\nSave $500 for the Improved Rod, then come back!",
	4: "Your next goal is always here.\nFinish it for a reward. Happy fishing!",
}
const COACH_FIRST_ROUND := "Hold %s:\nthe net goes up.\nLet go: it sinks.\nKeep the fish inside!"
var _coach_first := false                    # the bubble's on the first round of the mini-game

func _build_coach() -> void:
	_coach = Control.new()
	_coach.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_coach.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coach.draw.connect(_draw_coach)
	add_child(_coach)
	_coach_bubble = PanelContainer.new()
	_coach_bubble.add_theme_stylebox_override("panel", sbox(Color.WHITE, 18, 3, Color("#f5a623") if skin.on() else C_TEAL, 14, 12))
	_coach_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coach_label = lbl("", 17)
	_coach_bubble.add_child(_coach_label)
	_coach.add_child(_coach_bubble)
	_coach.visible = false
	if _capturing() and not ("--onboarding" in OS.get_cmdline_user_args()): VF.tutorial = maxi(VF.tutorial, 99)
	_coach_show()

func _coach_next(step: int) -> void:
	VF.tutorial = step
	VF.save_game()
	_coach_show()
	if step == 99: story.offer("River")           # the tutorial is over: the first page of the story
	if step == 4:
		while _banner_busy or (upright() and card.visible and card.modulate.a > 0.1): await get_tree().process_frame      # (the bubble waits for them: its 7 s start after)
		await get_tree().create_timer(7.0).timeout
		if VF.tutorial == 4: _coach_next(99)

## the very first round of the mini-game: the coach says how it's played, whatever step the tutorial is on
func _coach_round() -> bool:
	return minigame != null and VF.reel_rounds == 0

func _coach_show() -> void:
	if _coach == null: return
	var first := _coach_round()
	_coach.visible = (first or COACH_TEXT.has(VF.tutorial)) and not launcher_open()
	if _coach.visible:
		_coach_label.text = COACH_FIRST_ROUND % ("anywhere" if is_touch() else "the mouse or Space") if first else COACH_TEXT[VF.tutorial]
		_coach_bubble.reset_size()
		move_child(_coach, get_child_count() - 1)

func _coach_target() -> Vector2:
	if _coach_round():                         # the window of water with the net in it
		var mg = minigame
		return mg.card.get_global_transform() * (mg.COL.position + mg.COL.size * (Vector2(0.5, 1.0) if upright() else Vector2(0.0, 0.5)))
	match VF.tutorial:
		0: return stage.bobber_screen()
		1: return sell_btn.get_global_rect().get_center() + Vector2(0, -sell_btn.size.y * 0.5)
		2: return doors.shop.get_global_rect().get_center() + Vector2(0, -doors.shop.size.y * 0.5)
		3: return overlay.get_global_rect().get_center() + Vector2(0, -240)
		4: return goal_box.get_global_rect().get_center() + Vector2(0, goal_box.size.y * 0.5)
	return size * 0.5

func _process_coach(delta: float) -> void:
	if _coach == null: return
	var first := _coach_round()
	if first != _coach_first:                  # (the round began or ended: the bubble says something else now)
		_coach_first = first
		_coach_show()
	if not first and not COACH_TEXT.has(VF.tutorial): return
	# (with the line in the air, a round on, a question open or a banner where the bubble goes, the tutorial's steps wait)
	var busy: bool = minigame != null or _hold_waits > 0 or _reel_card != null or Time.get_ticks_msec() < _reel_wait_until or (_banner_busy and VF.tutorial in [2, 4]) \
		or (VF.tutorial == 4 and upright() and card.visible and card.modulate.a > 0.1)      # (upright, the catch card is where this bubble goes)
	_coach.visible = first or ((not overlay.visible or VF.tutorial == 3) and not launcher_open() and not busy and not _phone_open())    # (not over the full-screen phone)
	if not _coach.visible: return
	_coach_t += delta
	var tgt := _coach_target()
	var vs := size
	var bs := _coach_bubble.size
	var below := VF.tutorial == 4
	var bp := tgt + (Vector2(-bs.x * 0.5, 46) if below else Vector2(-bs.x * 0.5, -bs.y - 58))
	if VF.tutorial == 3: bp = Vector2((vs.x - bs.x) * 0.5, vs.y if skin.on() else 8.0)        # over the foot of the shop panel (its top has the wooden sign)
	if first: bp = tgt - Vector2(bs.x + 54.0, bs.y * 0.5)            # beside the card, its arrow on the net
	if first and upright(): bp = tgt + Vector2(-bs.x * 0.5, 46)      # (no room beside it: under it)
	bp.x = clampf(bp.x, 12, vs.x - bs.x - 12)
	bp.y = clampf(bp.y, 12, vs.y - bs.y - 12)
	_coach_bubble.position = bp
	_coach.queue_redraw()

func _draw_coach() -> void:
	var first := _coach_round()
	if VF.tutorial == 3 and not first: return
	var tgt := _coach_target()
	var bob := sin(_coach_t * 5.0) * 7.0
	# the arrow points down at the target, up if the bubble is below it, sideways at the net in the first round
	var d := (Vector2.UP if upright() else Vector2.RIGHT) if first else (Vector2.UP if VF.tutorial == 4 else Vector2.DOWN)
	var tip := tgt - d * (12.0 + bob)
	var base := tip - d * 34.0
	var side := d.orthogonal() * 20.0
	var drop := Vector2(2, 3)
	_coach.draw_colored_polygon(PackedVector2Array([tip + drop, base - side + drop, base + side + drop]), Color(0, 0, 0, 0.25))
	_coach.draw_colored_polygon(PackedVector2Array([tip, base - side, base + side]), Color("#ffcf3f"))
	_coach.draw_polyline(PackedVector2Array([tip, base - side, base + side, tip]), Color("#3b2c20"), 3.0, true)
	if VF.tutorial == 0 and not first:
		var r := 26.0 + fmod(_coach_t * 30.0, 30.0)
		_coach.draw_arc(tgt, r, 0, TAU, 40, Color(1, 1, 1, 1.0 - (r - 26.0) / 30.0), 3.0, true)

# ---- the last easy round of the mini-game ends with one friendly question, asked once
var _reel_ask := false                       # it's due, after this catch
var _reel_card: Control

func _ask_reel() -> void:
	if not _reel_ask or _reel_card != null: return
	if _banner_busy:
		get_tree().create_timer(0.5).timeout.connect(_ask_reel)      # (after the news)
		return
	if overlay.visible or _phone_open() or minigame != null or sail.busy() or Time.get_ticks_msec() < _reel_wait_until: return    # (busy: after the next catch)
	_reel_ask = false
	_reel_card = Control.new()
	_reel_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reel_card.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.1, 0.14, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reel_card.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reel_card.add_child(center)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sbox(Color("#0b3a44", 0.97), 26, 3, Color("#ffd75e"), 26, 24))
	p.custom_minimum_size.x = minf(560.0, size.x - 32.0)
	center.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var pct := int(round(VFData.MINIGAME_FISH_BONUS * 100.0))
	var title := lbl("You've got the hang of this!", 28, Color.WHITE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var body := lbl("Reeling them in catches +%d%% fish.\nJust relaxing catches plenty, and your thumbs get the day off." % pct, 16, Color(1, 1, 1, 0.85))
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(body)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	var keep := btn("Keep reeling (+%d%% fish)" % pct, C_GOOD, 18, 240 if upright() else 280)
	keep.custom_minimum_size.y = 48
	keep.pressed.connect(func(): _reel_choice("reel"))
	row.add_child(keep)
	var calm := btn("Just relax", C_NEUTRAL, 18, 130 if upright() else 170)
	calm.custom_minimum_size.y = 48
	calm.pressed.connect(func(): _reel_choice("relax"))
	row.add_child(calm)
	v.add_child(row)
	var note := lbl("Change your mind any time: it's the pill next to the cast button.", 13, Color(1, 1, 1, 0.65))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(note)
	add_child(_reel_card)
	AudioManager.play_success()
	await get_tree().process_frame
	if not is_instance_valid(p): return
	p.pivot_offset = p.size * 0.5
	p.scale = Vector2(0.6, 0.6)
	p.create_tween().tween_property(p, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _reel_choice(mode: String) -> void:
	if _reel_card == null: return
	AudioManager.play_click()
	var c := _reel_card
	_reel_card = null
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := c.create_tween()
	tw.tween_property(c, "modulate:a", 0.0, 0.25)
	tw.tween_callback(c.queue_free)
	if mode != VF.catch_mode: _set_catch_mode(mode)

# a well-progressed save for screenshots and the demo video (never saved)
func _veteran(demo: String) -> void:
	VF.catch_mode = "relax"                     # demo screenshots: no mini-game popping up
	VF.reel_rounds = VFData.ROOKIE_ROUNDS + 1   # (and when there is one: no coach, no question)
	VF.owned_rods = []
	var lv: int = VFData.BIOMES[demo].level
	VF.level = maxi(lv, 120)
	VF.money = 3_400_000_000
	VF.biome = demo
	VF.boats_owned = 0
	for b in VFData.BOAT_ORDER:
		if VFData.BOATS[b].level <= VF.level: VF.boats_owned += 1
	for r in VFData.ROD_ORDER:
		if VFData.RODS[r].level <= VF.level and not VFData.is_exclusive_rod(r): VF.owned_rods.append(r)
	for r in VFData.ROD_ORDER:
		if r in VF.owned_rods and VF.rod_usable(r, demo): VF.rod = r
	VF.bait_stock = {"Magic Bait": 850, "Wise Bait": 120, "Leeches": 40}
	VF.bait = "Magic Bait"
	VF.exotics = {"gold": 412, "emerald": 268, "lava": 91, "diamond": 37, "azure": 1}
	VF.prestige = 1
	VF.perks = {"international_ties": 1}
	VF.pets = {"Puffer": {"level": 34, "xp": 1200}, "Axolotl": {"level": 12, "xp": 300}}
	VF.pet = "Puffer"
	VF.upgrades = {"better_fish": 14, "salesman": 14, "more_chests": 7, "artifact_specialist": 7, "experienced": 2}
	for id in VFData.CHARM_ORDER: VF.charms[id] = 20
	for f in VFData.FISH_ORDER: VF.discovered[f] = 1      # a veteran: no discovery banners
	VF.goals_done = VFData.STARTER_GOALS.size()
	VF.changed.emit()


# ============================================================ demo video
## godot --path . --write-movie OUT.avi --fixed-fps 30 -- --trailer
## plays a scripted tour with real taps on the water, then quits. Never saves.
var _cap_box: PanelContainer
var _cap_label: Label

func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout

## godot --path . -- --capture=DIR --scroll-test --touch [--ui-dp=390] : a finger drag that starts on a
## Shop button scrolls the menu and presses nothing; a flick keeps it moving; a plain tap still presses.
## Prints SCROLL PASS/FAIL lines.
func _scroll_test(dir: String) -> void:
	_veteran("Ocean")
	VF.rod = VFData.ROD_ORDER[0]
	VF.changed.emit()
	await _wait(0.6)
	_open_panel("shop", "Rods")
	await _wait(0.5)
	var screen := get_viewport().get_final_transform()    # layout -> window pixels (phones scale the layout)
	var equip: Button = null
	for b in panel_body.find_children("*", "Button", true, false):
		if (b as Button).text == "Equip" and panel_scroll.get_global_rect().encloses((b as Button).get_global_rect()):
			equip = b
			break
	var ok := equip != null
	print("SCROLL %s an Equip button is on screen" % ("PASS" if ok else "FAIL"))
	if not ok: return
	var rod_before := VF.rod
	var start := equip.get_global_rect().get_center()
	await _shot(dir + "/scroll0_before.png")
	_finger(screen * start, true)
	for i in 12:                                         # drag up 240 px in 12 steps (a slow scroll)
		await get_tree().process_frame
		_finger_move(screen * (start - Vector2(0, 20 * (i + 1))))
	await get_tree().process_frame
	_finger(screen * (start - Vector2(0, 240)), false)
	await _wait(0.3)
	print("SCROLL %s drag on a button scrolls the menu (scroll %d)" % ["PASS" if panel_scroll.scroll_vertical > 150 else "FAIL", panel_scroll.scroll_vertical])
	print("SCROLL %s ... and presses nothing (rod %s)" % ["PASS" if VF.rod == rod_before else "FAIL", VF.rod])
	await _shot(dir + "/scroll1_dragged.png")
	# a quick flick keeps coasting after the finger lifts
	var y0 := panel_scroll.scroll_vertical
	var mid := panel_scroll.get_global_rect().get_center()
	_finger(screen * mid, true)
	for i in 4:
		await get_tree().process_frame
		_finger_move(screen * (mid - Vector2(0, 30 * (i + 1))))
	_finger(screen * (mid - Vector2(0, 120)), false)
	var y_lift := panel_scroll.scroll_vertical
	await _wait(0.6)
	print("SCROLL %s a flick coasts on (%d -> lift %d -> %d)" % ["PASS" if panel_scroll.scroll_vertical > y_lift + 40 else "FAIL", y0, y_lift, panel_scroll.scroll_vertical])
	# a plain tap on a button still presses it (back at the top, where Equip buttons are on screen)
	await _wait(0.8)
	panel_scroll.scroll_vertical = 0
	await _wait(0.2)
	equip = null
	for b in panel_body.find_children("*", "Button", true, false):
		if (b as Button).text == "Equip" and panel_scroll.get_global_rect().encloses((b as Button).get_global_rect()):
			equip = b
			break
	if equip == null:
		print("SCROLL FAIL no Equip button on screen to tap")
		return
	var target_rod := VF.rod
	var hits := [0]
	equip.pressed.connect(func(): hits[0] += 1)
	var c := equip.get_global_rect().get_center()
	_finger(screen * c, true)
	await get_tree().process_frame
	_finger(screen * c, false)
	await _wait(0.3)
	print("SCROLL %s a tap still presses (pressed signal x%d, rod %s -> %s)" % ["PASS" if hits[0] > 0 else "FAIL", hits[0], target_rod, VF.rod])
	await _shot(dir + "/scroll2_tapped.png")

func _finger(at: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	ev.position = at
	ev.global_position = at
	Input.parse_input_event(ev)

func _finger_move(at: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	ev.position = at
	ev.global_position = at
	Input.parse_input_event(ev)

func _tap(at: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = at
		ev.global_position = at
		Input.parse_input_event(ev)

func _caption(text: String) -> void:
	if _cap_box == null:
		_cap_box = PanelContainer.new()
		_cap_box.add_theme_stylebox_override("panel", sbox(Color("#3b2c20", 0.88), 22, 0, Color.TRANSPARENT, 26, 12))
		_cap_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cap_label = lbl("", 30, Color("#fff4dc"))
		_cap_box.add_child(_cap_label)
		add_child(_cap_box)
	move_child(_cap_box, get_child_count() - 1)
	_cap_label.text = text
	_cap_box.reset_size()
	await get_tree().process_frame
	var vs := size
	_cap_box.position = Vector2((vs.x - _cap_box.size.x) * 0.5, vs.y - 168)
	_cap_box.modulate.a = 0.0
	_cap_box.create_tween().tween_property(_cap_box, "modulate:a", 1.0, 0.25)

func _cast_tap() -> void:
	VF._last_cast_ms = -100000
	_tap(stage.bobber_screen() + Vector2(40, 30))

func _trailer() -> void:
	VF.autosave = false
	AudioManager.music_on = true          # record with sound, without touching saved settings
	AudioManager.sfx_on = true
	AudioManager.apply_settings()
	VF._apply(VF._defaults.duplicate(true))
	VF.catch_mode = "relax"
	VF.tutorial = 99          # captions explain instead of the tutorial pointer
	VF.changed.emit()
	_coach_show()
	await _wait(1.2)
	_caption("Tap the water to fish")
	for i in 3:
		await _wait(0.5)
		_cast_tap()
		await _wait(1.8)
	_caption("Sell your catch")
	await _wait(1.0)
	_do_sell()
	await _wait(2.4)
	_caption("Shop at the fish market on the island")
	await _wait(1.0)
	stage.merchant_clicked.emit()
	await _wait(2.6)
	_close_panel()
	_caption("Better rods and boats bring bigger catches")
	_veteran("Ocean")
	for i in 3:
		await _wait(0.4)
		_cast_tap()
		await _wait(1.6)
	_caption("Explore 7 biomes, from the River to the Abyss")
	for b in ["Volcanic", "Sky", "Abyss"]:
		_veteran(b)
		for i in 2:
			await _wait(0.5)
			_cast_tap()
			await _wait(1.5)
	_veteran("Ocean")
	_caption("Pets, charms, quests & prestige")
	for p in [["pets", ""], ["charms", ""], ["prestige", "Guide"]]:
		_open_panel(p[0], p[1])
		await _wait(1.9)
	_close_panel()
	_caption("Free to play on browser, Windows, Android & Linux")
	for i in 2:
		await _wait(0.5)
		_cast_tap()
		await _wait(1.3)
	await _wait(0.6)
	get_tree().quit()


## godot --path . --write-movie OUT.avi --fixed-fps 30 -- --reel
## clean footage for the edited trailer (tools/video): no captions, and every key
## moment is printed as "MARK frame name bobber_x bobber_y boat_x boat_y".
func _mark(name: String) -> void:
	var b: Vector2 = stage.bobber_screen()
	var o: Vector2 = stage.boat_screen()
	print("MARK %d %s %.0f %.0f %.0f %.0f" % [Engine.get_frames_drawn(), name, b.x, b.y, o.x, o.y])

func _reel() -> void:
	VF.autosave = false
	AudioManager.music_on = true
	AudioManager.sfx_on = true
	AudioManager.apply_settings()
	VF._apply(VF._defaults.duplicate(true))
	VF.catch_mode = "relax"
	VF.tutorial = 99
	VF.changed.emit()
	_coach_show()
	await _wait(1.0)
	_mark("river")
	for i in 3:
		await _wait(0.4)
		_mark("tap")
		_cast_tap()
		await _wait(1.6)
	_mark("sell")
	_do_sell()
	await _wait(2.0)
	_mark("shop")
	stage.merchant_clicked.emit()
	await _wait(2.4)
	_close_panel()
	for b in VFData.BIOME_ORDER:
		_veteran(b)
		await _wait(0.6)
		_mark("biome_" + b)
		for i in 2:
			await _wait(0.3)
			_mark("tap_" + b)
			_cast_tap()
			await _wait(1.5)
	_veteran("Ocean")
	VF.xp = maxi(0, VF.xp_to_next() - 1)
	VF.changed.emit()
	await _wait(0.5)
	_mark("levelup")
	_cast_tap()
	await _wait(2.2)
	for p in [["pets", ""], ["charms", ""], ["prestige", "Guide"], ["shop", "Rods"], ["biomes", ""]]:
		_open_panel(p[0], p[1])
		await _wait(0.3)
		_mark("panel_" + p[0])
		await _wait(1.6)
	_close_panel()
	await _wait(0.5)
	_veteran("Ocean")
	for i in 3:
		await _wait(0.3)
		_mark("hero")
		_cast_tap()
		await _wait(1.7)
	get_tree().quit()


# ================================================================ updates
func _on_update_status() -> void:
	var st: String = Updater.state
	update_pill.visible = st in ["available", "full_needed", "downloading", "ready"] and not launcher_open()   # (the title screen says it itself)
	match st:
		"downloading": update_pill.text = "Updating %d%%" % int(Updater.progress * 100.0)
		"ready": update_pill.text = "Restart to update"
		_: update_pill.text = "Update available"
	if st in ["available", "full_needed"] and not _update_announced and not launcher_open():
		_update_announced = true
		_banner("Update available!", "fosh&fish %s is out — tap the Update button" % String(Updater.latest.get("version", "")),
			icon_for("ui", "xp"), Color("#2f8f9e"))
	if overlay.visible and _panel_kind == "update":
		_render_panel()

func _panel_update() -> void:
	var U = Updater
	panel_body.add_child(lbl("You have fosh&fish %s (build %d)%s" % [VERSION, U.build, " with an update installed" if U.patch_loaded else ""], 17))
	var newest: String = String(U.latest.get("version", ""))
	var status := ""
	var action: Button = null
	match U.state:
		"idle", "checking":
			status = "Checking for updates…"
		"up_to_date":
			status = "You're on the newest version."
			action = btn("Check again", C_NEUTRAL, 15, 180)
			action.pressed.connect(U.check)
		"available":
			if U.platform() == "web":
				status = "fosh&fish %s is out! Reload the page to play it." % newest
				action = btn("Reload now", Color("#3fae6a"), 17, 220)
			else:
				var mb := float(U.patch_info().get("size", 0)) / 1048576.0
				status = "fosh&fish %s is ready to download (%.1f MB). Your progress is kept." % [newest, mb]
				action = btn("Update now", Color("#3fae6a"), 17, 220)
			action.pressed.connect(U.download)
		"store":
			status = "Google Play keeps fosh&fish up to date: new versions install by themselves."
			action = btn("Open Google Play", C_NEUTRAL, 15, 220)
			action.pressed.connect(U.open_store)
		"full_needed":
			status = "fosh&fish %s is a big update and needs a new download (one time). Your progress is kept." % newest
			action = btn("Open downloads", Color("#2f8f9e"), 17, 220)
			action.pressed.connect(U.open_downloads)
		"downloading":
			status = "Downloading the update…"
		"ready":
			status = "Update downloaded and checked. Restart to play %s." % newest
			if U.platform() == "android":
				status += "
Close the game and open it again."
			action = btn("Restart now" if U.platform() == "desktop" else "Close game", Color("#3fae6a"), 17, 220)
			action.pressed.connect(U.restart)
		"error":
			status = U.error
			action = btn("Try again", C_NEUTRAL, 15, 180)
			action.pressed.connect(func():
				U.state = "idle"
				U.check())
	var st := lbl(status, 16, C_BAD if U.state == "error" else C_TEXT)
	st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel_body.add_child(st)
	if U.state == "downloading":
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 22)
		bar.value = U.progress * 100.0
		panel_body.add_child(bar)
	if action:
		var row := HBoxContainer.new()
		row.add_child(action)
		panel_body.add_child(row)
	var notes: Array = U.notes()
	if not notes.is_empty() and U.state in ["available", "full_needed", "downloading", "ready"]:
		panel_body.add_child(lbl("What's new", 18))
		for n in notes:
			var l := lbl("•  " + str(n), 15)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			panel_body.add_child(l)


func _update_test_step() -> void:
	match Updater.state:
		"available": Updater.download()
		"ready":
			_update_test_report("downloaded build %d" % int(Updater.latest.build))
			Updater.restart()
		"up_to_date", "full_needed", "error":
			_update_test_report("running %s build %d patched=%s state=%s %s" % [Updater.version, Updater.build, Updater.patch_loaded, Updater.state, Updater.error])
			get_tree().quit()

func _update_test_report(msg: String) -> void:
	var path := "user://update_test.txt"
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	f.seek_end()
	f.store_line(msg)


# =================================================================== menu
## Menu (1.1, quieter): big tiles for the places you go, a small row for the rest. A tile only says something when
## there's something to say (ready to claim, your charms, an update); what it is and its key are in its tooltip.
## Boosts, the fleet and the Store are in the Shop now, the daily rewards in Quests, the aquarium in the Fish Book.
const MENU_TILES := [      # [panel, name, icon, key, what it is]
	["shop", "Shop", "storefront", "1", "Rods, bait, boats, boosts, your fleet, upgrades, hats and Pearls"],
	["biomes", "Map", "map-trifold", "2", "Travel to other waters"],
	["inventory", "Fish Book", "book-open-text", "Tab", "Your hold, your collection and the aquarium"],
	["story", "Story", "book-bookmark", "", "How a fisherman got hooked, one water at a time"],
	["party", "Friends", "sailboat", "", "Fish together, live"],
	["quests", "Quests", "target", "7", "Quests, the daily calendar and the spin"],
	["derby", "Derby", "trophy", "", "3 minutes, one board for all"],
	["events", "Events", "confetti", "", "What's on, and the Event Shop"],
	["charms", "Charms", "sparkle", "4", "Boosts from chests that last until you prestige"],
	["prestige", "Prestige", "crown", "8", "Start over, stronger"],
	["pets", "Pets", "paw-print", "5", "Companions with buffs"],
	["achievements", "Achievements", "medal", "", "Goals, jokes and a few Pearls"],
	["wanted", "Wanted", "target", "", "Gerald, and the bounty"],
]
const MENU_MORE := [       # the small row: [panel, name, icon, key]
	["guide", "Guide", "question", "G"],
	["settings", "Settings", "gear-six", "O"],
	["account", "Account", "user-circle", ""],
	["leaderboard", "Leaderboard", "ranking", "L"],
	["stats", "Buffs", "chart-bar", "9"],
	["radio", "Radio", "music-notes", ""],
	["update", "Updates", "arrow-circle-up", ""],
]

const MENU_COLORS := {
	"shop": Color("#1d9bb0"), "biomes": Color("#f08a24"), "inventory": Color("#3b82f6"), "charms": Color("#8b5cf6"),
	"pets": Color("#ec4899"), "quests": Color("#22a06b"), "prestige": Color("#d4920f"), "stats": Color("#0ea5e9"),
	"events": Color("#f59e0b"), "leaderboard": Color("#0e7490"), "achievements": Color("#c98b1c"),
	"wanted": Color("#a8854d"), "derby": Color("#d4920f"), "party": Color("#7c5cd6"), "story": Color("#b4532a"),
}

## what a tile or a small button says beside its name, if anything: [text, color], or []
func _menu_note(kind: String) -> Array:
	match kind:
		"achievements":
			var n: int = VF.ach_ready().size()
			if n > 0: return ["%d to claim!" % n, C_GOOD]
		"charms":
			if VF.level >= 20: return ["%d / %d" % [VF.charms_total(), VFData.charm_total_cap(VF.prestige)], Color("#7c3aed")]
		"story":
			if VF.story_unread() > 0: return ["new page!", C_GOOD]
		"update":
			if Updater.state in ["available", "full_needed", "ready"]: return ["new!", C_GOOD]
		"party":
			if party != null and party.code != "":
				if party.state != "live": return ["connecting", Color("#7c5cd6")]
				return ["waiting for friends" if party.friends.is_empty() else "%d in your party" % (party.friends.size() + 1), Color("#7c5cd6")]
		"account":
			if not Backend.conflict.is_empty(): return ["choose a save", C_BAD]
			if Backend.state == "signed_in": return [Backend.display_name, C_MUTED]
	return []

func _panel_menu() -> void:
	var g := GridContainer.new()
	g.columns = clampi(int((size.x - 44.0 if compact() else 916.0) / 148.0), 3, 5 if skin.on() else 6)
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_body.add_child(g)
	for t in MENU_TILES:
		if t[0] == "wanted" and not VF.gerald_info().met: continue        # (he hasn't turned up yet)
		if not unlocked(t[0]): continue
		g.add_child(_menu_tile(t[0], t[1], t[2], t[3], t[4]))
	# one thing to look forward to
	for t in MENU_TILES:
		if not unlocked(t[0]):
			var next := _quiet("Next in here: %s, at level %d" % [t[1], UNLOCKS[t[0]][0]])
			next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			panel_body.add_child(next)
			break
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	panel_body.add_child(gap)
	var more := HFlowContainer.new()
	more.add_theme_constant_override("h_separation", 8)
	more.add_theme_constant_override("v_separation", 8)
	more.alignment = FlowContainer.ALIGNMENT_CENTER
	for t in MENU_MORE:
		var note: Array = _menu_note(t[0])
		if t[0] == "update" and note.is_empty(): continue                 # (Settings has its button too)
		var b := pill_button(t[2], t[1] + ("  ·  " + String(note[0]) if not note.is_empty() else ""), t[3], true)
		if not note.is_empty() and note[1] != C_MUTED:
			for k in ["font_color", "font_hover_color", "icon_normal_color", "icon_hover_color"]: b.add_theme_color_override(k, note[1])
		var kind: String = t[0]
		b.pressed.connect(func(): _open_panel(kind))
		more.add_child(b)
	panel_body.add_child(more)
	var by := lbl("Made by afosh", 13, C_MUTED)
	by.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel_body.add_child(by)

func _menu_tile(kind: String, title: String, icon_name: String, key: String, what: String) -> Button:
	if skin.on(): return skin.tile(kind, title, icon_name, key, what)
	var b := Button.new()
	b.name = "Tile_" + kind
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(130, 126 if is_touch() else 104)        # (phones make small type bigger, later)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.tooltip_text = what + ("   [%s]" % key if key != "" and not is_touch() else "")
	b.add_theme_stylebox_override("normal", sbox(C_PANEL2, 18, 0, Color.TRANSPARENT, 10))
	b.add_theme_stylebox_override("hover", sbox(Color.WHITE, 18, 2, C_TEAL.lightened(0.3), 10, 8))
	b.add_theme_stylebox_override("pressed", sbox(Color("#e6dfd0"), 18, 2, C_TEAL, 10))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 6)
	var note: Array = _menu_note(kind)
	var bubble := PanelContainer.new()
	var col: Color = C_GOOD if not note.is_empty() and note[1] == C_GOOD else MENU_COLORS.get(kind, C_TEAL)
	bubble.add_theme_stylebox_override("panel", sbox(col, 14, 0, Color.TRANSPARENT, 10))
	bubble.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bubble.add_child(icon(ph(icon_name), 26))
	v.add_child(bubble)
	var n := lbl(title, 16)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	var s := lbl(String(note[0]) if not note.is_empty() else " ", 12, note[1] if not note.is_empty() else C_MUTED)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER       # (every tile has the line, so the icons line up)
	v.add_child(s)
	b.add_child(v)
	b.pressed.connect(func(): AudioManager.play_click(); _open_panel(kind))
	return b

# ================================================================== phone
## The phone + FishTok live in vf_phone.gd (state in VF's FishTok section).
var phone: Control

# ---- FishTok: posts about you. Somebody saw what you just did, and posted (vf_fishtok.gd REACTS). They last the session,
# newest first: the newest opens the feed. With the phone up, it slips in as the next video and the phone says so.
const REACT_GAP := 50000                # ms: not more than one in this long
const REACT_KEEP := 4
var tok_reacts: Array = []
var tok_react_unseen := 0
var tok_react_n := 0
var _react_at := -1000000

func tok_react(kind: String, ctx: Dictionary, chance := 1.0) -> void:
	var now := Time.get_ticks_msec()
	if kind == "" or now - _react_at < REACT_GAP or randf() > chance or _recording(): return
	_react_at = now
	tok_react_n += 1
	var item: Dictionary = load("res://scripts/vf/vf_fishtok.gd").react_post(VF, kind, ctx, tok_react_n)
	tok_reacts.push_front(item)
	if tok_reacts.size() > REACT_KEEP: tok_reacts.resize(REACT_KEEP)
	if phone != null and phone.visible and not phone._closing: phone.on_react(item)
	else: tok_react_unseen += 1

## What in this catch would anyone post about? The rarer the thing, the surer the post.
func _tok_on_trip(res: Dictionary) -> void:
	if not res.get("ok", false): return
	var fish: Dictionary = res.get("fish", {})
	var names: Array = VFData.BIOMES[VF.biome].fish
	var best: String = VF._tok_best_fish(fish)
	var n := int(res.get("count", 0))
	var ctx := {"fish": best if best != "" else String(names[randi() % 3]), "n": n, "biome": VF.biome}
	var tier := String(res.get("chest", {}).get("tier", ""))
	for f in fish:                                     # a hundred of them, five hundred, a thousand...
		var total := int(VF.discovered.get(f, 0))
		for mark in [100, 500, 1000, 5000, 10000, 50000]:
			if total >= mark and total - int(fish[f]) < mark:
				tok_react("union", {"fish": f, "n": mark, "biome": VF.biome})
				return
	if String(res.get("size", {}).get("kind", "")) == "giant":
		tok_react("giant", {"fish": String(res.size.fish), "n": int(res.size.cm), "biome": VF.biome})
	elif not (res.get("new_species", []) as Array).is_empty():
		tok_react("new", {"fish": String(res.new_species[-1]), "biome": VF.biome})
	elif tier in ["rare", "epic", "legendary", "artifact", "super"]:
		ctx["tier"] = tier
		tok_react("chest", ctx, 0.7)
	elif String(res.get("reel", "")) == "lose":
		tok_react("escape", ctx, 0.5)
	elif n == 0:
		tok_react("blank", ctx, 0.6)
	elif best == String(names[-1]):
		tok_react("top", ctx, 0.6)
	elif n >= 12:
		tok_react("haul", ctx, 0.3)
	elif String(res.get("reel", "")) == "win":
		tok_react("reeled", ctx, 0.25)
	elif tok_react_n == 0 and VF.stats.trips >= 8:     # nobody's posted about you yet: somebody ought to
		tok_react("top", ctx)

func _open_phone() -> void:
	if phone != null and phone.visible and not phone._closing:
		phone.close()                          # (docked, the Phone pill and P are within reach: the same button puts it away)
		return
	if phone == null:
		phone = load("res://scripts/vf/vf_phone.gd").new()
		phone.main = self
		add_child(phone)
	if overlay.visible: _close_panel()
	move_child(phone, get_child_count() - 1)
	phone.open()

## The full-screen phone blocks the game (no casting, no mini-game); a docked one sits beside it and doesn't.
func _phone_open() -> bool:
	return phone != null and phone.visible and not phone.docked

## The phone has the keyboard: full screen, or docked with the pointer on it. W/S/arrows scroll FishTok then and
## Space pauses its video: they must not steer the boat or cast.
func phone_owns_keys() -> bool:
	return phone != null and phone.visible and (not phone.docked or phone._pointer_on_phone() or get_viewport().gui_get_focus_owner() is LineEdit)    # (typing a comment: Space is a space)

# ---- the dock: FishTok beside the game
var dock_w := 0.0                              # how much of the window's right side the phone takes (0 = none)
var _dock_tw: Tween

## Make room for the docked phone (or give the room back): this node's right edge slides in, and the stage and the
## interface follow on their own, they are anchored to it.
func set_dock(w: float, animate := true) -> void:
	if _dock_tw: _dock_tw.kill()
	if not animate or not is_inside_tree():
		_set_dock_w(w)
		_layout_panel.call_deferred()
		return
	_dock_tw = create_tween()
	_dock_tw.tween_method(_set_dock_w, dock_w, w, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_dock_tw.tween_callback(_layout_panel)

func _set_dock_w(v: float) -> void:
	dock_w = v
	offset_right = -v

## Video recordings and the store screenshots show the phone full screen, the way they were made.
func _recording() -> bool:
	var args := OS.get_cmdline_user_args()
	return "--play-shots" in args or "--tour" in args or Backend.RECORDING_FLAGS.any(func(f): return f in args)

## the flame and "+50%" for today's FishTok trending fish (Fish Book): short, so a narrow card keeps the fish's name on one line
func _trend_tag() -> Control:
	var p := PanelContainer.new()
	var sb := sbox(Color("#ff6a2b"), 999, 0, Color.TRANSPARENT, 0)
	sb.content_margin_left = 8
	sb.content_margin_right = 9
	sb.content_margin_top = 2
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	h.add_child(icon(ph("fire"), 13))
	h.add_child(lbl("+50%", 12, Color.WHITE))
	p.add_child(h)
	p.tooltip_text = "Trending on FishTok today: sells for +50% until midnight (UTC)"
	return p

## godot --path . -- --capture=DIR --phone-test : a mid-game save (never saved),
## then the phone: every post type, a like, comments, the challenge claim,
## profile + milestone claim, discover, inbox, your posts, home screen.
func _phone_test(dir: String) -> void:
	VF.autosave = false
	VF._apply(VF._defaults.duplicate(true))
	VF.tok_dock = false                    # (this test shoots the full-screen phone: --dock-test is the docked one)
	VF.tutorial = 99
	VF.player_name = "afosh"
	VF.level = 34
	VF.money = 18450
	VF.owned_rods = ["Plastic Rod", "Improved Rod", "Steel Rod"]
	VF.rod = "Steel Rod"
	VF.boats_owned = 2
	VF.bait_stock = {"Leeches": 140}
	VF.bait = "Leeches"
	for f in VFData.BIOMES["River"].fish: VF.discovered[f] = 40
	VF.inventory = {VF.trending_fish(): 12, "Raw Salmon": 30}
	var now := Time.get_unix_time_from_system()
	VF._tok_post("species", {"fish": "Pufferfish"}, 3.6, true, now - 7200)
	VF._tok_post("haul", {"count": 21, "fish": "Cod", "biome": "River"}, 3.8, true, now - 5400)
	VF._tok_post("chest", {"tier": "epic"}, 4.5, true, now - 3000)
	VF._tok_post("level", {"level": 25}, 4.1, true, now - 1500)
	VF._tok_post("species", {"fish": "Tropical Fish"}, 3.2, true, now - 400)
	VF.tok_banked_followers = 1180         # an established creator: 100 and 1K are claimable
	VF.tok_banked_likes = 9800
	VF.tok_challenge()
	VF.tok_ch_prog = int(VF.tok_ch.goal)   # today's challenge is done
	VF.changed.emit()
	_coach_show()
	print("PHONE trending=%s challenge=%s followers=%d likes=%d badge=%d" % [VF.trending_fish(), VF.tok_challenge_text(),
		VF.tok_followers(), VF.tok_likes(), VF.tok_badge()])
	await _wait(1.0)
	pill_badge(phone_btn, VF.tok_badge())
	await _shot(dir + "/phone_00_hud_badge.png")
	_open_panel("inventory")
	await _wait(0.4)
	await _shot(dir + "/phone_01_fishbook_trending.png")
	_close_panel()
	_open_phone()
	await _wait(0.12)
	await _shot(dir + "/phone_02_sliding_up.png")
	await _wait(1.0)
	await _shot(dir + "/phone_03_trend.png")
	var n := 4
	for kind in ["npc", "challenge", "tip", "ad", "mine"]:
		phone.debug_goto(kind)
		await _wait(0.9)
		await _shot(dir + "/phone_%02d_%s.png" % [n, kind])
		n += 1
	phone.feed.go(phone.feed.index + 1)
	await _wait(0.9)
	await _shot(dir + "/phone_%02d_next.png" % n)
	phone.debug_goto("npc")
	await _wait(0.5)
	phone.feed.current().double_tap(Vector2(150, 260))
	await _wait(0.2)
	await _shot(dir + "/phone_10_double_tap_like.png")
	await _wait(0.6)
	phone.open_comments(phone.feed.current().item)
	await _wait(0.5)
	await _shot(dir + "/phone_11_comments.png")
	phone._close_sheet()
	phone.debug_goto("challenge")
	await _wait(0.4)
	var m0: int = VF.money
	phone.on_claim_challenge(phone.feed.current())
	await _wait(0.7)
	await _shot(dir + "/phone_12_challenge_claimed.png")
	print("PHONE challenge paid %d, claim again -> %s" % [VF.money - m0, VF.tok_claim_challenge().get("error", "PAID TWICE?!")])
	phone.show_page("profile")
	await _wait(0.7)
	await _shot(dir + "/phone_13_profile.png")
	m0 = VF.money
	phone.claim_milestone(100)
	await _wait(0.7)
	await _shot(dir + "/phone_14_profile_claimed.png")
	print("PHONE milestone 100 paid %d, again -> %s" % [VF.money - m0, VF.tok_claim_milestone(100).get("error", "PAID TWICE?!")])
	phone.show_page("discover")
	await _wait(0.6)
	await _shot(dir + "/phone_15_discover.png")
	phone.show_page("inbox")
	await _wait(0.6)
	await _shot(dir + "/phone_16_inbox.png")
	phone._open_viewer(2)
	await _wait(0.8)
	await _shot(dir + "/phone_17_my_post.png")
	phone.go_home()
	await _wait(0.6)
	await _shot(dir + "/phone_18_home.png")
	phone.close()
	await _wait(0.7)
	await _shot(dir + "/phone_19_closed.png")


## godot --path . --resolution 1280x720 -- --capture=DIR --dock-test [--touch --ui-dp=390]
## FishTok docked beside the game: the game keeps playing (a tap casts, the Reel it in! round runs next to the phone),
## the Menu opens in the room that's left, the phone goes full screen and back, and the game gets its room back when
## the phone goes away. Prints DOCK PASS/FAIL lines. Never saves.
func _dock_test(dir: String) -> void:
	VF.autosave = false
	_veteran("River")
	VF.tutorial = 99
	VF.tok_dock = true
	VF.tok_dock_tip = true                       # (no tip toast over the shots)
	var full := size
	var win := func(p: Vector2) -> Vector2: return get_viewport().get_final_transform() * p    # layout -> window pixels
	await _wait(1.0)
	_open_phone()
	await _wait(1.0)
	await _shot(dir + "/dock_0_docked.png")
	if phone._dock_plan().is_empty():
		_dock_check(not phone.docked and _phone_open(), "no room to dock in a window this shape: the phone stays full screen")
		await _shot(dir + "/dock_x_too_narrow.png")
		return
	_dock_check(phone.docked and phone.visible, "the phone opens docked")
	_dock_check(not _phone_open(), "a docked phone doesn't block the game")
	_dock_check(dock_w > 200.0 and absf(size.x - (full.x - dock_w)) < 1.0, "the game made room: %d of %d px wide" % [int(size.x), int(full.x)])
	_dock_check(absf(stage.size.x - size.x) < 1.0, "the stage follows (%d px wide)" % int(stage.size.x))
	var box: Rect2 = phone.device.get_global_transform() * Rect2(Vector2.ZERO, Vector2(340, 676))
	_dock_check(box.position.x >= size.x - 1.0 and box.end.x <= full.x + 1.0, "the phone stands in the strip (%d..%d)" % [int(box.position.x), int(box.end.x)])
	var boat: Vector2 = stage.boat_screen()
	_dock_check(Rect2(Vector2.ZERO, size).has_point(boat), "the boat is still in view at %d,%d" % [int(boat.x), int(boat.y)])
	# a tap on the water casts with the phone up
	var trips0: int = VF.stats.trips
	_tap(win.call(boat + Vector2(-110, 90)))
	await _wait(3.5)
	await _shot(dir + "/dock_1_casting.png")
	_dock_check(VF.stats.trips > trips0, "a tap on the water casts with the phone docked (trips %d -> %d)" % [trips0, VF.stats.trips])
	# Reel it in! runs beside the phone
	_set_catch_mode("reel")
	VF.reel_rounds = VFData.ROOKIE_ROUNDS
	VF._last_cast_ms = -100000
	_do_cast()
	var waited := 0.0
	while minigame == null and waited < 8.0:
		await _wait(0.25)
		waited += 0.25
	_dock_check(minigame != null, "the Reel it in! round starts beside the docked phone")
	if minigame != null:
		minigame.auto = "win"
		await _wait(1.6)
		await _shot(dir + "/dock_2_reel_it_in.png")
		var card_rect: Rect2 = minigame.card.get_global_rect()
		_dock_check(card_rect.end.x <= size.x + 1.0 and card_rect.position.x >= -1.0, "...and its card stays in the game's area (%d..%d of %d)" % [int(card_rect.position.x), int(card_rect.end.x), int(size.x)])
		while minigame != null and is_instance_valid(minigame) and minigame.phase != "end":
			await get_tree().process_frame
		await _wait(2.0)
	_set_catch_mode("relax")
	# the Menu opens in the room that's left
	_open_panel("menu")
	await _wait(0.7)
	await _shot(dir + "/dock_3_menu.png")
	var pb: Rect2 = panel_box.get_global_rect()
	_dock_check(pb.end.x <= size.x + 1.0 and pb.position.x >= -1.0, "the Menu opens in the room that's left (%d..%d of %d)" % [int(pb.position.x), int(pb.end.x), int(size.x)])
	_close_panel()
	await _wait(0.4)
	# full screen and back
	phone.toggle_dock()
	await _wait(1.0)
	await _shot(dir + "/dock_4_full_screen.png")
	_dock_check(not phone.docked and phone.dim.visible and absf(size.x - full.x) < 1.0 and _phone_open(), "full screen: the whole window again, and the game waits behind the dim")
	phone.toggle_dock()
	await _wait(1.0)
	await _shot(dir + "/dock_5_docked_again.png")
	_dock_check(phone.docked and dock_w > 200.0 and not _phone_open(), "and docked again")
	# the Phone button puts it away, and the game takes its room back
	_open_phone()
	await _wait(0.9)
	await _shot(dir + "/dock_6_away.png")
	_dock_check(not phone.visible and absf(size.x - full.x) < 1.0 and is_zero_approx(dock_w), "put away: the game has its whole window back")
	# a player who chose full screen gets full screen
	VF.tok_dock = false
	_open_phone()
	await _wait(1.0)
	_dock_check(not phone.docked and _phone_open(), "a player who chose full screen gets it")
	phone.close()
	await _wait(0.8)
	print("DOCK done")

func _dock_check(ok: bool, what: String) -> void:
	print("DOCK %s %s" % ["PASS" if ok else "FAIL", what])

## godot --path . --resolution 1280x720 -- --capture=DIR --derby-test --derby-secs=25 [--touch --ui-dp=390]
## A short Fishing Derby played by the mini-game's own winner: the panel, the 3-2-1, rounds, the clock, the results.
## Prints DERBY PASS/FAIL lines. Never saves.
func _derby_test(dir: String) -> void:
	VF.autosave = false
	_veteran("River")
	VF.tutorial = 99
	var money0: int = VF.money
	var trips0: int = VF.stats.trips
	_open_panel("derby")
	await _wait(0.8)
	await _shot(dir + "/derby_0_panel.png")
	derby.start()
	await _wait(1.3)
	await _shot(dir + "/derby_1_countdown.png")
	var shot_round := false
	var cast_blocked := true
	while derby.running:
		if minigame != null and is_instance_valid(minigame):
			if minigame.auto == "": minigame.auto = "win"
			if not shot_round and minigame.phase == "play" and derby.rounds >= 2:
				shot_round = true
				await _shot(dir + "/derby_2_round.png")
		elif derby.t_left > 1.0:
			_do_cast()                                    # (between rounds a tap must not cast)
			if VF.stats.trips != trips0: cast_blocked = false
		await get_tree().process_frame
	await _wait(0.9)
	await _shot(dir + "/derby_3_results.png")
	var r: Dictionary = derby.last
	_dock_check_named("DERBY", r.get("rounds", 0) >= 3 and r.get("wins", 0) == r.get("rounds", -1), "a run plays round after round (%d rounds, %d won)" % [r.get("rounds", 0), r.get("wins", 0)])
	_dock_check_named("DERBY", int(r.get("score", 0)) > 10 * int(r.get("rounds", 0)), "wins in a row score more (%d points)" % int(r.get("score", 0)))
	_dock_check_named("DERBY", int(r.get("pay", 0)) > 0 and VF.money > money0, "the run pays (%s)" % money_str(int(r.get("pay", 0))))
	_dock_check_named("DERBY", cast_blocked and VF.stats.trips == trips0, "no casting during the run, and its rounds catch no fish")
	_dock_check_named("DERBY", _panel_kind == "derby" and overlay.visible and VF.derby_best_now() == int(r.get("score", -1)), "the results open in the Derby panel, and it's this week's best")
	_dock_check_named("DERBY", VF.reel_lose_streak == 0, "Derby rounds don't touch the Reel it in! easing")
	print("DERBY done")

func _dock_check_named(tag: String, ok: bool, what: String) -> void:
	print("%s %s %s" % [tag, "PASS" if ok else "FAIL", what])


## godot --path . --write-movie OUT.avi --fixed-fps 30 -- --reel05
## clean footage of the 0.5 features for the trailer (tools/video/edit05.py): MARK lines as in _reel().
func _reel05() -> void:
	VF.autosave = false
	AudioManager.music_on = true
	AudioManager.sfx_on = true
	AudioManager.apply_settings()
	# 1) hero: a veteran cruise ship hauling in
	_veteran("Ocean")
	VF.tutorial = 99
	_coach_show()
	await _wait(1.0)
	for i in 3:
		await _wait(0.3)
		_mark("hero")
		_cast_tap()
		await _wait(1.8)
	# 2) a fresh start: tap the water
	VF._apply(VF._defaults.duplicate(true))
	VF.tutorial = 99
	VF.catch_mode = "relax"
	VF.changed.emit()
	_coach_show()
	await _wait(1.0)
	for i in 2:
		await _wait(0.3)
		_mark("tap")
		_cast_tap()
		await _wait(1.7)
	# 3) Reel it in!: a won mini-game
	_set_catch_mode("reel")
	await _wait(0.6)
	VF._last_cast_ms = -100000
	_mark("mg_cast")
	_cast_tap()
	while minigame == null:
		await get_tree().process_frame
	var mg = minigame
	mg.auto = "win"
	await _wait(0.4)
	_mark("mg_play")
	while is_instance_valid(mg) and mg.phase != "end":
		await get_tree().process_frame
	_mark("mg_win")
	while minigame != null:
		await get_tree().process_frame
	await _wait(0.5)
	_mark("mg_after")
	await _wait(1.0)
	_set_catch_mode("relax")
	# 4) the captain: a little dance
	_mark("dance")
	stage.react("dance")
	await _wait(2.4)
	# 5) sail through the sea lane: River -> Volcanic
	_veteran("River")
	VF.level = 3000
	VF.changed.emit()
	await _wait(1.0)
	_mark("sail_go")
	var t0 := Time.get_ticks_msec()
	var marked_wipe := false
	while Time.get_ticks_msec() - t0 < 14000:
		if sail.state == "idle" and VF.biome == "River": sail._helm(1)
		else: sail._helm(0)
		if not marked_wipe and sail.wipe_k > 0.3:
			marked_wipe = true
			_mark("sail_wipe")
		if VF.biome == "Volcanic" and sail.state == "idle": break
		await get_tree().process_frame
	sail._helm(0)
	_mark("sail_arrive")
	await _wait(1.6)
	# 6) FishTok
	_open_phone()
	await _wait(1.2)
	_mark("phone")
	await _wait(2.4)
	if phone and phone.has_method("go_home"): phone.go_home()
	await _wait(0.8)
	_mark("phone_home")
	await _wait(1.6)
	if phone: phone.close(false)
	await _wait(0.6)
	# 7) new boats across the biomes
	for b in ["Sky", "Space", "Alien", "Abyss"]:
		_veteran(b)
		await _wait(0.6)
		_mark("boat_" + b)
		_cast_tap()
		await _wait(1.6)
	# 8) wide hero for the end
	_veteran("Ocean")
	await _wait(0.6)
	for i in 2:
		_mark("end")
		_cast_tap()
		await _wait(1.8)
	get_tree().quit()


## godot --path . --write-movie OUT.avi --fixed-fps 30 -- --reelyt [--backend-url=http://127.0.0.1:54321 --backend-key=test]
## footage for the YouTube edit (tools/video/edit_yt.py): everything in 0.5 incl. online accounts
## (against tools/mock_supabase.py, never the live project) and in-game updates. MARK lines as in _reel().
func _boat_show(biome: String, boat: String) -> void:
	_veteran(biome)
	VF.boats_owned = VFData.BOAT_ORDER.find(boat) + 1
	VF.changed.emit()

func _reel_yt() -> void:
	VF.autosave = false
	AudioManager.music_on = true
	AudioManager.sfx_on = true
	AudioManager.apply_settings()
	VF.sail_hint = true                       # no "WASD to sail" hint in the footage
	_veteran("Ocean")
	VF.sail_hint = true
	VF.tutorial = 99
	_coach_show()
	await _wait(1.0)
	for i in 3:
		await _wait(0.3)
		_mark("hero")
		_cast_tap()
		await _wait(1.8)
	# fresh start: tap the water
	VF._apply(VF._defaults.duplicate(true))
	VF.tutorial = 99
	VF.sail_hint = true
	VF.catch_mode = "relax"
	VF.changed.emit()
	_coach_show()
	await _wait(1.0)
	for i in 2:
		await _wait(0.3)
		_mark("tap")
		_cast_tap()
		await _wait(1.7)
	# Reel it in!
	_set_catch_mode("reel")
	await _wait(0.6)
	VF._last_cast_ms = -100000
	_mark("mg_cast")
	_cast_tap()
	while minigame == null:
		await get_tree().process_frame
	var mg = minigame
	mg.auto = "win"
	await _wait(0.4)
	_mark("mg_play")
	while is_instance_valid(mg) and mg.phase != "end":
		await get_tree().process_frame
	_mark("mg_win")
	while minigame != null:
		await get_tree().process_frame
	await _wait(0.6)
	_set_catch_mode("relax")
	# the captain: dance, then a fist pump
	_mark("dance")
	stage.react("dance")
	await _wait(2.2)
	_mark("happy")
	stage.react("happy")
	await _wait(2.0)
	# sail through the lane: River -> Volcanic
	_veteran("River")
	VF.sail_hint = true
	VF.level = 3000
	VF.changed.emit()
	await _wait(1.0)
	_mark("sail_go")
	var t0 := Time.get_ticks_msec()
	var marked_wipe := false
	while Time.get_ticks_msec() - t0 < 14000:
		if sail.state == "idle" and VF.biome == "River": sail._helm(1)
		else: sail._helm(0)
		if not marked_wipe and sail.wipe_k > 0.3:
			marked_wipe = true
			_mark("sail_wipe")
		if VF.biome == "Volcanic" and sail.state == "idle": break
		await get_tree().process_frame
	sail._helm(0)
	await _wait(0.3)
	_mark("sail_arrive")
	await _wait(1.6)
	# FishTok
	_open_phone()
	await _wait(1.2)
	_mark("phone")
	await _wait(2.6)
	if phone: phone.close(false)
	await _wait(0.5)
	# online: sign in (test server) -> cloud save -> leaderboard
	_veteran("Ocean")
	VF.level = 248
	VF.stats.money_earned = 4_200_000_000
	VF.changed.emit()
	if Backend.configured() and Backend.account_file != "user://account.cfg":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Backend.account_file))
		_open_panel("account", "Account")
		await _wait(0.5)
		Backend.sign_up("captain%d@example.com" % (int(Time.get_unix_time_from_system()) % 100000), "hunter22", "afosh")
		var t1 := Time.get_ticks_msec()
		while not (Backend.state == "signed_in" and Backend.sync_state == "ok") and Time.get_ticks_msec() - t1 < 8000:
			await get_tree().process_frame
		_render_panel()
		await _wait(0.5)
		_mark("acct_in")
		await _wait(2.2)
		Backend.load_leaderboard()
		_open_panel("account", "Leaderboard")
		await _wait(1.0)
		_render_panel()
		_mark("acct_board")
		await _wait(2.4)
		_close_panel()
	# in-game updates (the real panel, driven through its states)
	Updater.latest = {"version": "0.5.4", "build": Updater.build + 1, "notes": ["New fish", "Faster casting"],
		"patches": {str(Updater.base_build): {Updater.platform(): {"size": 2568192}}}}
	Updater.state = "available"
	_open_panel("update")
	await _wait(0.6)
	_mark("upd_avail")
	await _wait(1.0)
	Updater.state = "downloading"
	for k in 21:
		Updater.progress = k / 20.0
		Updater.status_changed.emit()
		await _wait(0.05)
	Updater.state = "ready"
	Updater.status_changed.emit()
	_mark("upd_ready")
	await _wait(1.4)
	_close_panel()
	Updater.state = "idle"
	Updater.latest = {}
	# the boat parade
	for bb in [["Ocean", "Speedboat"], ["Ocean", "Yacht"], ["Ocean", "Cruise Ship"], ["Ocean", "Gold Boat"],
			["Sky", "Sky Cruiser"], ["Space", "Space Shuttle"], ["Alien", "Alien Raft"], ["Abyss", "Dark Explorer"]]:
		_boat_show(bb[0], bb[1])
		await _wait(0.5)
		_mark("boat_" + bb[1].replace(" ", "_"))
		_cast_tap()
		await _wait(1.4)
	# wide hero for the end
	_veteran("Ocean")
	await _wait(0.6)
	for i in 2:
		_mark("end")
		_cast_tap()
		await _wait(1.8)
	get_tree().quit()
