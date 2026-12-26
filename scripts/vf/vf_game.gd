extends Node
## Virtual Fisher game simulation (autoload "VF").
## All formulas follow the wiki/encyclopedia; see vf_data.gd for sources.

signal changed
signal trip_done(result: Dictionary)
signal leveled_up(new_level: int, money_reward: int)
signal toast(text: String, kind: String)
signal goal_done(text: String, reward: String, chest: Dictionary)
signal event_started(id: String)
signal event_ended(id: String, boss_caught: bool)
signal shiny_ticket(species: String)       # a catch earned a shiny roll: the UI asks the server (Backend.try_shiny)
signal crew_trip(n: int)                   # the fleet landed n fish (vf_idle_ui: a splash by a crew boat, the hold grows)
signal offline_ready(r: Dictionary)        # back from being away: what the crews caught waits in `offline`
signal charms_found(got: Dictionary, chest: String)   # charms came in (kind -> how many), from a chest of that tier ("" none): the banner
signal chest_found(out: Dictionary, from: String)     # a chest opened that wasn't your cast's (worker | reward): the banner says what

const SAVE_PATH := "user://vf_save.json"
var save_file := SAVE_PATH                # where this game saves (tests save somewhere else). Beside it: .tmp, a save
                                          # being written, and .bak, the save before the last one
## what every save has (Backend.save_valid checks a cloud save for the same)
const SAVE_KEYS := ["name", "prestige", "level", "xp", "money", "biome", "rod", "bait", "pet", "owned_rods", "boats_owned",
	"bait_stock", "inventory", "exotics", "hooks", "upgrades", "specials", "league", "perks", "charms", "pets",
	"trips_without_pet", "boosts", "personal_boosters", "personal_until", "stats", "quest_day", "quest_progress",
	"quest_claimed", "week_key", "week_trips", "week_hooks", "daily_last", "daily_streak"]
## 2 (the update after 1.0.0): six new achievements, whose "claimed" marks a 1.0.0 install would drop and re-upload (so
## their rewards could be claimed twice). With 2, a 1.0.0 install refuses a newer cloud save and asks for the update.
## 3 (the update after 1.1.0): fish sizes. A 1.1.0 install would drop your records and upload the save without them.
const SAVE_VERSION := 3
const MAX_LEVEL := 25000

var rng := RandomNumberGenerator.new()
var _xp_table := PackedInt64Array()
var _money_table := PackedInt64Array()

# --- persistent state ---
var player_name := "Fisher"
var prestige := 0
var level := 1
var xp := 0
var money := 0
var biome := "River"
var rod := "Plastic Rod"
var bait := ""
var pet := ""
var owned_rods: Array = ["Plastic Rod"]
var boats_owned := 0                       # boats are bought in order
var bait_stock := {}
var inventory := {}
var exotics := {"gold": 0, "emerald": 0, "lava": 0, "diamond": 0, "azure": 0}
var hooks := 0
var upgrades := {}
var specials := {}
var league := {}
var perks := {}
var charms := {}                           # id -> charms collected
var pets := {}                             # name -> {"level", "xp"}
var trips_without_pet := 0
var boosts := {"fish": 0.0, "treasure": 0.0, "worker": 0.0}   # unix expiry
var personal_boosters := 0
var personal_until := 0.0
var stats := {"trips": 0, "fish": 0, "chests": 0, "charms": 0, "money_earned": 0, "sells": 0, "bait_casts": 0}
var discovered := {}                      # species -> total ever caught (fishdex)
var goals_done := 0                       # STARTER_GOALS completed (in order)
var tutorial := 0                         # onboarding step (UI)
var ducks := 0                            # rubber ducks found (vf_fun.gd). Nobody knows why.
var story_seen: Array = []                # the story's pages (biomes) that have been read (vf_story.gd)
var sail_hint := false                    # the one-time "drag the boat / WASD to sail" hint was shown
var catch_mode := "reel"                  # "reel" (mini-game, VFData.MINIGAME_*) | "relax" (wait the cooldown). Saves without it: relax
var reel_rounds := 0                      # rounds of Reel it in! played: the first few are easier (VFData.ROOKIE_ROUNDS)
var reel_lose_streak := 0                 # rounds of Reel it in! lost in a row (not saved): after two the next is easier (VFData.STREAK_EASE)
var quest_day := ""
var quest_progress := {}
var quest_claimed := {}
var week_key := ""
var week_trips := 0
var week_hooks := 0
var daily_last := 0.0
var daily_streak := 0
var worker_fish_total := 0

# --- runtime ---
var _last_cast_ms := -100000
var _cd_override := -1.0                  # cooldown of the last cast when it was not the normal one (mini-game win)
var reel_result := ""                     # "win" / "lose" while cast_reel() runs (-> result "reel")
var _reel_biter := ""                     # the fish you beat, while cast_reel() runs
var world := {"weather": "clear", "night": false, "dusk": false}     # the sky over the biome now (vf_world.gd keeps it; never saved)
var cast_bonus := {}                      # for the next cast only: a hot spot or a wish {kind, bull, fish, quality, chest} (vf_world.gd)
var _worker_accum := 0.0
var _day_tick := 0.0
var _rebirth_told := false                # the "Rebirth ready!" toast was shown (once a run, once a session)

var _defaults := {}

func _init() -> void:
	rng.randomize()
	_load_levels()
	_defaults = to_dict().duplicate(true)
	_tok_connect()                         # FishTok: auto-posts + daily challenge progress

func _ready() -> void:
	_migrate_old_user_dir()
	load_game()
	_roll_quest_day()

func _process(delta: float) -> void:
	_ev_tick(delta)
	_idle_tick(delta)
	_day_tick += delta
	if _day_tick >= 30.0:                      # a new day (UTC) with the game open: the quests start over without waiting for a cast
		_day_tick = 0.0
		var day := quest_day
		_roll_quest_day()
		if quest_day != day: changed.emit()
	if is_boost_active("worker"):
		_worker_accum += delta
		var cd := worker_cooldown()
		while _worker_accum >= cd:
			_worker_accum -= cd
			_worker_trip()
	else:
		_worker_accum = 0.0

# ------------------------------------------------------------------ levels
func _load_levels() -> void:
	var f := FileAccess.open("res://data/vf/levels.txt", FileAccess.READ)
	if f == null:
		push_error("levels.txt missing")
		return
	_xp_table.resize(MAX_LEVEL + 1)
	_money_table.resize(MAX_LEVEL + 1)
	while not f.eof_reached():
		var line := f.get_line()
		if line.is_empty() or line.begins_with("#"):
			continue
		var parts := line.split(",")
		var lvl := int(parts[0])
		if lvl <= MAX_LEVEL:
			_xp_table[lvl] = int(parts[1])
			_money_table[lvl] = int(parts[2])

func xp_to_next(lvl: int = -1) -> int:
	if lvl < 0: lvl = level
	if lvl >= MAX_LEVEL or lvl >= _xp_table.size(): return 0
	return _xp_table[lvl]

func levelup_money(lvl: int) -> int:
	if lvl < 0 or lvl >= _money_table.size(): return 0
	return _money_table[lvl]

func add_xp(amount: int) -> void:
	xp += amount
	while level < MAX_LEVEL and xp_to_next() > 0 and xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		var lvl := level                       # (a quest's XP below can raise it again before this one was told)
		var reward := levelup_money(lvl)
		money += reward
		leveled_up.emit(lvl, reward)
		for b in VFData.BIOME_ORDER:
			if VFData.BIOMES[b].level == lvl and lvl > 1:
				toast.emit("New biome unlocked: %s!" % b, "unlock")
		_quest_add("levelups", 1)

# ------------------------------------------------------------ multipliers
func up(id: String) -> int: return int(upgrades.get(id, 0))
func sp(id: String) -> int: return int(specials.get(id, 0))
func lg(id: String) -> int: return int(league.get(id, 0))
func pk(id: String) -> int: return int(perks.get(id, 0))

func charm_tier(id: String) -> int:
	var n := int(charms.get(id, 0))
	# tier t needs t charms -> t(t+1)/2 total
	return mini(int((sqrt(8.0 * n + 1.0) - 1.0) / 2.0), VFData.charm_tier_cap(prestige))

func charms_total() -> int:
	var s := 0
	for id in VFData.CHARM_ORDER:
		s += mini(int(charms.get(id, 0)), VFData.charm_total_cap(prestige) / 8)
	return s

func stat_mult() -> float:
	return (1.0 + 0.02 * sp("statistician")) * (1.0 + 0.10 * pk("international_ties"))

func bait_eff() -> float:
	return 1.0 + 0.15 * sp("bait_lover") + 0.10 * lg("bait_helper")

func has_bait() -> bool:
	return bait != "" and int(bait_stock.get(bait, 0)) > 0

func bait_stat(key: String) -> float:
	if not has_bait(): return 0.0
	return float(VFData.BAITS[bait].get(key, 0.0)) * bait_eff()

func pet_level_cap() -> int:
	return 100 + 5 * lg("pet_helper")

func pet_stat(key: String, pet_name: String = "") -> float:
	if pet_name == "": pet_name = pet
	if pet_name == "" or not pets.has(pet_name): return 0.0
	var b: Dictionary = VFData.PETS[pet_name].buffs
	if not b.has(key): return 0.0
	var lv := int(pets[pet_name].level)
	var pct: float = b[key][0] + b[key][1] * lv
	return pct / 100.0 * (1.0 + bait_stat("pet_eff"))

func fish_catch_mult() -> float:
	return (1.0 + 0.025 * charm_tier("endurance") + 0.05 * sp("aquatic_expert") + 0.25 * pk("fish_whisperer")
		+ pet_stat("catch") + bait_stat("catch")) * stat_mult()

func fish_quality_mult() -> float:
	return maxf(0.1, 1.0 + 0.05 * up("better_fish") + 0.40 * pk("virtual_fisher") + pet_stat("quality")
		+ bait_stat("quality")) * stat_mult()

func marketing_mult() -> float:
	var t := charm_tier("marketing")
	if t <= 50: return pow(1.05, t)
	return (1.0 + 0.05 * (t - 50)) * pow(1.05, 50)

func sell_mult() -> float:
	return (1.0 + 0.05 * up("salesman") + 0.05 * sp("fish_ovens") + 0.15 * sp("ultimate_salesman")
		+ 0.40 * pk("business_education") + 0.20 * pk("virtual_fisher")) * marketing_mult() * stat_mult() * extra_money_mult()

## 1.0: the easier economy, Supporter Pack perks, the shiny collection, Golden Hour and Double Money (ads)
func extra_money_mult() -> float:
	return VFData.EASE * (1.0 + perk("money") + shiny_bonus()) * event_mult("money") * (2.0 if money2x_left() > 0.0 else 1.0) * (1.0 + book_bonus(biome))

## Beginner's Luck (not in the bot): new players level faster so chests and boosts
## (level 10) arrive in the first session. x3 below level 10, fading to x1 at level 25.
## First run only (prestige 0).
func beginner_mult(lvl: int = -1) -> float:
	if lvl < 0: lvl = level
	if prestige > 0 or lvl >= VFData.BEGINNER_END: return 1.0
	if lvl < 10: return VFData.BEGINNER_XP
	return lerpf(VFData.BEGINNER_XP_AT10, 1.0, float(lvl - 10) / float(VFData.BEGINNER_END - 10))

func xp_mult() -> float:
	return beginner_mult() * maxf(0.1, 1.0 + 0.10 * up("experienced") + 0.15 * sp("highly_experienced") + 0.35 * pk("ancient_one")
		+ 0.20 * pk("virtual_fisher") + 0.05 * charm_tier("experience") + pet_stat("xp") + bait_stat("xp")) * stat_mult() \
		* VFData.EASE * (1.0 + perk("xp"))

func treasure_boost_mult() -> float:
	if not is_boost_active("treasure"): return 1.0
	return 1.5 + 0.05 * sp("boost_booster") + 0.05 * lg("fishing_frenzy")

func treasure_chance() -> float:
	var r: Dictionary = VFData.RODS[rod]
	var m := (1.0 + 0.05 * up("more_chests") + 0.025 * charm_tier("treasure") + bait_stat("tc") + pet_stat("tc")) * stat_mult()
	return clampf(r.tc * m * treasure_boost_mult() * event_mult("treasure"), 0.0, 1.0)

func treasure_quality() -> float:
	var r: Dictionary = VFData.RODS[rod]
	return (1.0 + r.tq) * (1.0 + 0.10 * up("better_chests") + 0.025 * charm_tier("quality") + bait_stat("tq")
		+ pet_stat("tq")) * stat_mult() * event_mult("tq")

func cooldown() -> float:
	var cd := VFData.BASE_COOLDOWN + float(VFData.BIOMES[biome].cd_add) - 0.25 * boats_owned - 0.05 * charm_tier("haste")
	return maxf(VFData.MIN_COOLDOWN, cd) * event_mult("cooldown")      # Fish Frenzy halves it

func booster_buff() -> float:
	return 1.75 if Time.get_unix_time_from_system() < personal_until else 1.0

func duplicate_chance() -> float:
	return 0.02 * sp("duplicator") + 0.03 * lg("duplicator2")

func worker_cooldown() -> float:
	return VFData.WORKER_BASE_COOLDOWN / (1.0 + 0.1 * sp("boost_booster") + 0.1 * lg("fishing_frenzy"))

# ------------------------------------------------------------------ fishing
## the cooldown that is running now (a won mini-game shortens it to VFData.MINIGAME_COOLDOWN)
func cur_cooldown() -> float:
	return _cd_override if _cd_override >= 0.0 else cooldown()

func cooldown_left() -> float:
	return maxf(0.0, cur_cooldown() - (Time.get_ticks_msec() - _last_cast_ms) / 1000.0)

func rod_usable(r: String = "", b: String = "") -> bool:
	if r == "": r = rod
	if b == "": b = biome
	return b in VFData.RODS[r].biomes

## Quality table for (rod, biome); falls back to the closest cheaper rod
## measured in that biome, else the cheapest measured one.
func _rod_table(r: String, b: String) -> Array:
	var tables: Dictionary = VFData.RODS[r].tables
	if tables.has(b): return tables[b]
	var cost: int = VFData.RODS[r].cost
	var best: Array = []
	var best_cost := -1
	var cheapest: Array = []
	var cheapest_cost := -1
	for other in VFData.ROD_ORDER:
		var t: Dictionary = VFData.RODS[other].tables
		if VFData.is_exclusive_rod(other) or not t.has(b): continue
		var c: int = VFData.RODS[other].cost
		if c <= cost and c > best_cost:
			best = t[b]; best_cost = c
		if cheapest_cost < 0 or c < cheapest_cost:
			cheapest = t[b]; cheapest_cost = c
	return best if not best.is_empty() else cheapest

## Wiki fish-quality rule: from the top tier down, E_n = min(Q_n * fq, 1 - sum(higher)).
## lure: a hot spot's pull on rarer fish, for that one cast (x fish quality). calm: as on a clear day at noon, whatever the
## sky is doing (prices and goals that shouldn't move with the weather).
func species_odds(r: String = "", b: String = "", fq: float = -1.0, lure := 1.0, calm := false) -> Array:
	if r == "": r = rod
	if b == "": b = biome
	if fq < 0.0: fq = fish_quality_mult()
	var here := b == biome and not calm        # the weather and the hour are over the biome you're in
	fq *= lure
	if here: fq *= world_mult("quality")
	var names: Array = VFData.BIOMES[b].fish
	var q: Array = _rod_table(r, b)
	var total := 0.0
	for v in q: total += v
	var e := [0.0, 0.0, 0.0, 0.0, 0.0]
	var used := 0.0
	for i in range(4, 0, -1):
		var want: float = q[i] / total * fq
		if here and bites_best(names[i]): want *= VFData.LIKE_BOOST
		e[i] = minf(want, 1.0 - used)
		used += e[i]
	e[0] = maxf(0.0, 1.0 - used)
	return e

## fish_bonus: extra share of fish (0.25 = +25%, a won "Reel it in!" mini-game)
func _fish_count(for_worker: bool = false, fish_bonus: float = 0.0) -> int:
	var r: Dictionary = VFData.RODS[rod]
	var bm: Dictionary = VFData.BIOMES[biome]
	var cnt := float(rng.randi_range(r.min, r.max))
	var fc := fish_catch_mult()
	if for_worker:
		fc *= 1.0 + 0.10 * up("worker_motivation") + 0.03 * charm_tier("worker")
	cnt *= fc
	cnt += boats_owned
	if not for_worker:
		cnt += round(float(VFData.BAITS[bait].get("fish", 0)) * bait_eff()) if has_bait() else 0.0
		cnt *= world_mult("fish")                  # rain, a glow bloom
	var sr: float = r.get("biome_mult", {}).get(biome, 1.0)
	cnt *= bm.catch_rate * sr * booster_buff()
	if is_boost_active("fish"):
		var bb := sp("boost_booster")
		var ff := lg("fishing_frenzy")
		cnt += bm.catch_rate * rng.randf_range(0.0, 4.0) + 1.0 + bb + rng.randf_range(0.0, 2.0) * ff
		cnt *= 1.05 + 0.01 * ff + 0.01 * bb
	cnt *= 1.0 + fish_bonus
	cnt *= event_mult("fish")                  # Fish Frenzy
	var n := int(floor(cnt))
	if rng.randf() < cnt - n: n += 1
	if n > 0 and rng.randf() < duplicate_chance():
		n *= 2
	return n

func _distribute(n: int, lure := 1.0) -> Dictionary:
	var odds := species_odds("", "", -1.0, lure)
	var names: Array = VFData.BIOMES[biome].fish
	var out := {}
	if n <= 0: return out
	if n <= 400:
		for _i in n:
			var roll := rng.randf()
			var acc := 0.0
			var pick: String = names[0]
			for k in range(4, -1, -1):
				acc += odds[k]
				if roll < acc:
					pick = names[k]
					break
			out[pick] = int(out.get(pick, 0)) + 1
	else:
		var left := n
		for k in range(4, 0, -1):
			var exp_n: float = n * odds[k]
			var c := int(floor(exp_n))
			if rng.randf() < exp_n - c: c += 1
			c = mini(c, left)
			if c > 0: out[names[k]] = c
			left -= c
		if left > 0: out[names[0]] = int(out.get(names[0], 0)) + left
	return out

func can_cast() -> String:
	if cooldown_left() > 0.0: return "cooldown"
	if not rod_usable(): return "Your %s can't be used in the %s biome." % [rod, biome]
	return ""

func cast(fish_bonus: float = 0.0) -> Dictionary:
	var why := can_cast()
	if why != "":
		return {"ok": false, "reason": why}
	_last_cast_ms = Time.get_ticks_msec()
	_cd_override = -1.0
	_roll_quest_day()
	var res := {"ok": true, "fish": {}, "count": 0, "xp": 0, "chest": {}, "pet": "", "bait_used": "",
		"levels": 0, "duplicated": false, "new_species": [], "lucky": 0, "reel": reel_result,
		"stars": 0, "event_fish": "", "event_money": 0, "boss_hp": -1, "boss_caught": false, "shiny_ticket": "",
		"spot": "", "bull": false, "streak": 0, "order": [], "order_pay": 0, "size": {}, "auto": auto_cast}
	var spot: Dictionary = cast_bonus              # a hot spot or a wish (vf_world.gd): this cast's, and only this cast's
	cast_bonus = {}
	res.spot = String(spot.get("kind", ""))
	res.bull = bool(spot.get("bull", false))
	res.streak = int(spot.get("streak", 0))       # bullseyes in a row, this one included
	var used_bait := has_bait()
	var n := _fish_count(false, fish_bonus + float(spot.get("fish", 0.0)))
	var caught := _distribute(n, float(spot.get("quality", 1.0)))
	# the fish you just beat (Reel it in!), or the one whose shadow you hit, is in the catch: it takes the place of one of the commonest
	var sure := _reel_biter if _reel_biter != "" else String(spot.get("guest", "")) if reel_result != "lose" else ""
	if sure != "" and n > 0 and not caught.has(sure) and sure in VFData.BIOMES[biome].fish:
		for f in VFData.BIOMES[biome].fish:
			if int(caught.get(f, 0)) > 0:
				caught[f] = int(caught[f]) - 1
				if int(caught[f]) <= 0: caught.erase(f)
				break
		caught[sure] = 1
	var xp_gain := 0.0
	for f in caught:
		inventory[f] = int(inventory.get(f, 0)) + caught[f]
		xp_gain += caught[f] * VFData.FISH[f].xp
		if not discovered.has(f):
			res.new_species.append(f)
		discovered[f] = int(discovered.get(f, 0)) + caught[f]
	xp_gain *= xp_mult() * world_mult("xp")
	res.size = _measure(caught, sure, res.bull)
	res.fish = caught
	res.count = n
	res.xp = int(round(xp_gain))
	# chest
	if level >= 10 and rng.randf() < treasure_chance() * (VFData.MINIGAME_CHEST_MULT if fish_bonus > 0.0 else 1.0) * world_mult("chest") * float(spot.get("chest", 1.0)):
		res.chest = _open_chest(_roll_chest_tier())
		_quest_add("chests", 1)
	elif lg("super_crates") > 0 and rng.randf() < treasure_quality() * lg("super_crates") / 4000.0:
		res.chest = _open_chest("super")
		_quest_add("chests", 1)
	elif level < 10 and stats.trips >= 3 and rng.randf() < 1.0 / 30.0:
		res.chest = _open_chest("common")      # early taste of treasure before chests unlock
	elif stats.trips == FIRST_CHEST and int(stats.chests) == 0 and not auto_cast:
		res.chest = _open_chest("common")      # (nobody should wait an hour to see their first one)
	# lucky moments in the early game: a bonus purse every so often
	if level < 25 and stats.trips >= 2 and rng.randf() < 1.0 / 18.0:
		res.lucky = int(maxf(25.0, levelup_money(level) * 1.5))
		money += res.lucky
	# pet
	res.pet = _roll_pet()
	_pet_xp_tick()
	# bait consumption
	if used_bait:
		res.bait_used = bait
		stats.bait_casts = int(stats.get("bait_casts", 0)) + 1
		if rng.randf() >= 0.05 * up("bait_efficiency"):
			bait_stock[bait] = int(bait_stock[bait]) - 1
			if int(bait_stock[bait]) <= 0:
				toast.emit("You ran out of %s." % bait, "warn")
	var lvl_before := level
	add_xp(res.xp)
	res.levels = level - lvl_before
	stats.trips += 1
	stats.fish += n
	if n <= 0: stat_add("blanks")
	trips_without_pet += 1
	_quest_add("fish", n)
	_quest_add("trips", 1)
	_week_trip()
	_v1_on_catch(res, caught)                  # 1.0: active play, event stars / fish / boss, shiny tickets
	_gerald_cast()
	if res.spot != "": stat_add("spots")
	if res.bull: stat_add("bullseyes")
	if res.bull and int(res.streak) > int(stats.get("best_streak", 0)): stats["best_streak"] = int(res.streak)
	_order_catch(caught, res)
	trip_done.emit(res)
	check_goals()
	changed.emit()
	if res.boss_caught:
		_ev_end(true)
	if res.shiny_ticket != "":
		shiny_ticket.emit(res.shiny_ticket)
	return res

# ---- sizes (data: VFData.FISH_CM): your longest one of each fish. They survive a rebirth.
const FIRST_CHEST := 7                    # your 8th cast
var sizes := {}                           # fish -> cm

## One fish of your own cast gets the ruler: the one you fought for, or any kind that's in the catch. Not on auto-fish, where
## nobody's looking. {fish, cm, old (your longest before), kind: "giant" | "tiny" | "", record, pay} or {}
func _measure(caught: Dictionary, sure: String, bull: bool) -> Dictionary:
	if caught.is_empty() or auto_cast: return {}
	var f: String = sure if caught.has(sure) else String(caught.keys()[rng.randi() % caught.size()])
	var lo := float(VFData.FISH_CM[f][0])
	var hi := float(VFData.FISH_CM[f][1])
	var giant := VFData.GIANT_CHANCE * (2.0 if bites_best(f) else 1.0) * (2.0 if bull else 1.0)
	var kind := ""
	var cm := lerpf(lo, hi, (rng.randf() + rng.randf()) * 0.5)
	if rng.randf() < giant or (stats.trips >= VFData.GIANT_FIRST - 1 and int(stats.get("giants", 0)) == 0):
		kind = "giant"
		cm = hi * rng.randf_range(1.08, VFData.GIANT_MAX)
		stat_add("giants")
	elif rng.randf() < VFData.TINY_CHANCE:
		kind = "tiny"
		cm = lo * rng.randf_range(0.35, 0.7)
	var out := {"fish": f, "cm": maxi(1, int(round(cm))), "old": int(sizes.get(f, 0)), "kind": kind, "record": false, "pay": 0}
	if out.cm > out.old:
		sizes[f] = out.cm
		out.record = out.old > 0
	if kind == "giant": out.pay = pay_find(VFData.GIANT_PAY)
	return out

## whose shadow is that in the water? (a hot spot, vf_world.gd) One of the fish your rod can catch here, never the commonest
func shadow_fish() -> String:
	var names: Array = VFData.BIOMES[biome].fish
	var odds := species_odds("", "", -1.0, 3.0)
	var roll := rng.randf() * (1.0 - float(odds[0]))
	for k in range(1, names.size()):
		roll -= float(odds[k])
		if roll <= 0.0 and float(odds[k]) > 0.0: return names[k]
	return names[1] if float(odds[1]) > 0.0 else names[0]

func medal(f: String) -> int:
	return VFData.size_medal(f, int(sizes.get(f, 0)))

func _sizes_apply(d) -> void:
	sizes = {}
	if typeof(d) != TYPE_DICTIONARY: return
	for f in d:
		if VFData.FISH_CM.has(f): sizes[f] = clampi(int(d[f]), 1, int(ceil(VFData.FISH_CM[f][1] * VFData.GIANT_MAX)))

# ---- the world: the weather, the hour, and what the fish make of it (data: VFData.WEATHER, FISH_LIKES)
## what's on now, in the words FISH_LIKES uses
func conditions() -> Array:
	var out := []
	if world.get("night", false): out.append("night")
	if world.get("dusk", false): out.append("dusk")
	var w := String(world.get("weather", "clear"))
	if w != "clear": out.append(w)
	return out

func bites_best(f: String) -> bool:
	var likes: Array = VFData.FISH_LIKES.get(f, [])
	if likes.is_empty(): return false
	for c in conditions():
		if c in likes: return true
	return false

## the weather's part in a cast: fish, quality, chest, xp (1 when it has none)
func world_mult(key: String) -> float:
	return float(VFData.WEATHER.get(String(world.get("weather", "clear")), {}).get(key, 1.0))

## the fish biting better than usual here, right now (never the biome's commonest: it has nothing to gain)
func biting_now() -> Array:
	var out := []
	var names: Array = VFData.BIOMES[biome].fish
	var odds := species_odds()
	for k in range(1, names.size()):
		if float(odds[k]) > 0.0 and bites_best(names[k]): out.append(names[k])
	return out

# ---- the merchant's order of the day (data: VFData.ORDER_*). The Fish Book shows it, the weather pill counts it.
signal order_new(o: Dictionary)
signal order_done(o: Dictionary, pay: int)
var order := {}                           # {day, biome, fish, cond, goal, prog, paid}; fish "": nothing to order here today

## today's order, or {}: before ORDER_LEVEL, in the tutorial, or when no fish here has a favourite hour or weather
func order_today() -> Dictionary:
	if (level < VFData.ORDER_LEVEL and prestige == 0) or tutorial < 99: return {}
	var t := _today()
	if String(order.get("day", "")) != t:
		order = _make_order(t)
		if String(order.fish) != "": order_new.emit(order)
	return order if String(order.get("fish", "")) != "" else {}

## One of the fish your rod can catch here (not the commonest), with one of the things it likes that can happen here.
## The same day gives the same pick; how many depends on your gear, like the FishTok challenge.
func _make_order(day: String) -> Dictionary:
	var names: Array = VFData.BIOMES[biome].fish
	var odds := species_odds("", "", -1.0, 1.0, true)
	var clock: bool = biome in VFData.DAY_BIOMES and bool(world.get("clock", true))     # (no day and night with the scenery effects off)
	var picks := []
	for k in range(1, names.size()):
		if float(odds[k]) <= 0.0: continue
		for c in VFData.FISH_LIKES.get(names[k], []):
			if c in VFData.BIOME_WEATHER.get(biome, []) or (clock and c in ["night", "dusk"]): picks.append([k, c])
	if picks.is_empty(): return {"day": day, "biome": biome, "fish": "", "cond": "", "goal": 0, "prog": 0, "paid": true}
	var p: Array = picks[absi(hash("order:" + day)) % picks.size()]
	var per_cast: float = _tok_avg_fish() * float(odds[p[0]]) * VFData.LIKE_BOOST
	return {"day": day, "biome": biome, "fish": names[p[0]], "cond": p[1], "goal": _tok_nice(per_cast * VFData.ORDER_CASTS, 1), "prog": 0, "paid": false}

## "5 Pufferfish, caught at night (the River)"
func order_text(o: Dictionary = {}) -> String:
	if o.is_empty(): o = order_today()
	if o.is_empty(): return ""
	return "%s (%s)" % [VFData.order_words(String(o.fish), String(o.cond), int(o.goal)), VFData.GERALD_PLACES.get(String(o.biome), String(o.biome))]

## your own cast landed these: the ones the order asks for count while its hour or weather is on, in its biome
func _order_catch(caught: Dictionary, res: Dictionary) -> void:
	var o := order_today()
	if o.is_empty() or o.paid or String(o.biome) != biome or not String(o.cond) in conditions(): return
	var n := int(caught.get(o.fish, 0))
	if n <= 0: return
	o.prog = mini(int(o.goal), int(o.prog) + n)
	res.order = [int(o.prog), int(o.goal)]
	if int(o.prog) < int(o.goal): return
	o.paid = true
	res.order_pay = pay_find(VFData.ORDER_PAY)
	stars += VFData.ORDER_STARS
	stat_add("orders")
	order_done.emit(o, int(res.order_pay))

func _order_apply(d) -> void:
	order = {}
	if typeof(d) != TYPE_DICTIONARY or String(d.get("day", "")) == "": return
	var f := String(d.get("fish", ""))
	var b := String(d.get("biome", ""))
	var c := String(d.get("cond", ""))
	if f != "" and not (VFData.FISH.has(f) and VFData.BIOMES.has(b) and VFData.LIKE_WORDS.has(c)): return
	order = {"day": String(d.day), "biome": b, "fish": f, "cond": c, "goal": maxi(0, int(d.get("goal", 0))),
		"prog": maxi(0, int(d.get("prog", 0))), "paid": bool(d.get("paid", false)) or f == ""}

## "Reel it in!" mode: the catch after the mini-game (the mini-game already waited, so the
## cooldown is not checked again). Win: +MINIGAME_FISH_BONUS fish and the next cast is ready
## after MINIGAME_COOLDOWN. Lose: the normal catch and the normal cooldown, counted from
## cast_start_ms (when the line went out), so it is never slower than Relax mode.
## biter: the fish that was on the line. Won: there's one in the catch, whatever the dice say.
func cast_reel(won: bool, cast_start_ms: int = -1, biter := "") -> Dictionary:
	_last_cast_ms = -100000
	reel_result = "win" if won else "lose"           # read by the catch card (trip_done)
	_reel_biter = biter if won else ""
	var res := cast(VFData.MINIGAME_FISH_BONUS if won else 0.0)
	_reel_biter = ""
	reel_result = ""
	if res.ok:
		if won:
			_last_cast_ms = Time.get_ticks_msec()
			_cd_override = VFData.MINIGAME_COOLDOWN
		elif cast_start_ms >= 0:
			_last_cast_ms = cast_start_ms
	return res

## A little find on the water (vf_fun.gd) pays about what this many casts would bring in around here
func pay_find(casts: float) -> int:
	var pay := find_value(casts)
	money += pay
	stats.money_earned += pay
	changed.emit()
	return pay

## what pay_find would pay now
func find_value(casts: float) -> int:
	var odds: Array = species_odds("", "", -1.0, 1.0, true)      # (a hat's price doesn't go up in a storm)
	var names: Array = VFData.BIOMES[biome].fish
	var each := 0.0
	for k in names.size():
		each += float(odds[k]) * fish_price(names[k])
	var r: Dictionary = VFData.RODS[rod]
	var n := (float(r.min) + float(r.max)) * 0.5 * fish_catch_mult() + boats_owned
	n *= float(VFData.BIOMES[biome].catch_rate) * float(r.get("biome_mult", {}).get(biome, 1.0))      # (far worlds: fewer fish a cast)
	return maxi(1, int(round(each * n * sell_mult() * casts)))

func set_catch_mode(m: String) -> void:
	if m in VFData.CATCH_MODES and m != catch_mode:
		catch_mode = m
		changed.emit()
		save_game()

# ------------------------------------------------------------------ chests
## the share of chests that are Rare or better at today's treasure quality (the Charms panel's hint; _roll_chest_tier's math)
func rare_or_better() -> float:
	var tq := treasure_quality()
	var total := 0.0
	for c in VFData.CHESTS: total += c.w
	var used := 0.0
	var good := 0.0
	for i in range(VFData.CHESTS.size() - 1, 0, -1):
		var e := minf(float(VFData.CHESTS[i].w) / total * tq, 1.0 - used)
		used += e
		if VFData.CHESTS[i].drops.has("charm"): good += e
	return good

func _roll_chest_tier() -> String:
	var tq := treasure_quality()
	var w := []
	var total := 0.0
	for c in VFData.CHESTS:
		w.append(c.w); total += c.w
	var e := []
	e.resize(w.size())
	var used := 0.0
	for i in range(w.size() - 1, 0, -1):
		e[i] = minf(w[i] / total * tq, 1.0 - used)
		used += e[i]
	e[0] = maxf(0.0, 1.0 - used)
	var roll := rng.randf()
	var acc := 0.0
	for i in range(w.size() - 1, -1, -1):
		acc += e[i]
		if roll < acc: return VFData.CHESTS[i].id
	return "common"

func _chest_def(id: String) -> Dictionary:
	for c in VFData.CHESTS:
		if c.id == id: return c
	return VFData.CHESTS[0]

func _charm_qty_mult() -> float:
	return (1.0 + 0.025 * sp("charmer")) * (1.0 + floor(prestige / 5.0) * 0.1)

func _open_chest(tier: String) -> Dictionary:
	stats.chests += 1
	var out := {"tier": tier, "items": {}}
	var biome_idx := VFData.BIOME_ORDER.find(biome)
	var reward_mult := (1.0 + 0.1 * up("artifact_specialist")) * (1.0 + 0.05 * charm_tier("quantity"))
	if tier == "super":
		var lvl := lg("super_crates")
		var roll := rng.randf()
		if roll < 0.45 + 0.05 * (lvl - 1) and level >= 20:
			_give_charms(rng.randf_range(2.5, 7.5) * _charm_qty_mult(), out)
		elif roll < 0.95:
			for k in ["gold", "emerald", "lava", "diamond"]:
				if level >= VFData.EXOTICS[k].level:
					var a := int(round((3 + biome_idx * 2) * 7.5 * reward_mult))
					exotics[k] += a
					out.items[k] = a
		if out.items.is_empty():               # (too low a level for any of those: never an empty chest)
			_give_xpmoney(7.5 * reward_mult, out)
		return out
	var def := _chest_def(tier)
	var mult: float = def.mult * reward_mult
	var drops: Dictionary = def.drops
	var total := 0.0
	for k in drops: total += drops[k]
	var roll := rng.randf() * total
	var cat := "xpmoney"
	for k in drops:
		roll -= drops[k]
		if roll <= 0.0:
			cat = k
			break
	if cat == "charm":
		if level < 20:
			cat = "xpmoney"
		else:
			var amt: Array = def.get("charms", [1, 1])
			_give_charms(rng.randf_range(float(amt[0]), float(amt[1]) + 0.999) * _charm_qty_mult(), out)
			return out
	if cat != "xpmoney" and level < VFData.EXOTICS[cat].level:
		cat = "xpmoney"
	if cat == "xpmoney":
		_give_xpmoney(mult, out)
	else:
		var base := rng.randi_range(1, 3) + biome_idx
		var amount := maxi(1, int(round(base * mult)))
		exotics[cat] += amount
		out.items[cat] = amount
	return out

func _give_xpmoney(mult: float, out: Dictionary) -> void:
	var gx := int(round(xp_to_next() * rng.randf_range(0.02, 0.05) * mult))
	var gm := int(round(maxf(100.0, levelup_money(level)) * rng.randf_range(0.2, 0.45) * mult))
	money += gm
	stats.money_earned += gm
	out.items["money"] = gm
	out.items["xp"] = gx
	add_xp(gx)

## a charm drop: x charms (its fraction is the chance of one more), all of one kind picked from those not maxed yet
## (1.1: what goes past that kind's top tier goes to another). Every charm maxed: money and XP instead, so a chest
## never comes up empty.
func _give_charms(x: float, out: Dictionary) -> void:
	var count := int(floor(x))
	if rng.randf() < x - count: count += 1
	var per_cap := VFData.charm_total_cap(prestige) / 8
	var got := {}
	var id := ""
	while count > 0:
		if id == "" or int(charms.get(id, 0)) >= per_cap:
			var open := []
			for c in VFData.CHARM_ORDER:
				if int(charms.get(c, 0)) < per_cap: open.append(c)
			if open.is_empty(): break
			id = open[rng.randi() % open.size()]
		charms[id] = int(charms.get(id, 0)) + 1
		got[id] = int(got.get(id, 0)) + 1
		stats.charms += 1
		_quest_add("charms", 1)
		count -= 1
	out.items["charms"] = got
	if got.is_empty():
		_give_xpmoney(1.5, out)
	else:
		charms_found.emit(got, String(out.get("tier", "")))

## what a chest gave, in words: "4 Haste Charms", "12 Gold Fish", "$1.2M and 300 XP"
func chest_text(out: Dictionary) -> String:
	var bits := []
	var items: Dictionary = out.get("items", {})
	for k in items:
		match k:
			"charms":
				for c in items.charms:
					var n := int(items.charms[c])
					bits.append(VFData.CHARMS[c].name if n == 1 else "%d %ss" % [n, VFData.CHARMS[c].name])
			"money": bits.append("$" + fmt(items.money))
			"xp": bits.append("%s XP" % fmt(items.xp))
			_: bits.append("%s %s" % [commas(int(items[k])), VFData.EXOTICS[k].name])
	return " and ".join(bits) if bits.size() <= 2 else ", ".join(bits)

# --------------------------------------------------------------------- pets
func _roll_pet() -> String:
	var chance := (1.0 + 0.03 * prestige) / 10000.0
	if bait == "Support Bait" and has_bait():
		chance *= 1.4 * bait_eff()
	if pets.is_empty():
		if trips_without_pet > 12000: chance *= 3.0
		elif trips_without_pet > 6000: chance *= 1.5
	if rng.randf() >= chance: return ""
	trips_without_pet = 0
	_quest_add("pets", 1)
	var missing := []
	for p in VFData.PET_ORDER:
		if not pets.has(p): missing.append(p)
	if missing.is_empty():
		var p: String = VFData.PET_ORDER[rng.randi() % 5]
		_add_pet_xp(p, _pet_xp_needed(int(pets[p].level)))
		toast.emit("Duplicate %s converted into pet XP!" % p, "pet")
		return p
	var got: String = missing[0]
	pets[got] = {"level": 1, "xp": 0}
	if pet == "": pet = got
	toast.emit("You found a pet: %s!" % got, "pet")
	return got

func _pet_xp_needed(lv: int) -> int:
	if lv - 1 < VFData.PET_XP.size(): return VFData.PET_XP[lv - 1]
	return VFData.PET_XP[-1]

func pet_xp_per_trip() -> float:
	var x: int = VFData.BIOMES[biome].pet_x
	var p := prestige
	var base: float
	if p < 50:
		base = 10 + x + p + (floor(p / (50.0 / x)) if x > 0 else 0.0)
	else:
		base = 60 + x + (floor(p / (50.0 / x)) if x > 0 else 0.0) + floor((p - 50) / 2.0)
	return base * (1.0 + bait_stat("pet_xp"))

func _pet_xp_tick() -> void:
	if pet == "" or not pets.has(pet): return
	_add_pet_xp(pet, int(round(pet_xp_per_trip() * rng.randf_range(0.75, 1.25))))

func _add_pet_xp(p: String, amount: int) -> void:
	var d: Dictionary = pets[p]
	d.xp = int(d.xp) + amount
	while int(d.level) < pet_level_cap() and int(d.xp) >= _pet_xp_needed(int(d.level)):
		d.xp = int(d.xp) - _pet_xp_needed(int(d.level))
		d.level = int(d.level) + 1
	if int(d.level) >= pet_level_cap():
		d.xp = 0

# ------------------------------------------------------------------ worker
func _worker_trip() -> void:
	var n := _fish_count(true)
	var caught := _distribute(n)
	var gx := 0.0
	for f in caught:
		inventory[f] = int(inventory.get(f, 0)) + caught[f]
		gx += caught[f] * VFData.FISH[f].xp
	worker_fish_total += n
	add_xp(int(round(gx * xp_mult())))
	var wc := lg("worker_crates")
	if wc > 0 and rng.randf() < [0.0, 1.0 / 50, 1.0 / 40, 1.0 / 32, 1.0 / 26, 1.0 / 20][wc]:
		chest_found.emit(_open_chest(_roll_chest_tier()), "worker")
	changed.emit()

# ------------------------------------------------------------------ economy
func inventory_value() -> int:
	var v := 0.0
	for f in inventory: v += int(inventory[f]) * fish_price(f)
	return int(round(v * sell_mult()))

func sell_all() -> int:
	var earned := inventory_value()
	inventory.clear()
	money += earned
	stats.money_earned += earned
	if earned > 0:
		stats.sells = int(stats.get("sells", 0)) + 1
		check_goals()
	changed.emit()
	return earned

func _spend(amount: int) -> bool:
	if money < amount: return false
	money -= amount
	return true

func next_boat() -> String:
	if boats_owned >= VFData.BOAT_ORDER.size(): return ""
	return VFData.BOAT_ORDER[boats_owned]

func current_boat() -> String:
	return "" if boats_owned == 0 else VFData.BOAT_ORDER[boats_owned - 1]

func buy_boat() -> String:
	var b := next_boat()
	if b == "": return "You own every boat."
	var d: Dictionary = VFData.BOATS[b]
	if level < d.level: return "%s needs level %d." % [b, d.level]
	if not _spend(d.cost): return "Not enough money."
	boats_owned += 1
	toast.emit("Bought the %s! (+1 fish a cast, shorter waits, and she's faster)" % b, "buy")
	changed.emit()
	check_goals()
	return ""

func buy_rod(r: String) -> String:
	var d: Dictionary = VFData.RODS[r]
	if r in owned_rods: return "Already owned."
	if VFData.is_exclusive_rod(r): return "The %s isn't sold for money." % r
	if prestige < int(d.get("prestige", 0)): return "Needs Prestige %d." % d.prestige
	if level < d.level: return "%s needs level %d." % [r, d.level]
	if not _spend(d.cost): return "Not enough money."
	owned_rods.append(r)
	if rod_usable(r) or not rod_usable():
		rod = r
		toast.emit("Bought the %s!" % r, "buy")
	else:                                      # it can't fish here: the rod that can stays on
		toast.emit("Bought the %s! It can't fish in %s, so your %s stays on." % [r, VFData.GERALD_PLACES.get(biome, biome), rod], "buy")
	changed.emit()
	check_goals()
	return ""

func select_rod(r: String) -> void:
	if r in owned_rods:
		rod = r
		changed.emit()

func buy_bait(b: String, amount: int) -> String:
	var d: Dictionary = VFData.BAITS[b]
	if level < d.level: return "%s needs level %d." % [b, d.level]
	if not _spend(d.cost * amount): return "Not enough money."
	bait_stock[b] = int(bait_stock.get(b, 0)) + amount
	if bait == "": bait = b
	changed.emit()
	return ""

func select_bait(b: String) -> void:
	bait = b
	changed.emit()

func select_biome(b: String) -> String:
	if level < VFData.BIOMES[b].level: return "%s unlocks at level %d." % [b, VFData.BIOMES[b].level]
	if b != biome: stat_add("voyages")
	biome = b
	changed.emit()
	return ""

## The story has a page for every biome (vf_story.gd). A page can be read once you can sail there, and a page you have
## read stays yours after a prestige takes your level away.
func story_open(b: String) -> bool:
	return b in story_seen or (VFData.BIOMES.has(b) and level >= int(VFData.BIOMES[b].level))

## pages waiting to be read (none during the tutorial: its first page comes when the tutorial ends)
func story_unread() -> int:
	if tutorial < 99: return 0
	var n := 0
	for b in VFData.BIOME_ORDER:
		if story_open(b) and not b in story_seen: n += 1
	return n

## (no `changed` here: the Story panel calls this while it is being built)
func story_read(b: String) -> void:
	if VFData.BIOMES.has(b) and not b in story_seen: story_seen.append(b)

func select_pet(p: String) -> void:
	if p == "" or pets.has(p):
		pet = p
		changed.emit()

func upgrade_cost(id: String) -> int:
	var d: Dictionary = VFData.UPGRADES[id]
	if up(id) >= d.max: return -1
	return VFData.curve_cost(d.total, d.max, up(id) + 1)

func buy_upgrade(id: String) -> String:
	var c := upgrade_cost(id)
	if c < 0: return "Maxed."
	if not _spend(c): return "Not enough money."
	upgrades[id] = up(id) + 1
	changed.emit()
	return ""

func special_cost(id: String) -> int:
	var d: Dictionary = VFData.SPECIALS[id]
	if sp(id) >= d.max: return -1
	return VFData.curve_cost(d.total, d.max, sp(id) + 1, 1.25)

func buy_special(id: String) -> String:
	var d: Dictionary = VFData.SPECIALS[id]
	if level < d.level: return "Unlocks at level %d." % d.level
	var c := special_cost(id)
	if c < 0: return "Maxed."
	if exotics[d.cur] < c: return "Not enough %s." % VFData.EXOTICS[d.cur].name
	exotics[d.cur] -= c
	specials[id] = sp(id) + 1
	changed.emit()
	return ""

func league_cost(id: String) -> int:
	var costs: Array = VFData.LEAGUE[id].costs
	return -1 if lg(id) >= costs.size() else costs[lg(id)]

func buy_league(id: String) -> String:
	var c := league_cost(id)
	if c < 0: return "Maxed."
	if hooks < c: return "Not enough Hooks."
	hooks -= c
	league[id] = lg(id) + 1
	changed.emit()
	return ""

func perk_cap() -> int:
	return 1 + prestige / 5

func buy_perk(id: String) -> String:
	var d: Dictionary = VFData.PRESTIGE_PERKS[id]
	if prestige < d.unlock: return "Unlocks at Prestige %d." % d.unlock
	if pk(id) >= perk_cap(): return "Capped at %d until Prestige %d." % [perk_cap(), (prestige / 5 + 1) * 5]
	if exotics.azure < 1: return "You need an Azure Fish."
	exotics.azure -= 1
	perks[id] = pk(id) + 1
	changed.emit()
	return ""

# ------------------------------------------------------------------ boosts
func is_boost_active(kind: String) -> bool:
	return Time.get_unix_time_from_system() < float(boosts.get(kind, 0.0))

func boost_left(kind: String) -> float:
	return maxf(0.0, float(boosts.get(kind, 0.0)) - Time.get_unix_time_from_system())

func buy_boost(id: String) -> String:
	var d: Dictionary = VFData.BOOSTS[id]
	if level < 10: return "Boosts unlock at level 10."
	if exotics[d.cur] < d.cost: return "Not enough %s." % VFData.EXOTICS[d.cur].name
	exotics[d.cur] -= d.cost
	add_boost(d.kind, float(d.secs))
	return ""

## secs more of a boost (worker boosts last longer with Worker Extender and pack perks)
func add_boost(kind: String, secs: float) -> void:
	if kind == "worker":
		secs *= 1.0 + 0.1 * sp("worker_extender") + perk("worker")
	var now := Time.get_unix_time_from_system()
	boosts[kind] = maxf(now, float(boosts.get(kind, 0.0))) + secs
	_quest_add("boostmin", int(secs / 60.0))
	changed.emit()

func use_personal_booster() -> String:
	if personal_boosters <= 0: return "No personal boosters."
	personal_boosters -= 1
	personal_until = maxf(Time.get_unix_time_from_system(), personal_until) + 600.0
	changed.emit()
	return ""

# ------------------------------------------------------------------ daily
func daily_ready_in() -> float:
	return maxf(0.0, daily_last + VFData.DAILY_EVERY - Time.get_unix_time_from_system())

func claim_daily() -> Dictionary:
	if level < VFData.DAILY_LEVEL: return {"error": "Daily unlocks at level %d." % VFData.DAILY_LEVEL}
	if daily_ready_in() > 0.0: return {"error": "Come back later."}
	var now := Time.get_unix_time_from_system()
	daily_streak = daily_streak + 1 if now - daily_last < 172800.0 else 1
	daily_last = now
	var m := (1.0 + 0.1 * up("better_dailies")) * (1.0 + 0.02 * mini(daily_streak, 50))
	var out := {}
	out.money = int(levelup_money(level) * 3 * m)
	out.xp = int(xp_to_next() * 0.1 * m)
	money += out.money
	add_xp(out.xp)
	for k in ["gold", "emerald", "lava", "diamond"]:
		if level >= VFData.EXOTICS[k].level:
			var a := int(round(rng.randi_range(2, 6) * m))
			exotics[k] += a
			out[k] = a
	if rng.randf() < 0.0997:
		personal_boosters += 1
		out.booster = 1
	out.streak = daily_streak
	out.day = calendar_done()                           # the calendar: day 1-7 of this run pays its bonus too
	out.bonus = _give_item(VFData.CALENDAR[out.day - 1])
	changed.emit()
	save_game()
	return out

# ------------------------------------------------------------------ quests
func _today() -> String:
	return Time.get_date_string_from_system(true)

func _roll_quest_day() -> void:
	var t := _today()
	if quest_day != t:
		quest_day = t
		quest_progress = {}
		quest_claimed = {}
	var d := Time.get_date_dict_from_system(true)
	var wk := "%d-%d" % [d.year, int((Time.get_unix_time_from_system() / 86400.0 + 3) / 7)]
	if wk.get_slice("-", 1) != week_key.get_slice("-", 1):       # (the week's number alone: New Year isn't a new week)
		week_key = wk
		week_trips = 0
		week_hooks = 0

func special_quest() -> Dictionary:
	var idx := absi(hash(quest_day)) % VFData.SPECIAL_QUESTS.size()
	return VFData.SPECIAL_QUESTS[idx]

func _quest_add(stat: String, n: int) -> void:
	quest_progress[stat] = int(quest_progress.get(stat, 0)) + n
	for q in VFData.QUESTS:
		if q.stat != stat: continue
		while int(quest_claimed.get(q.id, 0)) < q.goals.size() and int(quest_progress[stat]) >= q.goals[int(quest_claimed.get(q.id, 0))]:
			var claimed := int(quest_claimed.get(q.id, 0)) + 1
			quest_claimed[q.id] = claimed      # (before it pays: its XP can level you up, and that comes back here)
			var gm := int(maxf(500.0, levelup_money(level)) * 0.5 * claimed)
			var gx := int(xp_to_next() * 0.03 * claimed)
			money += gm
			add_xp(gx)                         # (it used to sit in the bar, over the top, until the next catch)
			toast.emit("Quest complete: %s %d (+$%s, +%s XP)" % [q.name, q.goals[claimed - 1], fmt(gm), fmt(gx)], "quest")
	var sq := special_quest()
	if sq.stat == stat and not quest_claimed.get("special", false) and int(quest_progress[stat]) >= sq.goal:
		quest_claimed["special"] = true
		hooks += 10
		toast.emit("League quest complete: %s (+10 Hooks)" % sq.name, "quest")

func _week_trip() -> void:
	week_trips += 1
	if week_trips % 500 == 0 and week_hooks < 100:
		week_hooks += 10
		hooks += 10
		toast.emit("Weekly milestone: %d trips (+10 Hooks)" % week_trips, "quest")

# ---------------------------------------------------------------- prestige
func prestige_check() -> Dictionary:
	var lv_req := VFData.prestige_level_req(prestige)
	var m_req := VFData.prestige_money_req(prestige)
	var c_req := VFData.prestige_charm_req(prestige)
	return {
		"level": [level, lv_req], "money": [money, m_req], "charms": [charms_total(), c_req],
		"ok": level >= lv_req and money >= m_req and charms_total() >= c_req,
	}

func do_prestige() -> String:
	if not prestige_check().ok: return "Requirements not met."
	stats["best_level"] = stat_value("level")      # (what you reached still counts for achievements)
	stats["best_crews"] = stat_value("crews")
	prestige += 1
	exotics = {"gold": 0, "emerald": 0, "lava": 0, "diamond": 0, "azure": int(exotics.azure) + 1}
	level = 1
	xp = 0
	money = 0
	biome = "River"
	# exclusive rods (Supporter Packs, Pearls, the Event Shop) are kept through prestige
	owned_rods = ["Plastic Rod"] + owned_rods.filter(func(r): return VFData.is_exclusive_rod(r))
	rod = "Plastic Rod"
	bait = ""
	bait_stock = {}
	boats_owned = 0
	crews = 0
	fleet_up = {}
	_crew_accum = 0.0
	inventory = {}
	upgrades = {}
	specials = {}
	charms = {}
	boosts = {"fish": 0.0, "treasure": 0.0, "worker": 0.0}
	order = {}                                 # (it was for a biome you can't sail to yet: the River gets one)
	_rebirth_told = false
	toast.emit("Welcome to Prestige %d! +1 Azure Fish. Guide pick: %s" % [prestige, VFData.prestige_guide(prestige).main], "prestige")
	check_goals()
	save_game()
	changed.emit()
	return ""

# -------------------------------------------------------------- save/load
func to_dict() -> Dictionary:
	return {
		"v": SAVE_VERSION, "name": player_name, "prestige": prestige, "level": level, "xp": xp,
		"money": money, "biome": biome, "rod": rod, "bait": bait, "pet": pet, "owned_rods": owned_rods,
		"boats_owned": boats_owned, "bait_stock": bait_stock, "inventory": inventory, "exotics": exotics,
		"hooks": hooks, "upgrades": upgrades, "specials": specials, "league": league, "perks": perks,
		"charms": charms, "pets": pets, "trips_without_pet": trips_without_pet, "boosts": boosts,
		"personal_boosters": personal_boosters, "personal_until": personal_until, "stats": stats,
		"quest_day": quest_day, "quest_progress": quest_progress, "quest_claimed": quest_claimed,
		"week_key": week_key, "week_trips": week_trips, "week_hooks": week_hooks,
		"daily_last": daily_last, "daily_streak": daily_streak,
		"discovered": discovered, "goals_done": goals_done, "tutorial": tutorial,
		"tok": _tok_dict(),
		"derby": derby.duplicate(true),
		"five": five.duplicate(true),
		"sail_hint": sail_hint,
		"catch_mode": catch_mode,
		"reel_rounds": reel_rounds,
		"ducks": ducks,
		"story": story_seen.duplicate(),
		"v1": _v1_dict(),
		"idle": _idle_dict(),
		"gerald": gerald,
		"hats_owned": hats_owned,
		"hat": hat,
		"finds": finds,
		"ach_claimed": ach_claimed,
		"order": order,
		"sizes": sizes,
	}

var autosave := true

## Written beside the save and then swapped in, so a game that's closed in the middle of writing (phones do that without
## asking) never leaves half a file. The save before it stays as a backup, and load_game falls back to it.
func save_game() -> void:
	if not autosave: return
	idle_seen = Time.get_unix_time_from_system()
	var text := JSON.stringify(to_dict())
	var f := FileAccess.open(save_file + ".tmp", FileAccess.WRITE)
	var dir := DirAccess.open(save_file.get_base_dir())
	var fname := save_file.get_file()
	if f == null or dir == null:
		_save_plain(text)
		return
	f.store_string(text)
	f.close()
	if dir.file_exists(fname):
		if dir.file_exists(fname + ".bak"): dir.remove(fname + ".bak")
		dir.rename(fname, fname + ".bak")
	if dir.rename(fname + ".tmp", fname) != OK: _save_plain(text)

func _save_plain(text: String) -> void:
	var f := FileAccess.open(save_file, FileAccess.WRITE)
	if f: f.store_string(text)

## the newest save that's whole: the save, one that was written but not swapped in yet, or the one before
func load_game() -> void:
	for path in [save_file, save_file + ".tmp", save_file + ".bak"]:
		var d := read_save(path)
		if not d.is_empty():
			_apply(d)
			return

## a save file this game can load, or {}: missing, cut short, damaged, from a newer save format, or not a save at all
static func read_save(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var text := FileAccess.get_file_as_string(path)
	if text.strip_edges() == "": return {}
	var json := JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY: return {}
	var d: Dictionary = json.data
	var v := int(d.get("v", 0))
	if v < 1 or v > SAVE_VERSION: return {}
	for k in SAVE_KEYS:
		if not d.has(k): return {}
	if typeof(d.stats) != TYPE_DICTIONARY or typeof(d.pets) != TYPE_DICTIONARY or typeof(d.owned_rods) != TYPE_ARRAY: return {}
	return d

func _apply(d: Dictionary) -> void:
	player_name = d.name
	prestige = int(d.prestige); level = int(d.level); xp = int(d.xp); money = int(d.money)
	biome = d.biome; rod = d.rod; bait = d.bait; pet = d.pet
	owned_rods = d.owned_rods; boats_owned = int(d.boats_owned)
	bait_stock = _ints(d.bait_stock); inventory = _ints(d.inventory); exotics = _ints(d.exotics)
	hooks = int(d.hooks); upgrades = _ints(d.upgrades); specials = _ints(d.specials)
	league = _ints(d.league); perks = _ints(d.perks); charms = _ints(d.charms)
	pets = {}
	for p in d.pets: pets[p] = {"level": int(d.pets[p].level), "xp": int(d.pets[p].xp)}
	trips_without_pet = int(d.trips_without_pet); boosts = d.boosts
	personal_boosters = int(d.personal_boosters); personal_until = float(d.personal_until)
	stats = _ints(d.stats); quest_day = d.quest_day; quest_progress = _ints(d.quest_progress)
	quest_claimed = d.quest_claimed; week_key = d.week_key; week_trips = int(d.week_trips)
	week_hooks = int(d.week_hooks); daily_last = _not_ahead(d.daily_last); daily_streak = int(d.daily_streak)
	discovered = _ints(d.get("discovered", {}))
	_clean_ids()
	tutorial = int(d.get("tutorial", 0))
	sail_hint = bool(d.get("sail_hint", false))
	ducks = int(d.get("ducks", 0))
	story_seen = []
	var pages = d.get("story", [])
	if pages is Array:
		for b in pages:
			if VFData.BIOMES.has(str(b)) and not str(b) in story_seen: story_seen.append(str(b))
	catch_mode = str(d.get("catch_mode", "relax"))
	if not catch_mode in VFData.CATCH_MODES: catch_mode = "relax"
	# (a save from before rounds were counted, already on Reel it in!, has played plenty: past the coach and the card too)
	reel_rounds = maxi(0, int(d.get("reel_rounds", VFData.ROOKIE_ROUNDS + 1 if catch_mode == "reel" else 0)))
	if d.has("goals_done"):
		goals_done = int(d.goals_done)
	else:
		# saves from before starter goals: veterans skip them
		goals_done = VFData.STARTER_GOALS.size() if (level >= 10 or prestige > 0) else 0
		if goals_done > 0: tutorial = 99
	for k in ["sells", "bait_casts"]:
		if not stats.has(k): stats[k] = 0
	_tok_apply(d.get("tok", {}))           # FishTok (absent in old saves -> defaults)
	_derby_apply(d.get("derby", {}))
	_five_apply(d.get("five", {}))
	_v1_apply(d.get("v1", {}))             # 1.0: pearls, packs, events, shinies, ads (absent before 1.0)
	_idle_apply(d.get("idle", {}))         # idle: auto-fish, the fleet, the calendar & spin (absent before)
	_gerald_apply(d.get("gerald", {}))
	_hats_apply(d.get("hats_owned", []), d.get("hat", "straw"))
	_finds_apply(d.get("finds", {}))
	_ach_apply(d.get("ach_claimed", {}))
	_order_apply(d.get("order", {}))
	_sizes_apply(d.get("sizes", {}))
	offline_check()                        # what the crews caught since this save was written

## A save can name things this copy of the game doesn't have: made by a newer version on another device, or edited by hand.
## Looking one of them up would stop the game, so they're dropped, and what you hold falls back to something that exists.
func _clean_ids() -> void:
	if not VFData.BIOMES.has(biome): biome = "River"
	owned_rods = owned_rods.filter(func(r): return VFData.RODS.has(r))
	if not "Plastic Rod" in owned_rods: owned_rods.push_front("Plastic Rod")
	if not VFData.RODS.has(rod): rod = "Plastic Rod"
	for k in bait_stock.keys():
		if not VFData.BAITS.has(k): bait_stock.erase(k)
	if bait != "" and not VFData.BAITS.has(bait): bait = ""
	for k in inventory.keys():
		if not VFData.FISH.has(k): inventory.erase(k)
	for k in discovered.keys():
		if not VFData.FISH.has(k): discovered.erase(k)
	for k in pets.keys():
		if not VFData.PETS.has(k): pets.erase(k)
	if pet != "" and not pets.has(pet): pet = ""
	for k in ["gold", "emerald", "lava", "diamond", "azure"]:
		if not exotics.has(k): exotics[k] = 0
	for k in ["trips", "fish", "chests", "charms", "money_earned"]:
		if not stats.has(k): stats[k] = 0
	if typeof(boosts) != TYPE_DICTIONARY: boosts = {}
	for k in ["fish", "treasure", "worker"]:
		if not boosts.has(k): boosts[k] = 0.0
	boats_owned = clampi(boats_owned, 0, VFData.BOAT_ORDER.size())
	level = clampi(level, 1, MAX_LEVEL)
	prestige = maxi(prestige, 0)

## a time that has been. The device's clock was wrong once and it's in the future: now, or what waits for it would wait for years
func _not_ahead(t) -> float:
	return minf(float(t), Time.get_unix_time_from_system())

func _ints(src: Dictionary) -> Dictionary:
	var out := {}
	for k in src: out[k] = int(src[k])
	return out

func reset_save() -> void:
	for path in [save_file, save_file + ".tmp", save_file + ".bak"]:        # (the backup too, or the old game would come back)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_apply(_defaults.duplicate(true))
	_roll_quest_day()
	changed.emit()

# ---------------------------------------------------------------- helpers
static func fmt(n: float) -> String:
	var a := absf(n)
	var units := [[1e15, "Q"], [1e12, "T"], [1e9, "B"], [1e6, "M"], [1e3, "K"]]
	for u in units:
		if a >= u[0] * 10.0 or (a >= u[0] and u[1] != "K"):
			var v: float = n / u[0]
			return ("%.2f" % v).rstrip("0").rstrip(".") + u[1]
	return str(int(n))

static func commas(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out




# ----------------------------------------------------------- starter goals
func current_goal() -> Dictionary:
	if goals_done >= VFData.STARTER_GOALS.size(): return {}
	return VFData.STARTER_GOALS[goals_done]

func goal_progress(gdef: Dictionary) -> int:
	match gdef.stat:
		"fish": return int(stats.fish)
		"sells": return int(stats.get("sells", 0))
		"rods": return owned_rods.size()
		"bait_casts": return int(stats.get("bait_casts", 0))
		"species": return discovered.size()
		"level": return level
		"boats": return boats_owned
		"crews": return crews
		"prestige": return prestige
	return 0

func goal_reward_text(r: Dictionary) -> String:
	var bits := []
	if r.has("money"): bits.append("$" + fmt(r.money))
	if r.has("bait"): bits.append("%d %s" % [r.bait[1], r.bait[0]])
	if r.has("chest"): bits.append("%s chest" % String(r.chest).capitalize())
	if r.has("gold"): bits.append("%d Gold Fish" % r.gold)
	if r.has("emerald"): bits.append("%d Emerald Fish" % r.emerald)
	return ", ".join(bits)

func check_goals() -> void:
	if not _rebirth_told and prestige_check().ok:
		_rebirth_told = true
		toast.emit("Rebirth ready! Menu - Prestige: a fresh start, and an Azure Fish.", "unlock")
	while goals_done < VFData.STARTER_GOALS.size():
		var gdef: Dictionary = VFData.STARTER_GOALS[goals_done]
		if goal_progress(gdef) < int(gdef.goal): return
		goals_done += 1
		var r: Dictionary = gdef.reward
		var chest := {}
		if r.has("money"): money += int(r.money)
		if r.has("bait"): bait_stock[r.bait[0]] = int(bait_stock.get(r.bait[0], 0)) + int(r.bait[1])
		if r.has("gold"): exotics.gold += int(r.gold)
		if r.has("emerald"): exotics.emerald += int(r.emerald)
		if r.has("chest"): chest = _open_chest(r.chest)
		if bait == "" and r.has("bait"): bait = r.bait[0]
		goal_done.emit(gdef.text, goal_reward_text(r), chest)
		changed.emit()


## The game was called "Virtual Fisher", then "fosh_fish"; desktop saves live in a
## folder named after the game. Copy the newest old save once so progress carries over.
func _migrate_old_user_dir() -> void:
	if FileAccess.file_exists(SAVE_PATH) or FileAccess.file_exists(SAVE_PATH + ".bak") or FileAccess.file_exists(SAVE_PATH + ".tmp"): return
	var base := ProjectSettings.globalize_path("user://").trim_suffix("/").get_base_dir()
	for name in ["fosh_fish", "Virtual Fisher"]:
		var old: String = base + "/" + name + "/"
		if not FileAccess.file_exists(old + "vf_save.json"): continue
		for f in ["vf_save.json", "settings.cfg"]:
			if FileAccess.file_exists(old + f) and not FileAccess.file_exists("user://" + f):
				DirAccess.copy_absolute(old + f, ProjectSettings.globalize_path("user://" + f))
		return


# ======================================================================
# ---- the Fishing Derby (1.1): what this device knows; the weekly board is the server's (Backend.derby_*, vf_derby.gd)
var derby := {"week": "", "best": 0, "runs": 0, "played": [], "claimed": []}

## the Monday (UTC) a week of the Derby starts on, "YYYY-MM-DD" (the server's date_trunc('week') agrees)
func derby_week(unix := -1.0) -> String:
	var t: float = Time.get_unix_time_from_system() if unix < 0.0 else unix
	var days := int(floor(t / 86400.0))
	var monday := days - posmod(days + 3, 7)              # (1970-01-01 was a Thursday)
	var d := Time.get_date_dict_from_unix_time(monday * 86400)
	return "%04d-%02d-%02d" % [d.year, d.month, d.day]

## seconds until this week's race ends (Monday 00:00 UTC)
func derby_ends_in(unix := -1.0) -> float:
	var t: float = Time.get_unix_time_from_system() if unix < 0.0 else unix
	var days := int(floor(t / 86400.0))
	var next_monday := days - posmod(days + 3, 7) + 7
	return float(next_monday) * 86400.0 - t

func derby_best_now() -> int:
	return int(derby.best) if String(derby.week) == derby_week() else 0

## a run ended: this week's best (true if it's a new one). online: it went on the server's board (its prize can be claimed)
func derby_record(score: int, online := false) -> bool:
	var wk := derby_week()
	if String(derby.week) != wk:
		derby.week = wk
		derby.best = 0
		derby.runs = 0
	derby.runs = int(derby.runs) + 1
	var better := score > int(derby.best)
	if better: derby.best = score
	if online and not wk in derby.played:
		derby.played.append(wk)
		while derby.played.size() > 8: derby.played.pop_front()
	changed.emit()
	return better

## weeks you raced on the board that are over and whose prize hasn't been asked for yet
func derby_unclaimed() -> Array:
	var now := derby_week()
	return derby.played.filter(func(w): return String(w) < now and not w in derby.claimed)

## a finished week's prize (rank 0: nothing, just remember it was asked). -> {stars, hat}
func derby_grant(week: String, rank: int) -> Dictionary:
	if week in derby.claimed: return {"stars": 0, "hat": ""}
	derby.claimed.append(week)
	while derby.claimed.size() > 12: derby.claimed.pop_front()
	var p: Array = VFData.derby_prize(rank)
	stars += int(p[0])
	if String(p[1]) != "" and not p[1] in hats_owned: hats_owned.append(p[1])
	changed.emit()
	return {"stars": int(p[0]), "hat": String(p[1])}

func _derby_apply(t) -> void:
	derby = {"week": "", "best": 0, "runs": 0, "played": [], "claimed": []}
	if typeof(t) != TYPE_DICTIONARY: return
	derby.week = String(t.get("week", ""))
	derby.best = maxi(0, int(t.get("best", 0)))
	derby.runs = maxi(0, int(t.get("runs", 0)))
	for key in ["played", "claimed"]:
		var a = t.get(key, [])
		if typeof(a) == TYPE_ARRAY:
			for w in a: if typeof(w) == TYPE_STRING and w.length() == 10: derby[key].append(w)

# ---- Today's Five (vf_five.gd): the last day played, how its rounds went (0 got away, 1 caught, 2 perfect) and the days played in all
var five := {"day": 0, "res": [], "days": 0}
var five_gift := 0                       # Pearls the last round of a day just brought (the screen says so)

func five_now() -> int:
	return VFData.five_day(Time.get_unix_time_from_system())

func five_ends_in() -> float:
	return 86400.0 - fmod(Time.get_unix_time_from_system(), 86400.0)

func five_res(day: int) -> Array:
	return five.res if int(five.day) == day else []

## rounds left today (a clock that was set back gets no second go, but one that was far ahead once doesn't lock the days until then)
func five_left() -> int:
	if int(five.day) > five_now() + 1:
		five.day = 0
		five.res = []
	return 0 if int(five.day) > five_now() else 5 - five_res(five_now()).size()

## a round is decided -> what it paid
func five_result(day: int, won: bool, perfect: bool) -> int:
	if day < int(five.day) or five_res(day).size() >= 5: return 0
	if day != int(five.day):
		five.day = day
		five.res = []
	var r := (2 if perfect else 1) if won else 0
	five.res.append(r)
	var pay := pay_find(VFData.FIVE_PAY[r]) if won else 0
	if five.res.size() == 5:
		five.days = int(five.days) + 1
		five_gift = VFData.five_gift(five.days)
		pearls += five_gift
		changed.emit()
	save_game()
	return pay

func _five_apply(t) -> void:
	five = {"day": 0, "res": [], "days": 0}
	if typeof(t) != TYPE_DICTIONARY: return
	five.day = maxi(0, int(t.get("day", 0)))
	five.days = maxi(0, int(t.get("days", 0)))
	var a = t.get("res", [])
	if typeof(a) == TYPE_ARRAY:
		for r in a.slice(0, 5): five.res.append(clampi(int(r), 0, 2))

# ---- FishTok
# The in-game phone's social app (UI: vf_phone.gd, content: vf_fishtok.gd).
#  * Trending fish of the day: one species from your unlocked biomes, picked
#    from the UTC date, sells for +50% (inventory_value / fish_price).
#  * Your posts: new species, record hauls, rare+ chests and level milestones
#    post themselves. Likes grow over real time on a fixed curve
#    (peak * (0.05 + 0.95 * (1 - e^(-age / 15 min)))); 12% of likes become followers.
#  * Follower milestones (100 ... 1M) pay a reward once.
#  * Daily challenge (#challenge) tracked from trip results, claimed once a day.
# Not part of the Virtual Fisher bot — all numbers here are DERIVED.

const TOK_TREND_MULT := 1.5
const TOK_MILESTONES := [100, 1000, 10000, 100000, 1000000]
## milestone -> [money x max(250, level-up money), chest tier or ""]
const TOK_MILESTONE_REWARD := {100: [1, ""], 1000: [2, "uncommon"], 10000: [4, "rare"], 100000: [8, "epic"], 1000000: [15, "legendary"]}
const TOK_MAX_POSTS := 30
const TOK_TAU := 900.0                    # a post gets ~63% of its likes in 15 minutes
const TOK_CONV := 0.12                    # followers per like
const TOK_POST_GAP := 120.0               # seconds between auto posts (new species always post)
const TOK_FLEX_GAP := 600.0               # "post your catch" cooldown
const TOK_CHEST_Q := {"rare": 3.0, "epic": 4.5, "legendary": 6.0, "artifact": 8.0, "super": 7.0}

var tok_posts: Array = []                 # your posts, oldest first (max TOK_MAX_POSTS)
var tok_next_id := 1
var tok_banked_likes := 0                 # likes/followers of posts that scrolled out of the cap
var tok_banked_followers := 0
var tok_claimed: Array = []               # follower milestones already paid
var tok_announced := 0                    # highest milestone announced with a toast
var tok_best_haul := 0
var tok_last_post := 0.0
var tok_last_flex := 0.0
var tok_ch := {}                          # today's challenge {day, kind, fish, goal, reward}
var tok_ch_prog := 0
var tok_ch_claimed := false
var tok_seen_day := ""                    # last day FishTok was opened (badge)
var tok_liked: Array = []                 # feed post ids you liked (today's ids only)
var tok_trend_day := ""
var tok_trend := ""
var tok_dock := true                      # the phone docks beside the game (you keep fishing while you scroll); false = full screen
var tok_dock_tip := false                 # the "it sits beside the game" tip was shown

func _tok_connect() -> void:
	trip_done.connect(_tok_on_trip)
	leveled_up.connect(_tok_on_level)

func _tok_now() -> float:
	return Time.get_unix_time_from_system()

# ---------------------------------------------------------------- trending
## Fish from every biome you have unlocked at `lvl`, cheapest first.
static func tok_trend_candidates(lvl: int) -> Array:
	var out := []
	for f in VFData.FISH_ORDER:
		for b in VFData.BIOME_ORDER:
			if VFData.BIOMES[b].level <= lvl and f in VFData.BIOMES[b].fish:
				out.append(f)
				break
	return out

## Deterministic: the same day and level always give the same fish.
static func trending_for(day: String, lvl: int) -> String:
	var c := tok_trend_candidates(maxi(1, lvl))
	return c[absi(hash("fishtok-trend:" + day)) % c.size()]

## Today's trending fish (picked once per UTC day, then kept even if you level up).
func trending_fish() -> String:
	var t := _today()
	if tok_trend_day != t or not VFData.FISH.has(tok_trend):
		tok_trend_day = t
		tok_trend = trending_for(t, level)
	return tok_trend

func is_trending(f: String) -> bool:
	return f == trending_fish()

## Base price of one fish today (before sell multipliers).
func fish_price(f: String) -> float:
	return float(VFData.FISH[f].price) * (TOK_TREND_MULT if f == trending_fish() else 1.0)

# ------------------------------------------------------------ posts & fans
func tok_post_likes(p: Dictionary, now := -1.0) -> int:
	if now < 0.0: now = _tok_now()
	var age := maxf(0.0, now - float(p.get("t", now)))
	return int(float(p.get("peak", 0)) * (0.05 + 0.95 * (1.0 - exp(-age / TOK_TAU))))

func tok_likes(now := -1.0) -> int:
	if now < 0.0: now = _tok_now()
	var s := tok_banked_likes
	for p in tok_posts: s += tok_post_likes(p, now)
	return s

func tok_followers(now := -1.0) -> int:
	if now < 0.0: now = _tok_now()
	var s := tok_banked_followers
	for p in tok_posts: s += int(tok_post_likes(p, now) * TOK_CONV)
	return s

## Create one of your posts. `q` (quality ~1-10) and your current followers set
## how many likes it will reach. Auto posts are rate limited unless `force`.
func _tok_post(kind: String, data: Dictionary, q: float, force := false, now := -1.0) -> Dictionary:
	if now < 0.0: now = _tok_now()
	if not force and now - tok_last_post < TOK_POST_GAP: return {}
	var fans := float(tok_followers(now))
	var id := tok_next_id
	tok_next_id += 1
	var jitter := 0.85 + float(absi(hash("fishtok-post:%d" % id)) % 1000) / 1000.0 * 0.4
	var p := {"id": id, "kind": kind, "t": now, "q": snappedf(q, 0.01), "fish": "", "tier": "", "count": 0,
		"level": level, "biome": biome}
	p.merge(data, true)
	p["peak"] = int(round((40.0 + 30.0 * q + fans * (0.25 + 0.05 * q)) * jitter))
	tok_posts.append(p)
	tok_last_post = now
	while tok_posts.size() > TOK_MAX_POSTS:
		var old: Dictionary = tok_posts.pop_front()       # keeps what it would have earned
		var l := maxi(int(old.peak), tok_post_likes(old, now))
		tok_banked_likes += l
		tok_banked_followers += int(l * TOK_CONV)
	if kind != "species":                  # new species already get a banner
		toast.emit("Posted to FishTok: %s" % tok_post_title(p), "tok")
	return p

func tok_post_title(p: Dictionary) -> String:
	match String(p.get("kind", "")):
		"species": return "New fish: %s!" % p.fish
		"chest": return "%s chest!" % String(p.tier).capitalize()
		"haul": return "%d fish in one cast!" % int(p.count)
		"level": return "Level %s!" % commas(int(p.level))
		"flex": return "Check out my %s" % p.fish
	return "New post"

func _tok_best_fish(fish: Dictionary) -> String:
	var best := ""
	for f in fish:
		if int(fish[f]) > 0 and (best == "" or VFData.FISH[f].price > VFData.FISH[best].price): best = f
	return best

func _tok_on_trip(res: Dictionary) -> void:
	_tok_roll_day()
	var goal := int(tok_ch.get("goal", 0))
	var before := tok_ch_prog
	tok_ch_prog += _tok_ch_gain(res)
	if before < goal and tok_ch_prog >= goal and not tok_ch_claimed:
		toast.emit("FishTok challenge complete! Claim it on your phone (P)", "quest")
	var newbies: Array = res.get("new_species", [])
	if not newbies.is_empty():
		var best: String = newbies[0]
		for f in newbies:
			if VFData.FISH_ORDER.find(f) > VFData.FISH_ORDER.find(best): best = f
		_tok_post("species", {"fish": best}, 2.0 + 0.4 * VFData.FISH_ORDER.find(best), true)
	var chest: Dictionary = res.get("chest", {})
	var tier := String(chest.get("tier", ""))
	if TOK_CHEST_Q.has(tier):
		_tok_post("chest", {"tier": tier}, TOK_CHEST_Q[tier])
	var n := int(res.get("count", 0))
	if n > tok_best_haul:
		var prev := tok_best_haul
		tok_best_haul = n
		if n >= 12 and n >= prev * 1.15:
			_tok_post("haul", {"count": n, "fish": _tok_best_fish(res.get("fish", {}))}, 2.5 + log(float(n)) / log(10.0))

func _tok_on_level(lvl: int, _money: int) -> void:
	var unlock := false
	for b in VFData.BIOME_ORDER:
		if VFData.BIOMES[b].level == lvl and lvl > 1: unlock = true
	if unlock or lvl in [5, 10, 25] or lvl % 50 == 0:
		_tok_post("level", {"level": lvl}, 2.0 + 1.5 * log(float(lvl)) / log(10.0) + (3.0 if unlock else 0.0), unlock)

## "Post your catch": shows off the most valuable fish in your hold (or your
## best discovery). Ten-minute cooldown. Returns "" or a reason.
func tok_post_flex() -> String:
	var now := _tok_now()
	var left := TOK_FLEX_GAP - (now - tok_last_flex)
	if left > 0.0:
		return "You can post again in %d:%02d" % [int(left) / 60, int(left) % 60]
	var best := _tok_best_fish(inventory)
	if best == "": best = _tok_best_fish(discovered)
	if best == "": return "Catch a fish first!"
	tok_last_flex = now
	_tok_post("flex", {"fish": best, "count": int(inventory.get(best, 0))}, 1.5 + 0.35 * VFData.FISH_ORDER.find(best), true, now)
	changed.emit()
	return ""

func tok_flex_ready_in() -> float:
	return maxf(0.0, TOK_FLEX_GAP - (_tok_now() - tok_last_flex))

# --------------------------------------------------------------- milestones
func tok_milestone_reward(m: int) -> Dictionary:
	var r: Array = TOK_MILESTONE_REWARD.get(m, [1, ""])
	var out := {"money": int(maxf(250.0, levelup_money(level)) * r[0])}
	if r[1] != "": out["chest"] = r[1]
	return out

func tok_milestone_state(m: int) -> String:
	if m in tok_claimed: return "claimed"
	return "ready" if tok_followers() >= m else "locked"

func tok_claim_milestone(m: int) -> Dictionary:
	if not m in TOK_MILESTONES: return {"error": "Unknown milestone."}
	if m in tok_claimed: return {"error": "Already claimed."}
	if tok_followers() < m: return {"error": "Reach %s followers first." % fmt(m)}
	var r := tok_milestone_reward(m)
	tok_claimed.append(m)
	var chest := _tok_give(r)
	changed.emit()
	return {"text": goal_reward_text(r), "chest": chest, "reward": r}

func _tok_give(r: Dictionary) -> Dictionary:
	if r.has("money"): money += int(r.money)
	if r.has("bait"):
		bait_stock[r.bait[0]] = int(bait_stock.get(r.bait[0], 0)) + int(r.bait[1])
		if bait == "" or not has_bait(): bait = r.bait[0]
	if r.has("chest"): return _open_chest(String(r.chest))        # (the phone's notification says what was in it)
	return {}

# ----------------------------------------------------------- daily challenge
func tok_challenge() -> Dictionary:
	_tok_roll_day()
	return tok_ch

func _tok_roll_day() -> void:
	var t := _today()
	if String(tok_ch.get("day", "")) == t: return
	tok_ch = _tok_make_challenge(t)
	tok_ch_prog = 0
	tok_ch_claimed = false
	tok_liked = tok_liked.filter(func(id): return String(id).begins_with(t))

## Expected fish per cast with your current setup (mirrors the Buffs panel).
func _tok_avg_fish() -> float:
	var r: Dictionary = VFData.RODS[rod]
	var v: float = (r.min + r.max) / 2.0 * fish_catch_mult() + boats_owned
	if has_bait(): v += round(float(VFData.BAITS[bait].get("fish", 0)) * bait_eff())
	return maxf(1.0, v * VFData.BIOMES[biome].catch_rate * float(r.get("biome_mult", {}).get(biome, 1.0)))

static func _tok_nice(v: float, lo: int) -> int:
	var step := 1.0
	if v >= 5000.0: step = 500.0
	elif v >= 1000.0: step = 100.0
	elif v >= 200.0: step = 50.0
	elif v >= 50.0: step = 10.0
	elif v >= 10.0: step = 5.0
	return maxi(lo, int(round(v / step) * step))

## Built once per day from your biome and gear (~100 casts of work).
func _tok_make_challenge(day: String) -> Dictionary:
	var h := absi(hash("fishtok-challenge:" + day))
	var kinds := ["species", "species", "fish"]
	if level >= 10: kinds.append("chests")
	var kind: String = kinds[h % kinds.size()]
	var avg := _tok_avg_fish()
	var c := {"day": day, "kind": kind, "fish": "", "goal": 0, "biome": biome}
	if kind == "species":
		var odds := species_odds("", "", -1.0, 1.0, true)        # (the day's goal doesn't depend on the weather when it was made)
		var names: Array = VFData.BIOMES[biome].fish
		var pick := 0
		for i in range(4, 0, -1):          # the rarest fish you land about once every 12 casts
			if avg * odds[i] >= 0.08:
				pick = i
				break
		c.fish = names[pick]
		c.goal = _tok_nice(avg * odds[pick] * 100.0, 5)
	elif kind == "fish":
		c.goal = _tok_nice(avg * 120.0, 50)
	else:
		c.goal = _tok_nice(treasure_chance() * 150.0, 2)
	c.reward = _tok_challenge_reward((h / 7) % 3)
	return c

func _tok_challenge_reward(kind: int) -> Dictionary:
	var base := maxi(200, levelup_money(level) * 2)
	if kind == 1:
		var b := "Worms"
		for x in VFData.BAIT_ORDER:
			if VFData.BAITS[x].level <= level and x != "Support Bait": b = x
		return {"bait": [b, clampi(base / int(VFData.BAITS[b].cost), 10, 250)]}
	if kind == 2:
		return {"chest": "uncommon" if level < 20 else ("rare" if level < 100 else "epic")}
	return {"money": base}

func _tok_ch_gain(res: Dictionary) -> int:
	match String(tok_ch.get("kind", "")):
		"species": return int(res.get("fish", {}).get(tok_ch.fish, 0))
		"fish": return int(res.get("count", 0))
		"chests": return 0 if res.get("chest", {}).is_empty() else 1
	return 0

func tok_challenge_text(c: Dictionary = {}) -> String:
	if c.is_empty(): c = tok_challenge()
	match String(c.get("kind", "")):
		"species": return "Catch %s %s" % [commas(int(c.goal)), c.fish]
		"fish": return "Catch %s fish" % commas(int(c.goal))
		"chests": return "Open %d chests" % int(c.goal)
	return ""

func tok_challenge_done() -> bool:
	return tok_ch_prog >= int(tok_challenge().get("goal", 1))

func tok_claim_challenge() -> Dictionary:
	_tok_roll_day()
	if tok_ch_claimed: return {"error": "Already claimed today. New challenge tomorrow!"}
	if tok_ch_prog < int(tok_ch.goal): return {"error": "Not done yet: %s / %s" % [commas(tok_ch_prog), commas(int(tok_ch.goal))]}
	tok_ch_claimed = true
	var chest := _tok_give(tok_ch.reward)
	changed.emit()
	return {"text": goal_reward_text(tok_ch.reward), "chest": chest}

# ------------------------------------------------------------- badge & seen
## Red badge on the Phone pill: unclaimed milestones + a finished challenge +
## "something new today". Also announces newly reached milestones once.
func tok_badge() -> int:
	var fans := tok_followers()
	var n := 0
	for m in TOK_MILESTONES:
		if fans >= m and not m in tok_claimed:
			n += 1
			if m > tok_announced:
				tok_announced = m
				toast.emit("FishTok: %s followers! Claim your reward on the phone (P)" % fmt(m), "quest")
	if tok_challenge_done() and not tok_ch_claimed: n += 1
	if tok_seen_day != _today(): n += 1
	return n

func tok_mark_seen() -> void:
	tok_seen_day = _today()

func tok_toggle_like(id: String) -> bool:
	if id in tok_liked:
		tok_liked.erase(id)
		return false
	tok_liked.append(id)
	if tok_liked.size() > 200: tok_liked.pop_front()
	return true

# --------------------------------------------------------------- save/load
func _tok_dict() -> Dictionary:
	return {"posts": tok_posts, "next_id": tok_next_id, "banked_likes": tok_banked_likes,
		"banked_followers": tok_banked_followers, "claimed": tok_claimed, "announced": tok_announced,
		"best_haul": tok_best_haul, "last_post": tok_last_post, "last_flex": tok_last_flex,
		"ch": tok_ch, "ch_prog": tok_ch_prog, "ch_claimed": tok_ch_claimed, "seen_day": tok_seen_day,
		"liked": tok_liked, "trend_day": tok_trend_day, "trend": tok_trend, "dock": tok_dock, "dock_tip": tok_dock_tip}

func _tok_apply(t: Dictionary) -> void:
	tok_posts = []
	for p in t.get("posts", []):
		if typeof(p) != TYPE_DICTIONARY: continue
		var fish := String(p.get("fish", ""))
		tok_posts.append({"id": int(p.get("id", 0)), "kind": String(p.get("kind", "flex")), "t": float(p.get("t", 0.0)),
			"peak": int(p.get("peak", 0)), "q": float(p.get("q", 1.0)), "fish": fish if VFData.FISH.has(fish) else "",
			"tier": String(p.get("tier", "")), "count": int(p.get("count", 0)), "level": int(p.get("level", 1)),
			"biome": String(p.get("biome", "River")) if VFData.BIOMES.has(String(p.get("biome", ""))) else "River"})
	tok_next_id = int(t.get("next_id", tok_posts.size() + 1))
	tok_banked_likes = int(t.get("banked_likes", 0))
	tok_banked_followers = int(t.get("banked_followers", 0))
	tok_claimed = []
	for m in t.get("claimed", []): tok_claimed.append(int(m))
	tok_announced = int(t.get("announced", 0))
	tok_best_haul = int(t.get("best_haul", 0))
	tok_last_post = _not_ahead(t.get("last_post", 0.0))
	tok_last_flex = _not_ahead(t.get("last_flex", 0.0))
	tok_ch = {}
	var c = t.get("ch", {})
	if typeof(c) == TYPE_DICTIONARY and c.has("day") and c.has("reward"):
		var fish := String(c.get("fish", ""))
		var r: Dictionary = c.reward if typeof(c.reward) == TYPE_DICTIONARY else {"money": 200}
		var clean_r := {}
		if r.has("money"): clean_r["money"] = int(r.money)
		if r.has("chest"): clean_r["chest"] = String(r.chest)
		if r.has("bait") and typeof(r.bait) == TYPE_ARRAY and r.bait.size() == 2 and VFData.BAITS.has(String(r.bait[0])):
			clean_r["bait"] = [String(r.bait[0]), int(r.bait[1])]
		if clean_r.is_empty(): clean_r = {"money": 200}
		tok_ch = {"day": String(c.day), "kind": String(c.get("kind", "fish")), "fish": fish if VFData.FISH.has(fish) else "",
			"goal": maxi(1, int(c.get("goal", 50))), "biome": String(c.get("biome", "River")), "reward": clean_r}
		if tok_ch.kind == "species" and tok_ch.fish == "": tok_ch.kind = "fish"
	tok_ch_prog = int(t.get("ch_prog", 0))
	tok_ch_claimed = bool(t.get("ch_claimed", false))
	tok_seen_day = String(t.get("seen_day", ""))
	tok_liked = []
	for id in t.get("liked", []): tok_liked.append(String(id))
	tok_trend_day = String(t.get("trend_day", ""))
	tok_trend = String(t.get("trend", ""))
	tok_dock = bool(t.get("dock", true))
	tok_dock_tip = bool(t.get("dock_tip", false))


# ======================================================================
# ---- 1.0: events, event fish & the Event Shop, shinies, Pearls & Supporter Packs, ads
# Data in vf_data.gd (EVENTS, EVENT_FISH, EVENT_SHOP, SHINY_*, PACKS, PEARL_*, AD_*).
# Real-money purchases arrive from the Store autoload (Google Play) through grant_purchase(),
# rewarded ads from the Ads autoload through grant_ad(), and shiny rolls are decided by the server
# (Backend.try_shiny) and land here through add_shiny().

var pearls := 0
var packs: Array = []                     # Supporter Packs owned (product ids), kept forever
var purchases: Array = []                 # purchase tokens already granted (never twice)
var money2x_until := 0.0                  # Double Money (a rewarded ad) runs until then
var ad_day := ""
var ad_count := {}                        # ad reward id -> watched today ("total" = all of them)
var ev_play := 0.0                        # seconds of active play toward the next event
var ev_id := ""                           # the running event ("" = none)
var ev_until := 0.0                       # unix time the running event ends
var ev_last := ""                         # never the same event twice in a row
var ev_boss_hp := 0
var stars := 0                            # Event Stars
var event_fish := {}                      # event fish -> caught
var shinies := {}                         # species -> [serial numbers] (a mirror of the server's list)
var shiny_lure := 0                       # catches left with a Shiny Lure on
var _last_active := -1000.0               # unix time of the last cast you made (active play)

# ------------------------------------------------------------------ perks
## Supporter Pack perks add up: "money", "xp", "worker", "shiny" (fractions).
func perk(key: String) -> float:
	var s := 0.0
	for id in packs:
		if VFData.PACKS.has(id): s += float(VFData.PACKS[id].perks.get(key, 0.0))
	return s

func shiny_species_owned() -> int:
	var n := 0
	for sp_name in shinies:
		if not (shinies[sp_name] as Array).is_empty(): n += 1
	return n

func shiny_bonus() -> float:
	return VFData.SHINY_SELL_BONUS * shiny_species_owned()

func money2x_left() -> float:
	return maxf(0.0, money2x_until - Time.get_unix_time_from_system())

# ------------------------------------------------------------------ events
func event_active() -> bool:
	return ev_id != "" and Time.get_unix_time_from_system() < ev_until

func event_left() -> float:
	return maxf(0.0, ev_until - Time.get_unix_time_from_system()) if ev_id != "" else 0.0

## seconds of active play until the next event (0 while one runs)
func event_next_in() -> float:
	return 0.0 if ev_id != "" else maxf(0.0, VFData.EVENT_EVERY - ev_play)

func event_mult(key: String) -> float:
	if not event_active(): return 1.0
	return float(VFData.EVENTS[ev_id].get(key, 1.0))

func _ev_tick(delta: float) -> void:
	var now := Time.get_unix_time_from_system()
	if ev_id != "":
		if now >= ev_until: _ev_end(false)
		return
	if now - _last_active < VFData.EVENT_IDLE:
		ev_play += delta
		if ev_play >= VFData.EVENT_EVERY: start_event()

## Start an event now (id "" = a random one, never the last one). Returns "" or why not.
func start_event(id: String = "") -> String:
	if ev_id != "": return "An event is already on."
	if id == "":
		var pool: Array = VFData.EVENT_ORDER.filter(func(e): return e != ev_last)
		id = pool[rng.randi() % pool.size()]
	if not VFData.EVENTS.has(id): return "Unknown event."
	ev_id = id
	ev_last = id
	ev_play = 0.0
	ev_until = Time.get_unix_time_from_system() + float(VFData.EVENTS[id].secs)
	ev_boss_hp = int(VFData.EVENTS[id].get("boss_hp", 0))
	event_started.emit(id)
	changed.emit()
	save_game()
	return ""

func _ev_end(boss_caught: bool) -> void:
	if ev_id == "": return
	var id := ev_id
	ev_id = ""
	ev_until = 0.0
	if id == "boss" and not boss_caught:
		stars += 3
		toast.emit("The Leviathan got away... +3 Event Stars for trying", "warn")
	event_ended.emit(id, boss_caught)
	changed.emit()
	save_game()

## what an event fish pays at your level
func event_fish_money(f: String) -> int:
	return int(maxf(500.0, levelup_money(level) * float(VFData.EVENT_FISH[f].money)))

## after every cast you make: active play, event stars, event fish, the boss, shiny tickets
func _v1_on_catch(res: Dictionary, caught: Dictionary) -> void:
	if not auto_cast: _last_active = Time.get_unix_time_from_system()    # (auto-fish isn't active play)
	if event_active():
		res.stars = 1
		var f: String = VFData.EVENTS[ev_id].fish_id
		if ev_id == "boss":
			ev_boss_hp = maxi(0, ev_boss_hp - (2 if res.reel == "win" else 1))
			res.boss_hp = ev_boss_hp
			if ev_boss_hp == 0:
				res.event_fish = f
				res.boss_caught = true
				if res.chest.is_empty(): res.chest = _open_chest("legendary")
		elif rng.randf() < float(VFData.EVENT_FISH[f].chance):
			res.event_fish = f
		if res.event_fish != "":
			res.event_money = event_fish_money(res.event_fish)
			money += res.event_money
			stats.money_earned += res.event_money
			res.stars += int(VFData.EVENT_FISH[res.event_fish].stars)
			event_fish[res.event_fish] = int(event_fish.get(res.event_fish, 0)) + 1
		stars += res.stars
	# shiny ticket: a random fish of this catch (common fish more often, like in the water)
	var n := int(res.count)
	if n > 0 and not auto_cast and rng.randf() < shiny_ticket_chance():
		var k := rng.randi_range(1, n)
		for sp_name in caught:
			k -= int(caught[sp_name])
			if k <= 0:
				res.shiny_ticket = sp_name
				break
	if shiny_lure > 0 and n > 0 and not auto_cast:
		shiny_lure -= 1

func shiny_ticket_chance() -> float:
	return VFData.SHINY_TICKET * event_mult("shiny") * (1.0 + perk("shiny")) * (VFData.SHINY_LURE_MULT if shiny_lure > 0 else 1.0)

# ------------------------------------------------------------------ shinies
## The server minted a shiny for you (serial No. n of SHINY_SUPPLY)
func add_shiny(species: String, serial: int) -> void:
	if not VFData.FISH.has(species): return
	var a: Array = shinies.get(species, [])
	if not serial in a: a.append(serial)
	shinies[species] = a
	changed.emit()
	save_game()

## The server's list of your shinies: [{"species", "serial"}] (it wins over this device's mirror)
func set_shinies(rows: Array) -> void:
	var out := {}
	for r in rows:
		if typeof(r) != TYPE_DICTIONARY: continue
		var s := String(r.get("species", ""))
		if not VFData.FISH.has(s): continue
		var a: Array = out.get(s, [])
		a.append(int(r.get("serial", 0)))
		out[s] = a
	shinies = out
	changed.emit()

# --------------------------------------------------------- pearls & packs
## Google Play confirmed a purchase (or a test purchase): give what it holds. token: the purchase token,
## remembered so the same purchase is never granted twice. Supporter Packs are kept forever.
func grant_purchase(product_id: String, token: String = "") -> Dictionary:
	if token != "" and token in purchases: return {"error": "Already granted."}
	var got := {}
	if VFData.PACKS.has(product_id):
		if product_id in packs: return {"error": "You already own the %s." % VFData.PACKS[product_id].name}
		var d: Dictionary = VFData.PACKS[product_id]
		packs.append(product_id)
		pearls += int(d.pearls)
		got["pearls"] = int(d.pearls)
		var rods: Array = ["Supporter Rod"]
		rods.append_array(d.get("rods", []))
		for r in rods:
			if not r in owned_rods: owned_rods.append(r)
		got["rods"] = rods
		for b in d.get("boost", []): add_boost(String(b[0]), float(b[1]))
	elif VFData.PEARL_PACKS.has(product_id):
		pearls += int(VFData.PEARL_PACKS[product_id].pearls)
		got["pearls"] = int(VFData.PEARL_PACKS[product_id].pearls)
	else:
		return {"error": "Unknown product."}
	if token != "":
		purchases.append(token)
		if purchases.size() > 300: purchases.pop_front()
	toast.emit("Thank you!  %s" % got_text(got), "buy")
	changed.emit()
	save_game()
	return {"ok": true, "got": got}

## "+150 Pearls  Supporter Rod, Pearl Rod  +$12K" for toasts
func got_text(got: Dictionary) -> String:
	var bits := []
	if got.has("pearls"): bits.append("+%s Pearls" % commas(int(got.pearls)))
	if got.has("rods"): bits.append(", ".join(got.rods))
	if got.has("money"): bits.append("+$" + fmt(got.money))
	if got.has("xp"): bits.append("+%s XP" % fmt(got.xp))
	if got.has("chest"): bits.append("%s chest: %s" % [String(got.chest.get("tier", "")).capitalize(), chest_text(got.chest)])
	if got.has("bait"): bits.append("%s %s" % [commas(int(got.bait[1])), got.bait[0]])
	if got.has("spins"): bits.append("+%d spin%s" % [int(got.spins), "" if int(got.spins) == 1 else "s"])
	if got.has("offline"): bits.append("+%s fish" % commas(int(got.offline.n)))
	return "  ".join(bits)

## Pearl Shop / Event Shop / ad rewards: one item's effects. Returns what you got or {"error"}.
func _give_item(d: Dictionary) -> Dictionary:
	if d.has("event"):
		var why := start_event()
		if why != "": return {"error": why}
	var got := {}
	for b in d.get("boost", []):
		add_boost(String(b[0]), float(b[1]))
	if d.has("money_levels"):
		got["money"] = int(maxf(1000.0, levelup_money(level)) * float(d.money_levels))
		money += got.money
		stats.money_earned += got.money
	if d.has("xp_frac"):
		got["xp"] = int(xp_to_next() * float(d.xp_frac))
		add_xp(got.xp)
	if d.has("chest"):
		got["chest"] = _open_chest(String(d.chest))
		chest_found.emit(got.chest, "reward")
	if d.has("lure"):
		shiny_lure += int(d.lure)
	if d.has("rod"):
		if not d.rod in owned_rods: owned_rods.append(d.rod)
		if rod_usable(d.rod) or not rod_usable(): rod = d.rod
		got["rods"] = [d.rod]
	if d.has("money2x"):
		var now := Time.get_unix_time_from_system()
		money2x_until = minf(maxf(now, money2x_until) + float(d.money2x), now + 3600.0)
	if d.has("pearls"):
		pearls += int(d.pearls)
		got["pearls"] = int(d.pearls)
	if d.has("bait_best"):
		var b := best_bait()
		bait_stock[b] = int(bait_stock.get(b, 0)) + int(d.bait_best)
		if bait == "" or not has_bait(): bait = b
		got["bait"] = [b, int(d.bait_best)]
	if d.has("spin"):
		spins += int(d.spin)
		got["spins"] = int(d.spin)
	if d.has("offline2x"):
		var r := collect_offline(2.0)
		if r.has("error"): return r
		got["offline"] = r
	return got

func buy_pearl_item(id: String) -> Dictionary:
	var d: Dictionary = VFData.PEARL_SHOP[id]
	if d.has("rod") and d.rod in owned_rods: return {"error": "You already own the %s." % d.rod}
	if d.has("event") and ev_id != "": return {"error": "An event is already on."}
	if pearls < int(d.cost): return {"error": "Not enough Pearls."}
	pearls -= int(d.cost)
	var got := _give_item(d)
	if got.has("error"):
		pearls += int(d.cost)
		return got
	changed.emit()
	save_game()
	return got

func buy_event_item(id: String) -> Dictionary:
	var d: Dictionary = VFData.EVENT_SHOP[id]
	if d.has("rod") and d.rod in owned_rods: return {"error": "You already own the %s." % d.rod}
	if stars < int(d.cost): return {"error": "Not enough Event Stars."}
	stars -= int(d.cost)
	var got := _give_item(d)
	changed.emit()
	save_game()
	return got

# ---------------------------------------------------------------------- ads
func _ad_roll_day() -> void:
	var t := _today()
	if ad_day != t:
		ad_day = t
		ad_count = {}

## how many more times today this ad reward can be watched (0 = none)
func ad_left(id: String) -> int:
	_ad_roll_day()
	var left := VFData.AD_DAILY_MAX - int(ad_count.get("total", 0))
	var d: Dictionary = VFData.AD_REWARDS[id]
	if d.has("max"): left = mini(left, int(d.max) - int(ad_count.get(id, 0)))
	return maxi(0, left)

## a rewarded ad was watched to the end (Ads autoload): give its reward
func grant_ad(id: String) -> Dictionary:
	if not VFData.AD_REWARDS.has(id): return {"error": "Unknown reward."}
	if ad_left(id) <= 0: return {"error": "That's all for today. Come back tomorrow!"}
	ad_count[id] = int(ad_count.get(id, 0)) + 1
	ad_count["total"] = int(ad_count.get("total", 0)) + 1
	var got := _give_item(VFData.AD_REWARDS[id])
	changed.emit()
	save_game()
	return got

# ---------------------------------------------------------------- save/load
func _v1_dict() -> Dictionary:
	return {"pearls": pearls, "packs": packs, "purchases": purchases, "money2x_until": money2x_until,
		"ad_day": ad_day, "ad_count": ad_count, "ev_play": ev_play, "ev_id": ev_id, "ev_until": ev_until,
		"ev_last": ev_last, "ev_boss_hp": ev_boss_hp, "stars": stars, "event_fish": event_fish,
		"shinies": shinies, "shiny_lure": shiny_lure}

func _v1_apply(d: Dictionary) -> void:
	pearls = maxi(0, int(d.get("pearls", 0)))
	packs = []
	for p in d.get("packs", []):
		if VFData.PACKS.has(String(p)) and not String(p) in packs: packs.append(String(p))
	purchases = []
	for t in d.get("purchases", []): purchases.append(String(t))
	money2x_until = float(d.get("money2x_until", 0.0))
	ad_day = String(d.get("ad_day", ""))
	var ac = d.get("ad_count", {})
	ad_count = _ints(ac) if typeof(ac) == TYPE_DICTIONARY else {}
	ev_play = clampf(float(d.get("ev_play", 0.0)), 0.0, VFData.EVENT_EVERY)
	ev_id = String(d.get("ev_id", ""))
	if not VFData.EVENTS.has(ev_id): ev_id = ""
	ev_until = float(d.get("ev_until", 0.0))
	if ev_id != "": ev_until = minf(ev_until, Time.get_unix_time_from_system() + float(VFData.EVENTS[ev_id].secs))
	ev_last = String(d.get("ev_last", ""))
	ev_boss_hp = int(d.get("ev_boss_hp", 0))
	stars = maxi(0, int(d.get("stars", 0)))
	event_fish = {}
	var ef = d.get("event_fish", {})
	if typeof(ef) == TYPE_DICTIONARY:
		for f in ef:
			if VFData.EVENT_FISH.has(String(f)): event_fish[String(f)] = int(ef[f])
	shinies = {}
	var sh = d.get("shinies", {})
	if typeof(sh) == TYPE_DICTIONARY:
		for s in sh:
			if VFData.FISH.has(String(s)) and typeof(sh[s]) == TYPE_ARRAY:
				var a: Array = []
				for n in sh[s]: a.append(int(n))
				shinies[String(s)] = a
	shiny_lure = maxi(0, int(d.get("shiny_lure", 0)))


# ======================================================================
# ---- Idle: auto-fish, the Fleet, the catch while you were away, the 7-day calendar, the daily spin
# Data in vf_data.gd ("idle"), UI in vf_idle_ui.gd. Not part of the bot.
#  * Auto-fish casts your own boat on its own (vf_main, AUTO_SLOW x the cooldown apart).
#  * Crews fish all the time: one trip each every crew_trip_secs(), landed in batches every 2 seconds.
#  * While the game isn't running (closed, a phone in the background, a laptop asleep) the crews fish on
#    at offline_rate() for up to offline_cap_secs(); the catch waits in `offline` until it's collected.

var auto_on := false                      # auto-fish (your own boat), the player's switch
var crews := 0                            # crews hired: the k-th sails VFData.BOAT_ORDER[k - 1]
var fleet_up := {}                        # FLEET_UPGRADES id -> level
var fleet_fish_total := 0
var idle_seen := 0.0                      # unix time the game last ran (the offline clock starts here)
var offline := {}                         # the catch waiting to be collected: {away, secs, n, xp, fish}
var spin_day := ""                        # the UTC day the free spin was last used
var spins := 0                            # extra spins (the calendar, ads)
var auto_cast := false                    # runtime: the cast now running is an auto cast (vf_main sets it)
var _crew_accum := 0.0
var _crew_tick := 0.0
var _crew_said := 0                       # ticks ms of the last `changed` the crews sent

# --------------------------------------------------------------- auto-fish
func auto_unlocked() -> bool:
	return level >= VFData.AUTO_LEVEL or prestige > 0

func set_auto(on: bool) -> void:
	if on and not auto_unlocked(): return
	auto_on = on
	changed.emit()
	save_game()

# ------------------------------------------------------------------- fleet
func fleet_unlocked() -> bool:
	return level >= VFData.FLEET_LEVEL or prestige > 0 or crews > 0

## money for crew number k (1 = the first)
static func crew_cost(k: int) -> int:
	return int(round(VFData.CREW_COST * pow(VFData.CREW_GROWTH, k - 1)))

func next_crew_cost() -> int:
	return -1 if crews >= VFData.BOAT_ORDER.size() else crew_cost(crews + 1)

func hire_crew() -> String:
	if not fleet_unlocked(): return "The fleet unlocks at level %d." % VFData.FLEET_LEVEL
	var c := next_crew_cost()
	if c < 0: return "Every boat has a crew."
	if not _spend(c): return "Not enough money."
	crews += 1
	toast.emit("The %s crew is fishing for you, even while you're away!" % VFData.BOAT_ORDER[crews - 1], "buy")
	changed.emit()
	check_goals()
	save_game()
	return ""

func fleet_lv(id: String) -> int:
	return int(fleet_up.get(id, 0))

func fleet_up_cost(id: String) -> int:
	var d: Dictionary = VFData.FLEET_UPGRADES[id]
	if fleet_lv(id) >= int(d.max): return -1
	return int(round(float(d.cost) * pow(float(d.growth), fleet_lv(id))))

func buy_fleet_up(id: String) -> String:
	if crews <= 0: return "Hire a crew first."
	var c := fleet_up_cost(id)
	if c < 0: return "Maxed."
	if not _spend(c): return "Not enough money."
	fleet_up[id] = fleet_lv(id) + 1
	changed.emit()
	save_game()
	return ""

## what the fleet upgrade `id` adds at its level (VFData.FLEET_UPGRADES "step")
func fleet_bonus(id: String) -> float:
	return float(VFData.FLEET_UPGRADES[id].step) * fleet_lv(id)

func crew_trip_secs() -> float:
	return VFData.CREW_TRIP / (1.0 + fleet_bonus("speed"))

func crew_fish_mult() -> float:
	return 1.0 + fleet_bonus("nets")

func crew_trips_per_min() -> float:
	return crews * 60.0 / crew_trip_secs()

## the fish one crew trip lands on average (_fish_count(true) without the dice, timed boosts or doubles)
func crew_trip_fish() -> float:
	var r: Dictionary = VFData.RODS[rod]
	var v: float = (r.min + r.max) / 2.0 * fish_catch_mult() * (1.0 + 0.10 * up("worker_motivation") + 0.03 * charm_tier("worker"))
	v = (v + boats_owned) * VFData.BIOMES[biome].catch_rate * float(r.get("biome_mult", {}).get(biome, 1.0))
	return v * crew_fish_mult()

func fleet_fish_per_min() -> float:
	return crew_trips_per_min() * crew_trip_fish()

func _idle_tick(delta: float) -> void:
	var now := Time.get_unix_time_from_system()
	if idle_seen > 0.0 and now - idle_seen >= VFData.OFFLINE_MIN:
		offline_check()                    # the game didn't run for a while: a phone in the background, a sleep
	idle_seen = now
	if crews <= 0: return
	_crew_accum += minf(delta, 1.0) * crews / crew_trip_secs()
	_crew_tick += delta
	if _crew_tick < 2.0: return
	_crew_tick = 0.0
	var k := int(_crew_accum)
	if k > 0:
		_crew_accum -= k
		_crew_trips(k)

## k crew trips at once (like the bot's worker trips: boosts and events count, bait doesn't)
func _crew_trips(k: int) -> void:
	var n := 0
	for i in k: n += _fish_count(true)
	n = int(round(n * crew_fish_mult()))
	if n <= 0: return
	var caught := _distribute(n)
	var gx := 0.0
	for f in caught:
		inventory[f] = int(inventory.get(f, 0)) + caught[f]
		gx += caught[f] * VFData.FISH[f].xp
	fleet_fish_total += n
	add_xp(int(round(gx * xp_mult() * VFData.CREW_XP)))
	crew_trip.emit(n)
	var now := Time.get_ticks_msec()
	if now - _crew_said >= 10000:          # (the HUD follows crew_trip; open menus re-draw at most every 10 s)
		_crew_said = now
		changed.emit()

# ------------------------------------------------------ while you were away
func offline_cap_secs() -> float:
	return VFData.OFFLINE_HOURS * 3600.0 + fleet_bonus("cooler")

func offline_rate() -> float:
	return VFData.OFFLINE_RATE + fleet_bonus("sealegs")

var parcel := 0.0                        # you were away a while: a parcel this many casts big is on its way (vf_fun.gd)

## The game runs again after it wasn't running (closed, in the background, asleep): what the crews caught
## meanwhile waits in `offline` until you collect it. _apply calls it (start, a cloud save), and _idle_tick.
func offline_check() -> void:
	var now := Time.get_unix_time_from_system()
	var away := now - idle_seen
	var first := idle_seen <= 0.0
	idle_seen = now
	if not first and tutorial >= 99 and away >= VFData.PARCEL_AWAY:
		parcel = clampf(away / 3600.0, VFData.PARCEL_CASTS[0], VFData.PARCEL_CASTS[1])
	if first or away < VFData.OFFLINE_MIN or crews <= 0: return
	var secs := minf(away, offline_cap_secs())
	var visitors := aquarium_income()
	var n := int(round(crews * secs / crew_trip_secs() * offline_rate() * crew_trip_fish() * (1.0 + visitors)))
	if n <= 0: return
	var caught := _distribute(n)
	var gx := 0.0
	for f in caught: gx += caught[f] * VFData.FISH[f].xp
	var o: Dictionary = offline if not offline.is_empty() else {"away": 0.0, "secs": 0.0, "n": 0, "xp": 0, "fish": {}, "aquarium": 0.0}
	o.aquarium = visitors
	o.away = float(o.away) + away
	o.secs = float(o.secs) + secs
	o.n = int(o.n) + n
	o.xp = int(o.xp) + int(round(gx * xp_mult() * VFData.CREW_XP))
	for f in caught: o.fish[f] = int(o.fish.get(f, 0)) + caught[f]
	offline = o
	offline_ready.emit(o)

## what the waiting catch sells for today
func offline_value() -> int:
	var v := 0.0
	var fish: Dictionary = offline.get("fish", {})
	for f in fish: v += int(fish[f]) * fish_price(f)
	return int(round(v * sell_mult()))

## the waiting catch goes into your hold (mult 2: a rewarded ad)
func collect_offline(mult := 1.0) -> Dictionary:
	if offline.is_empty(): return {"error": "Nothing to collect."}
	var o := offline
	offline = {}
	var n := 0
	for f in o.fish:
		var c := int(round(int(o.fish[f]) * mult))
		inventory[f] = int(inventory.get(f, 0)) + c
		n += c
	fleet_fish_total += n
	var gx := int(round(int(o.xp) * mult))
	add_xp(gx)
	changed.emit()
	save_game()
	return {"n": n, "xp": gx}

# --------------------------------------------------------- calendar & spin
## days of the current 7-day run already claimed (0-7); a missed day (48 hours) starts it over
func calendar_done() -> int:
	if daily_streak <= 0 or Time.get_unix_time_from_system() - daily_last >= 172800.0: return 0
	var d := ((daily_streak - 1) % 7) + 1
	return 0 if d == 7 and daily_ready_in() <= 0.0 else d

## the calendar day (1-7) the next claim pays
func calendar_next() -> int:
	return calendar_done() % 7 + 1

func best_bait() -> String:
	var b := "Worms"
	for x in VFData.BAIT_ORDER:
		if VFData.BAITS[x].level <= level and x != "Support Bait": b = x
	return b

func spin_free() -> bool:
	return spin_day != _today()

func spins_left() -> int:
	return spins + (1 if spin_free() else 0)

## Spin the wheel: the day's free spin first, then extra spins. -> {index, got} or {error}
func spin() -> Dictionary:
	if level < VFData.DAILY_LEVEL: return {"error": "The daily spin unlocks at level %d." % VFData.DAILY_LEVEL}
	if spin_free(): spin_day = _today()
	elif spins > 0: spins -= 1
	else: return {"error": "No spins left. A free one comes tomorrow!"}
	var total := 0.0
	for x in VFData.SPIN: total += float(x.w)
	var roll := rng.randf() * total
	var i := 0
	while i < VFData.SPIN.size() - 1 and roll >= float(VFData.SPIN[i].w):
		roll -= float(VFData.SPIN[i].w)
		i += 1
	var got := _give_item(VFData.SPIN[i])
	changed.emit()
	save_game()
	return {"index": i, "got": got}

# ---------------------------------------------------------------- save/load
func _idle_dict() -> Dictionary:
	return {"auto": auto_on, "crews": crews, "fleet_up": fleet_up, "fleet_fish": fleet_fish_total, "seen": idle_seen,
		"offline": offline, "spin_day": spin_day, "spins": spins}

func _idle_apply(d: Dictionary) -> void:
	auto_on = bool(d.get("auto", false))
	crews = clampi(int(d.get("crews", 0)), 0, VFData.BOAT_ORDER.size())
	fleet_up = {}
	var fu = d.get("fleet_up", {})
	if typeof(fu) == TYPE_DICTIONARY:
		for k in fu:
			if VFData.FLEET_UPGRADES.has(String(k)):
				fleet_up[String(k)] = clampi(int(fu[k]), 0, int(VFData.FLEET_UPGRADES[String(k)].max))
	fleet_fish_total = maxi(0, int(d.get("fleet_fish", 0)))
	idle_seen = float(d.get("seen", 0.0))
	offline = {}
	var o = d.get("offline", {})
	if typeof(o) == TYPE_DICTIONARY and typeof(o.get("fish")) == TYPE_DICTIONARY:
		var fish := {}
		for f in o.fish:
			if VFData.FISH.has(String(f)) and int(o.fish[f]) > 0: fish[String(f)] = int(o.fish[f])
		if not fish.is_empty():
			offline = {"away": float(o.get("away", 0.0)), "secs": float(o.get("secs", 0.0)), "n": int(o.get("n", 0)),
				"xp": maxi(0, int(o.get("xp", 0))), "fish": fish, "aquarium": float(o.get("aquarium", 0.0))}
	spin_day = String(d.get("spin_day", ""))
	spins = maxi(0, int(d.get("spins", 0)))
	_crew_accum = 0.0


# ======================================================================
# ---- Gerald
# The Most Wanted: seven outlaws to chase, one per biome. Data in vf_data.gd (GERALD). vf_main._do_cast asks gerald_due();
# vf_minigame.gd plays the round (setup_rival) and vf_fun.rival_result() calls gerald_result(). All of it survives prestige.

# stage: the row of VFData.GERALD he's on (its size: all over). tries: he's beaten you this many times on it. casts: since you last met.
var gerald := {"stage": 0, "casts": 0, "tries": 0, "wins": 0, "losses": 0}

## how many casts until he bites: 0 = he's due. -1 = he isn't here (another biome, too low a level, all over, still in the tutorial)
func _gerald_wait() -> int:
	var i := int(gerald.stage)
	if i >= VFData.GERALD.size() or tutorial < 99: return -1
	var s: Dictionary = VFData.GERALD[i]
	if biome != s.biome or level < int(s.level): return -1
	return maxi(0, VFData.gerald_need(i, int(gerald.tries)) - int(gerald.casts))

func gerald_due() -> bool:
	return _gerald_wait() == 0

## due within about VFData.GERALD_TEASE casts: the stage teases him
func gerald_soon() -> bool:
	var w := _gerald_wait()
	return w >= 0 and w <= VFData.GERALD_TEASE

## every cast in his biome brings him closer
func _gerald_cast() -> void:
	var i := int(gerald.stage)
	if i < VFData.GERALD.size() and biome == VFData.GERALD[i].biome:
		gerald.casts = int(gerald.casts) + 1

## The round against this stage's outlaw is decided (instead of cast_reel: they aren't a catch). stage: the row it was played on.
## Win: caught, the bounty, the next one is wanted (and at the end of a run, "hat": the hat you got). escaped: never, any more.
func gerald_result(won: bool) -> Dictionary:
	var i := int(gerald.stage)
	var out := {"caught": false, "escaped": false, "pay": 0, "line": "", "stage": i, "who": "", "hat": ""}
	if i >= VFData.GERALD.size(): return out
	var s: Dictionary = VFData.GERALD[i]
	out.who = s.who
	gerald.casts = 0
	cast_bonus = {}                            # (an outlaw isn't a catch: a hot spot's bonus doesn't wait for the next cast)
	_last_active = Time.get_unix_time_from_system()
	_cd_override = -1.0
	if won:
		gerald.wins = int(gerald.wins) + 1
		gerald.tries = 0
		gerald.stage = i + 1
		out.pay = pay_find(float(s.bounty))
		out.caught = true
		out.line = s.caught
		if s.has("hat"):
			out.hat = s.hat
			if not s.hat in hats_owned: hats_owned.append(s.hat)
		_last_cast_ms = Time.get_ticks_msec()
		_cd_override = VFData.MINIGAME_COOLDOWN
	else:
		gerald.losses = int(gerald.losses) + 1
		gerald.tries = int(gerald.tries) + 1
		out.pay = pay_find(VFData.GERALD_TIP)
		out.line = s.lose[rng.randi() % s.lose.size()]
	changed.emit()
	save_game()
	return out

## For the WANTED pill and board: the stage you're on, or any row i. who: the outlaw's name. bounty: about what it pays you
## today. done: that row is behind you (with no i: all of it is). met: you've played the outlaws at least once. look: their
## picture (vf_minigame.rival_picture says whether it exists yet).
func gerald_info(i := -1) -> Dictionary:
	var at := int(gerald.stage)
	var row := clampi(at if i < 0 else i, 0, VFData.GERALD.size() - 1)
	var s: Dictionary = VFData.GERALD[row]
	return {"who": s.who, "biome": s.biome, "level": int(s.level), "bounty": find_value(float(s.bounty)),
		"met": int(gerald.wins) + int(gerald.losses) > 0, "done": at > row, "look": s.look}

func _gerald_apply(d) -> void:
	gerald = {"stage": 0, "casts": 0, "tries": 0, "wins": 0, "losses": 0}
	if typeof(d) == TYPE_DICTIONARY:
		gerald.stage = clampi(int(d.get("stage", 0)), 0, VFData.GERALD.size())
		for k in ["casts", "tries", "wins", "losses"]:
			gerald[k] = maxi(0, int(d.get(k, 0)))


# ======================================================================
# ---- Finds
# Three residents to find in every biome. Data in vf_data.gd (FINDS). vf_fun.gd decides when one turns up, the stage draws it
# and sends poked("find:<id>") when you tap it from close by. Survives prestige.

var finds := {}                           # id -> times found
var _find_paid_at := -1000.0              # unix time a find last paid

## You tapped this one. first: you'd never found it. pay: what it paid (a repeat pays nothing during the cooldown).
func find_tapped(id: String) -> Dictionary:
	var d := VFData.find_def(id)
	if d.is_empty(): return {"first": false, "pay": 0, "line": ""}
	var first := not finds.has(id)
	finds[id] = int(finds.get(id, 0)) + 1
	var now := Time.get_unix_time_from_system()
	var pay := 0
	if first or now - _find_paid_at >= VFData.FIND_PAY_CD:
		pay = pay_find(VFData.FIND_FIRST if first else VFData.FIND_AGAIN)
		_find_paid_at = now
	save_game()
	return {"first": first, "pay": pay, "line": d.line}

## which one turns up next in this biome: the two common ones until you've found them, then any of them, the rare one less often
func find_pick() -> String:
	var here: Dictionary = VFData.FINDS.get(biome, {})
	var common := []
	var rare := ""
	for id in here:
		if here[id].rare: rare = id
		else: common.append(id)
	if common.is_empty(): return rare
	var fresh := common.filter(func(id): return not finds.has(id))
	if not fresh.is_empty(): return fresh[rng.randi() % fresh.size()]
	if rare != "" and rng.randf() < VFData.FIND_RARE: return rare
	return common[rng.randi() % common.size()]

func _finds_apply(d) -> void:
	finds = {}
	if typeof(d) != TYPE_DICTIONARY: return
	for id in d:
		if not VFData.find_def(String(id)).is_empty(): finds[String(id)] = maxi(1, int(d[id]))


# ======================================================================
# ---- Collecting: achievements, the Fish Book's stamps, the aquarium's visitors
# Data in vf_data.gd (ACHIEVEMENTS, BOOK_BONUS, AQUARIUM_MAX), screens in vf_collect_ui.gd. It all survives prestige. `stats` is the
# dictionary at the top of this file: its counters only ever go up.

var ach_claimed := {}                     # id -> true

## n more of something an achievement counts
func stat_add(id: String, n := 1) -> void:
	stats[id] = int(stats.get(id, 0)) + n

## how far along an achievement's stat is
func stat_value(id: String) -> int:
	match id:
		"level": return maxi(level, int(stats.get("best_level", 0)))
		"crews": return maxi(crews, int(stats.get("best_crews", 0)))
		"prestige": return prestige
		"species": return discovered.size()
		"finds": return finds.size()
		"ducks": return ducks
		"hats": return hats_owned.size()
		"gerald_losses": return int(gerald.losses)
		"gerald_caught": return 1 if int(gerald.stage) > 0 else 0                        # (Gerald is the first)
		"gold_medals": return sizes.keys().filter(func(f): return medal(f) == 3).size()
		"mum_caught": return 1 if int(gerald.stage) >= VFData.GERALD.size() else 0      # (The Duchess is the last)
		"books":
			var n := 0
			for b in VFData.BIOME_ORDER:
				if book_done(b): n += 1
			return n
	return int(stats.get(id, 0))

## the achievements you've reached and not claimed yet (the Menu's badge: their count)
func ach_ready() -> Array:
	var out := []
	for a in VFData.ACHIEVEMENTS:
		if not ach_claimed.has(a.id) and stat_value(a.stat) >= int(a.goal): out.append(a.id)
	return out

## Claim one. Returns the Pearls it paid (0: not ready, or already claimed).
func ach_claim(id: String) -> int:
	if not id in ach_ready(): return 0
	var pay := int(VFData.ach_def(id).pearls)
	ach_claimed[id] = true
	pearls += pay
	changed.emit()
	save_game()
	return pay

func _ach_apply(d) -> void:
	ach_claimed = {}
	if typeof(d) != TYPE_DICTIONARY: return
	for id in d:
		if not VFData.ach_def(String(id)).is_empty(): ach_claimed[String(id)] = true

## every fish of this biome caught at least once: its stamp in the Fish Book
func book_done(b: String) -> bool:
	if not VFData.BIOMES.has(b): return false
	for f in VFData.BIOMES[b].fish:
		if not discovered.has(f): return false
	return true

## what the stamp is worth in that biome
func book_bonus(b: String) -> float:
	return VFData.BOOK_BONUS if book_done(b) else 0.0

## The aquarium: every species you've caught swims in it, and visitors pay. What it adds to the catch while you're away.
func aquarium_income() -> float:
	return minf(VFData.AQUARIUM_MAX, VFData.AQUARIUM_MAX * discovered.size() / VFData.FISH_ORDER.size())


# ======================================================================
# ---- Hats
# Silly hats for the captain. Data in vf_data.gd (HATS). The stage draws VF.hat, the shop sells them. Nothing else looks at them:
# they buy nothing but laughs. They survive prestige.

var hats_owned: Array = ["straw"]
var hat := "straw"

## what it costs today (0: not for sale, see hat_lock)
func hat_price(id: String) -> int:
	var price := float(VFData.HATS.get(id, {}).get("price", 0.0))
	return find_value(price) if price > 0.0 else 0

## why you can't get this one yet ("" = you can, if you have the money)
func hat_lock(id: String) -> String:
	if id in hats_owned or not VFData.HATS.has(id): return ""
	var d: Dictionary = VFData.HATS[id]
	if d.has("ducks") and ducks < int(d.ducks): return "Find %d rubber ducks (%d so far)." % [int(d.ducks), ducks]
	if d.has("from"): return "Catch %s." % d.from
	return ""

## Get it and put it on. Returns "" or why not.
func buy_hat(id: String) -> String:
	if not VFData.HATS.has(id): return "There's no such hat."
	if id in hats_owned: return "You already have it."
	var why := hat_lock(id)
	if why != "": return why
	if not _spend(hat_price(id)): return "Not enough money."
	hats_owned.append(id)
	wear_hat(id)
	return ""

func wear_hat(id: String) -> void:
	if not id in hats_owned or id == hat: return
	hat = id
	changed.emit()
	save_game()

func _hats_apply(owned, worn) -> void:
	hats_owned = ["straw"]
	if typeof(owned) == TYPE_ARRAY:
		for h in owned:
			if VFData.HATS.has(String(h)) and not String(h) in hats_owned: hats_owned.append(String(h))
	hat = String(worn) if String(worn) in hats_owned else "straw"
