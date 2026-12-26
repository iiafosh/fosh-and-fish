class_name VFData
extends RefCounted
## Static game data for Virtual Fisher.
##
## Sources (in priority order):
##   1. Virtual Fisher Encyclopaedia (Google Doc by @defilantema)
##   2. virtualfisher.miraheze.org wiki (Rod, Biome, Upgrade, Charm, Pet, Worker,
##      Temporary Buff, Quest pages — snapshot in wiki_dump/)
##   3. Virtual Fisher Prestige 0 Guide (Google Doc by infernal._.)
##   4. Community Prestige Shop buy-order chart (P1-P160)
## Values the sources do not state (per-level upgrade prices, chest base
## weights, prestige requirements after P0) are marked "DERIVED" and are
## chosen to match the stated totals / guide pacing.

const BIOME_ORDER := ["River", "Volcanic", "Ocean", "Sky", "Space", "Alien", "Abyss"]

## Fish lists are ordered lowest tier -> highest tier (matches the wiki's
## rod quality tables column order).
const BIOMES := {
	"River":    {"level": 1,    "cd_add": 0.0, "catch_rate": 1.0,   "pet_x": 0,
				 "fish": ["Raw Fish", "Raw Salmon", "Cod", "Tropical Fish", "Pufferfish"],
				 "accent": Color("#3ec7e0"), "desc": "Calm freshwater where every fisher starts."},
	"Volcanic": {"level": 50,   "cd_add": 0.5, "catch_rate": 0.6,   "pet_x": 2,
				 "fish": ["Raw Salmon", "Cod", "Tropical Fish", "Fiery Pufferfish", "Hot Cod"],
				 "accent": Color("#ff7a2f"), "desc": "Boiling waters under an active volcano. Unlocks Lava Fish and the Special Shop."},
	"Ocean":    {"level": 100,  "cd_add": 1.0, "catch_rate": 0.3,   "pet_x": 4,
				 "fish": ["Tropical Fish", "Pufferfish", "Squid", "Turtle", "Dolphin"],
				 "accent": Color("#2f7bff"), "desc": "Open sea. Unlocks Diamond Fish."},
	"Sky":      {"level": 250,  "cd_add": 2.0, "catch_rate": 0.12,  "pet_x": 5,
				 "fish": ["Fiery Pufferfish", "Squid", "Guardian", "Emerald Squid", "Rainbow Fish"],
				 "accent": Color("#c0392b"), "desc": "A sea of clouds between floating islands."},
	"Space":    {"level": 500,  "cd_add": 3.0, "catch_rate": 0.065, "pet_x": 7,
				 "fish": ["Raw Fish", "Raw Salmon", "Rainbow Fish", "Space Fish", "Galactic Crab"],
				 "accent": Color("#8e6cff"), "desc": "Zero-gravity currents among the stars."},
	"Alien":    {"level": 1000, "cd_add": 4.0, "catch_rate": 0.03,  "pet_x": 10,
				 "fish": ["Emerald Squid", "Rainbow Fish", "Space Fish", "Shark", "Alien Fish"],
				 "accent": Color("#4cd964"), "desc": "Strange seas under twin moons."},
	"Abyss":    {"level": 2500, "cd_add": 5.0, "catch_rate": 0.01,  "pet_x": 12,
				 "fish": ["Galactic Crab", "Shark", "Artifact Fish", "Dark Puffer", "Dark Tuna"],
				 "accent": Color("#6a2dbd"), "desc": "The lightless bottom of everything."},
}

const BEGINNER_XP := 3.0          # DERIVED: Beginner's Luck XP multiplier below level 10 (not in the bot)
const BEGINNER_XP_AT10 := 2.0     # DERIVED: fades linearly from x2 at level 10 ...
const BEGINNER_END := 25          # DERIVED: ... to x1 at level 25
const BASE_COOLDOWN := 3.5        # River base cooldown (wiki Biome page)
const MIN_COOLDOWN := 2.0         # Haste charm floor (wiki Charm page)

## Catch modes (not in the bot): "relax" = tap, wait out the cooldown (classic);
## "reel" = a short "Reel it in!" mini-game after each bite.
const CATCH_MODES := ["relax", "reel"]
const MINIGAME_FISH_BONUS := 2.0  # win the mini-game: +200% fish on that cast (owner: "make the mini game gives 200%")
const MINIGAME_COOLDOWN := 0.5    # ... and the next cast is ready after 0.5s (instead of the normal cooldown)
const MINIGAME_CHEST_MULT := 2.5  # ... and 2.5x the chance of a chest (1.1: a round takes longer than a cast, so Reel it in!
                                  # found about a third of Relax's chests, and charms; measured: tools/pace_sim.gd -- --charms)
## Interface scale for a touch screen whose short side is short_dp (CSS px on the web, dp on Android):
## about 1.28 layout px per dp, at least 500 px of height, never smaller than the 1280x720 desktop layout.
## (vf_main applies it, times the player's Settings -> Interface size, as the window's content scale;
## phones ~1.4, tablets 1. 0.5.4 used 1.15 / 460 px: testers found it too big.)
static func ui_scale_for(short_dp: float) -> float:
	if short_dp <= 0.0: return 1.0
	return clampf(720.0 / clampf(short_dp * 1.28, 500.0, 720.0), 1.0, 1.6)

## Rod "reel power" for the Reel it in! mini-game (not in the bot): 0 for the starter rod,
## 1.0 for the best rods. More power = a bigger catch zone, a faster reel and slower slipping.
static func rod_reel_power(r: String) -> float:
	if RODS.has(r) and RODS[r].has("reel"): return float(RODS[r].reel)       # exclusive rods
	var i := ROD_ORDER.find(r)
	if i < 0: return 0.0
	var regular := 0
	for x in ROD_ORDER:
		if not RODS[x].has("reel"): regular += 1
	return clampf(float(i) / float(regular - 1), 0.0, 1.0)

## Mini-game difficulty for a fish tier (0 common .. 4 rarest), the rod's reel power (0..1)
## and the device. Rarer fish: smaller zone, faster fish, slower reel. Better rod: bigger zone,
## faster reel, less slipping. Desktop (keyboard + mouse) gets a slightly calmer setup than phones.
## Tuning history (reaction-time bot, starter rod vs common fish on PC): 0.5.1 ~1% (owner: "really
## hard"), 0.5.2 ~100% (owner: "really easy"), 0.5.3 ~52% - a sharp player wins most common fish,
## rare fish need a better rod, and even the best rod can lose to the rarest fish (~60%).
## rounds: how many rounds the player has played (VF.reel_rounds): see ROOKIE_ROUNDS.
## streak: rounds lost in a row (VF.reel_lose_streak): after two, the next round is eased, see STREAK_EASE.
static func minigame_params(tier: int, power: float, desktop := false, rounds := ROOKIE_ROUNDS, streak := 0) -> Dictionary:
	var t := clampi(tier, 0, 4)
	if rounds < ROOKIE_ROUNDS: t = mini(t, maxi(rounds, 0))      # a rare fish doesn't get to be hard this early
	var pw := clampf(power, 0.0, 1.0)
	var p := {
		"zone_h": 0.34 - 0.03 * t + 0.09 * pw,
		"fish_speed": 0.32 + 0.09 * t,
		"fill_rate": (0.42 - 0.03 * t) * (1.0 + 0.4 * pw),
		"drain_rate": 0.24 * (1.0 - 0.3 * pw),
		"time_limit": MINIGAME_TIME + 0.25 * t,
		"lift": 3.4, "sink": 2.8, "max_v": 1.7,
	}
	if desktop:
		p.zone_h += 0.04
		p.fish_speed *= 0.9
		p.fill_rate *= 1.08
		p.drain_rate *= 0.9
		p.time_limit += 1.0
		p.lift = 3.0
		p.sink = 2.4
		p.max_v = 1.45
	else:
		p.zone_h += 0.035
		p.fish_speed *= 0.92
		p.fill_rate *= 1.06
		p.drain_rate *= 0.92
		p.time_limit += 0.8
		p.lift = 3.15
		p.sink = 2.55
		p.max_v = 1.52
	if rounds < ROOKIE_ROUNDS:
		var e: float = ROOKIE_EASE[maxi(rounds, 0)]
		p.zone_h = lerpf(p.zone_h, ROOKIE_ZONE, e)
		p.fish_speed *= 1.0 - 0.35 * e
		p.fill_rate *= 1.0 - 0.3 * e       # (a slower ring: the round lasts long enough for the fish to pull a gag)
		p.drain_rate = lerpf(p.drain_rate, 0.02, e)
		p.time_limit += 10.0 * e
	var es: float = STREAK_EASE[clampi(streak, 0, STREAK_EASE.size() - 1)]
	if es > 0.0 and rounds >= ROOKIE_ROUNDS:           # (a beginner's first rounds are an easing already: they don't stack)
		p.zone_h = lerpf(p.zone_h, ROOKIE_ZONE, es)
		p.fish_speed *= 1.0 - 0.35 * es
		p.drain_rate = lerpf(p.drain_rate, 0.02, es)
		p.time_limit += 10.0 * es                      # (the ring fills at the normal pace: a lost streak shouldn't also drag the rounds)
	return p

const MINIGAME_TIME := 7.0        # seconds before the fish wriggles free (rarer fish: up to +1s)
## Players who keep losing (DERIVED, not in the bot): after two lost rounds in a row the next one is eased like a
## beginner's, by STREAK_EASE[lost in a row] (1 = a beginner's very first round), and a win puts it back to normal.
## Good players rarely lose twice in a row, so for them nothing changes (measured: tools/reel_sim.gd --table=streak).
const STREAK_EASE := [0.0, 0.0, 0.08, 0.12, 0.16]

## The Fishing Derby (1.1, DERIVED: not in the bot; vf_derby.gd, supabase/schema.sql): a run lasts DERBY_SECS; round i
## is a tier derby_tier(i) fish at the same difficulty for everyone (a middling rod, no beginner or streak easing).
const DERBY_SECS := 180.0
## after a week: [up to this rank, Event Stars, hat]
const DERBY_PRIZES := [[1, 150, "derby_cup"], [3, 100, "derby_cup"], [10, 50, ""], [1000000, 15, ""]]

## Today's Five (DERIVED, vf_five.gd): five rounds a day at the Derby's one fair difficulty, one fish of each tier, picked from every
## biome by the UTC date: the same five for everyone. Day 1 was 2026-12-06.
const FIVE_ZERO := 20792                 # (that day's number since 1970, minus one)
const FIVE_PAY := [0.0, 1.5, 2.5]        # what each pays, in casts: got away, caught, perfect
const FIVE_GIFTS := {3: 10, 7: 25, 14: 40, 30: 75}      # Pearls after this many days played (not in a row), then FIVE_MORE every 30
const FIVE_MORE := 50

static func five_day(unix: float) -> int:
	return int(unix / 86400.0) - FIVE_ZERO

static func five_fish(day: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = day * 7919 + 5
	var out := []
	for tier in 5:
		var f := ""
		while f == "" or f in out: f = BIOMES[BIOME_ORDER[rng.randi() % BIOME_ORDER.size()]].fish[tier]
		out.append(f)
	return out

static func five_gift(days: int) -> int:
	return int(FIVE_GIFTS.get(days, FIVE_MORE if days > 30 and days % 30 == 0 else 0))

## the next gift after this many days: [days, Pearls]
static func five_next(days: int) -> Array:
	var d := days + 1
	while five_gift(d) == 0: d += 1
	return [d, five_gift(d)]

static func derby_tier(round_i: int) -> int:
	return mini(4, maxi(0, round_i) / 2)

static func derby_params(tier: int, desktop: bool) -> Dictionary:
	return minigame_params(tier, 0.5, desktop, ROOKIE_ROUNDS, 0)

## a won round: 10 + 5 x tier, +10 when perfect, x1 .. x2 for 1 .. 5+ wins in a row
static func derby_points(tier: int, perfect: bool, combo: int) -> int:
	return int(round((10 + 5 * clampi(tier, 0, 4) + (10 if perfect else 0)) * (1.0 + 0.25 * clampi(combo - 1, 0, 4))))

## -> [Event Stars, hat] for this final rank of a week (rank 0: nothing)
static func derby_prize(rank: int) -> Array:
	if rank <= 0: return [0, ""]
	for p in DERBY_PRIZES:
		if rank <= int(p[0]): return [int(p[1]), String(p[2])]
	return [0, ""]
## New players (not in the bot, DERIVED): the first ROOKIE_ROUNDS rounds someone plays are easier, by ROOKIE_EASE
## (1 = fully). The first is close to impossible to lose, even without touching anything (measured: tools/reel_sim.gd).
const ROOKIE_ROUNDS := 3
const ROOKIE_EASE := [1.0, 0.6, 0.3]
const ROOKIE_ZONE := 0.62

const FISH := {
	"Raw Fish":         {"price": 1,        "xp": 1},
	"Raw Salmon":       {"price": 3,        "xp": 2},
	"Cod":              {"price": 10,       "xp": 5},
	"Tropical Fish":    {"price": 50,       "xp": 10},
	"Pufferfish":       {"price": 150,      "xp": 25},
	"Fiery Pufferfish": {"price": 250,      "xp": 50},
	"Hot Cod":          {"price": 500,      "xp": 100},
	"Squid":            {"price": 1200,     "xp": 175},
	"Turtle":           {"price": 4000,     "xp": 400},
	"Dolphin":          {"price": 20000,    "xp": 800},
	"Guardian":         {"price": 29000,    "xp": 1100},
	"Emerald Squid":    {"price": 42000,    "xp": 1900},
	"Rainbow Fish":     {"price": 125000,   "xp": 4800},
	"Space Fish":       {"price": 200000,   "xp": 8000},
	"Galactic Crab":    {"price": 600000,   "xp": 15000},
	"Shark":            {"price": 2000000,  "xp": 35000},
	"Alien Fish":       {"price": 5000000,  "xp": 65000},
	"Artifact Fish":    {"price": 8000000,  "xp": 120000},
	"Dark Puffer":      {"price": 23000000, "xp": 270000},
	"Dark Tuna":        {"price": 40000000, "xp": 420000},
}

const FISH_ORDER := ["Raw Fish", "Raw Salmon", "Cod", "Tropical Fish", "Pufferfish",
	"Fiery Pufferfish", "Hot Cod", "Squid", "Turtle", "Dolphin", "Guardian",
	"Emerald Squid", "Rainbow Fish", "Space Fish", "Galactic Crab", "Shark",
	"Alien Fish", "Artifact Fish", "Dark Puffer", "Dark Tuna"]

# ---- how big they are (not in the bot, all DERIVED): one fish of every cast of yours is measured (VF._measure)
## cm from a small one to a big one. Past the big end is a giant, short of the small end a tiny one.
const FISH_CM := {
	"Raw Fish": [12, 30], "Raw Salmon": [45, 95], "Cod": [40, 110], "Tropical Fish": [6, 22], "Pufferfish": [15, 55],
	"Fiery Pufferfish": [18, 60], "Hot Cod": [45, 120], "Squid": [30, 140], "Turtle": [50, 130], "Dolphin": [170, 320],
	"Guardian": [140, 300], "Emerald Squid": [60, 210], "Rainbow Fish": [25, 85], "Space Fish": [35, 150], "Galactic Crab": [40, 190],
	"Shark": [240, 580], "Alien Fish": [60, 260], "Artifact Fish": [80, 340], "Dark Puffer": [70, 290], "Dark Tuna": [190, 480],
}
const GIANT_CHANCE := 1.0 / 45.0  # a cast. Doubled while that fish is biting best (FISH_LIKES), and for a bullseye
const GIANT_MAX := 1.6            # up to this many times the big end
const GIANT_PAY := 3.0            # casts' worth, like a find
const GIANT_FIRST := 12           # your first one comes by this cast at the latest, so you know they're out there
const TINY_CHANCE := 1.0 / 60.0
const SILVER_AT := 0.75           # medals: bronze for one measured, silver from here (small end 0, big end 1), gold for a giant
const MEDALS := ["", "Bronze", "Silver", "Gold"]
const SIZE_LIKE := [[4, "a coin"], [9, "a teabag"], [14, "a sock"], [20, "a banana"], [30, "a shoe"], [42, "a cat"], [58, "a wide cat"], [75, "a guitar"],
	[100, "a bathtub, across"], [130, "a goat"], [170, "a bicycle"], [210, "a door"], [260, "a horse"], [330, "a piano"], [420, "a small car"], [560, "a big car"], [760, "a bus stop"],
	[1000, "a bus"]]
## the captain on each of them (its page in the Fish Book)
const FISH_NOTES := {
	"Raw Fish": "It's called that because nobody cooked it.", "Raw Salmon": "Swims up rivers for fun. Can't explain why.",
	"Cod": "Has never once been surprised.", "Tropical Fish": "On holiday. Permanently.",
	"Pufferfish": "Don't argue with it. It gets bigger.", "Fiery Pufferfish": "Same as the other one, with opinions.",
	"Hot Cod": "Comes out of the water already done.", "Squid": "Ten arms and still can't open a jar.",
	"Turtle": "Was here before the river. Isn't in a hurry.", "Dolphin": "Laughs at your jokes. Laughs at you, too.",
	"Guardian": "Guards something. Won't say what.", "Emerald Squid": "Would like you to know it's the expensive one.",
	"Rainbow Fish": "Knows exactly how good it looks.", "Space Fish": "Nobody told it there's no water up there.",
	"Galactic Crab": "Walks sideways across the galaxy.", "Shark": "Just wants a hug. Don't.",
	"Alien Fish": "Took one look at us and wrote something down.", "Artifact Fish": "Older than the sea. Smells like it.",
	"Dark Puffer": "You can't see it. It's fine with that.", "Dark Tuna": "The one that got away got away from this.",
}

## what a fish that long is as long as
static func size_like(cm: int) -> String:
	for row in SIZE_LIKE:
		if cm <= int(row[0]): return String(row[1])
	return "a bus, and then some"

## 0 none, 1 bronze, 2 silver, 3 gold: what your longest one of these is worth
static func size_medal(f: String, cm: int) -> int:
	if cm <= 0 or not FISH_CM.has(f): return 0
	var r: Array = FISH_CM[f]
	if cm > int(r[1]): return 3
	return 2 if cm >= lerpf(r[0], r[1], SILVER_AT) else 1

## "1.24 m", "38 cm"
static func cm_text(cm: int) -> String:
	return "%.2f m" % (cm / 100.0) if cm >= 100 else "%d cm" % cm

# ---- the world (vf_world.gd): weather, what each fish likes, and hot spots on the water
## A spell of weather and what it does while it lasts. More fish and more chests are for your own casts (auto-fish too);
## rarer fish, and what each fish likes (FISH_LIKES), hold for the crews' catch as well.
const WEATHER := {
	"clear":   {"name": "Clear", "icon": "", "tip": ""},
	"rain":    {"name": "Rain", "icon": "drop", "fish": 1.15, "tip": "+15% fish"},
	"storm":   {"name": "Storm", "icon": "lightning", "quality": 1.25, "tip": "rare fish bite more"},
	"fog":     {"name": "Fog", "icon": "drop", "chest": 1.5, "tip": "+50% chests"},
	"ash":     {"name": "Ash fall", "icon": "fire", "quality": 1.25, "tip": "rare fish bite more"},
	"meteors": {"name": "Meteor shower", "icon": "shooting-star", "chest": 1.5, "tip": "+50% chests"},
	"aurora":  {"name": "Aurora", "icon": "sparkle", "xp": 1.25, "tip": "+25% XP"},
	"bloom":   {"name": "Glow bloom", "icon": "sparkle", "fish": 1.15, "tip": "+15% fish"},
}
## what the sky can do in each biome
const BIOME_WEATHER := {"River": ["rain", "fog", "storm"], "Volcanic": ["ash", "storm"], "Ocean": ["rain", "storm", "fog"],
	"Sky": ["rain", "aurora", "storm"], "Space": ["meteors", "aurora"], "Alien": ["aurora", "rain", "fog"], "Abyss": ["bloom", "fog"]}
const WEATHER_CLEAR := [110.0, 200.0]     # seconds of clear sky between spells
const WEATHER_SPELL := [70.0, 120.0]      # ... and how long a spell lasts
## When each fish bites best: a time of day (night, dusk = dawn and dusk) or a kind of weather. While one of them is on, the fish
## is LIKE_BOOST times as likely (taken from the biome's commonest fish, so it only matters where the fish isn't the commonest).
const FISH_LIKES := {
	"Raw Salmon": ["rain", "meteors"], "Cod": ["fog", "ash"], "Tropical Fish": ["dusk"], "Pufferfish": ["night", "storm"],
	"Fiery Pufferfish": ["ash", "night"], "Hot Cod": ["storm", "dusk"], "Squid": ["night", "fog"], "Turtle": ["rain", "dusk"],
	"Dolphin": ["dusk", "storm"], "Guardian": ["storm", "night"], "Emerald Squid": ["aurora", "night"], "Rainbow Fish": ["rain", "aurora"],
	"Space Fish": ["meteors", "night"], "Galactic Crab": ["aurora"], "Shark": ["night", "fog"], "Alien Fish": ["aurora", "dusk"],
	"Artifact Fish": ["fog"], "Dark Puffer": ["bloom"], "Dark Tuna": ["bloom"],
}
const LIKE_BOOST := 1.5
const LIKE_WORDS := {"night": "at night", "dusk": "at dawn and dusk", "rain": "in the rain", "storm": "in a storm", "fog": "in fog",
	"ash": "when ash falls", "meteors": "in a meteor shower", "aurora": "under an aurora", "bloom": "in a glow bloom"}
## Hot spots: cast into one. edge = anywhere inside it, bull = near the middle (SPOT_BULL of its radius).
## school: more fish, twice. shadow: rarer fish. gold: coins (casts' worth, like a find) and a better chance of a chest.
const SPOTS := {
	"school": {"name": "School of fish", "weight": 55, "hits": 2, "edge": {"fish": 0.5}, "bull": {"fish": 1.0}},
	"shadow": {"name": "Big shadow", "weight": 30, "hits": 1, "edge": {"quality": 2.0}, "bull": {"quality": 3.0}},
	"gold":   {"name": "Something shiny", "weight": 15, "hits": 1, "edge": {"chest": 3.0, "coins": 2.0}, "bull": {"chest": 6.0, "coins": 4.0}},
}
const SPOT_ORDER := ["school", "shadow", "gold"]
const SPOT_R := 96.0            # scene px
const SPOT_BULL := 0.36
const SPOT_EVERY := [22.0, 40.0]   # seconds from one going to the next turning up
const SPOT_LIFE := 34.0
const SPOT_LEVEL := 2           # (not in the very first minutes)
const WISH_FISH := 1.0          # a wish on a falling star: +100% fish on your next cast
## Bullseyes in a row: every one after the first adds STREAK_STEP to what a hot spot gives (fish, rarer fish, coins; not its
## chests), up to STREAK_MAX steps. A hit that isn't a bullseye starts the count again.
const STREAK_STEP := 0.1
const STREAK_MAX := 5

static func streak_mult(n: int) -> float:
	return 1.0 + STREAK_STEP * clampi(n - 1, 0, STREAK_MAX)

## The merchant's order of the day: so many of one fish, caught while it's biting best (one of its FISH_LIKES that can come
## true in the biome the order was made in). Filled: ORDER_PAY casts' worth of money, like a find, and ORDER_STARS Event Stars.
const ORDER_LEVEL := 5
const ORDER_CASTS := 12.0       # the goal is about what this many casts bring while the fish is biting best
const ORDER_PAY := 12.0
const ORDER_STARS := 3
const DAY_BIOMES := ["River", "Volcanic", "Ocean", "Sky", "Alien"]      # the biomes with a sun (vf_stage.DAYLIGHT): night and dusk come there

## "5 Pufferfish, caught at night"
static func order_words(fish: String, cond: String, goal: int) -> String:
	var when := "at dawn or dusk" if cond == "dusk" else String(LIKE_WORDS.get(cond, cond))
	return "%s %s, caught %s" % [_commas(goal), fish, when]

## "at night, in a storm": when a fish bites best ("" if it doesn't care)
static func likes_text(f: String) -> String:
	var out := PackedStringArray()
	for c in FISH_LIKES.get(f, []):
		out.append(String(LIKE_WORDS.get(c, c)))
	return ", ".join(out)

## Exotic fish are currencies, not sellable fish.
const EXOTICS := {
	"gold":    {"name": "Gold Fish",    "level": 10,  "color": Color("#f5c542")},
	"emerald": {"name": "Emerald Fish", "level": 10,  "color": Color("#2ecc71")},
	"lava":    {"name": "Lava Fish",    "level": 50,  "color": Color("#ff5a1f")},
	"diamond": {"name": "Diamond Fish", "level": 100, "color": Color("#7fe7ff")},
	"azure":   {"name": "Azure Fish",   "level": 0,   "color": Color("#3a7bff")},
}

## Rod quality tables: probability per biome fish (low -> high tier), from
## the wiki Rod page. Rods without a measured table in a biome fall back to
## the closest cheaper measured rod in that biome (see VFGame._rod_table).
const RODS := {
	"Plastic Rod":         {"cost": 0,                 "level": 0,    "min": 4,  "max": 10, "tc": 0.05,  "tq": 0.0,  "biomes": ["River"],
							"tables": {"River": [84, 13.5, 2.5, 0, 0]}, "desc": "Basic starter rod."},
	"Improved Rod":        {"cost": 500,               "level": 0,    "min": 5,  "max": 10, "tc": 0.05,  "tq": 0.0,  "biomes": ["River"],
							"tables": {"River": [56, 30, 14, 0, 0]}, "desc": "Attracts slightly better fish."},
	"Steel Rod":           {"cost": 8000,              "level": 0,    "min": 5,  "max": 8,  "tc": 0.05,  "tq": 0.0,  "biomes": ["River"],
							"tables": {"River": [20, 35, 45, 0, 0]}, "desc": "Allows you to catch better fish, but slightly less of them."},
	"Fiberglass Rod":      {"cost": 50000,             "level": 0,    "min": 7,  "max": 10, "tc": 0.05,  "tq": 0.0,  "biomes": ["River"],
							"tables": {"River": [15, 30, 50, 5, 0]}, "desc": "Catches large amounts of quality fish."},
	"Heavy Rod":           {"cost": 100000,            "level": 0,    "min": 6,  "max": 9,  "tc": 0.085, "tq": 0.05, "biomes": ["River"],
							"tables": {"River": [15, 30, 45, 10, 0]}, "desc": "Doesn't catch as many fish, but gets you far more treasure."},
	"Alloy Rod":           {"cost": 250000,            "level": 0,    "min": 4,  "max": 13, "tc": 0.05,  "tq": 0.0,  "biomes": ["River"],
							"tables": {"River": [15, 30, 42, 10, 3]}, "desc": "Catch rare fish at an inconsistent rate."},
	"Lava Rod":            {"cost": 1000000,           "level": 0,    "min": 7,  "max": 11, "tc": 0.05,  "tq": 0.0,  "biomes": ["River", "Volcanic", "Ocean"],
							"tables": {"Volcanic": [15, 25, 37, 19, 4]}, "desc": "Catches many rare fish consistently."},
	"Magma Rod":           {"cost": 10000000,          "level": 0,    "min": 10, "max": 13, "tc": 0.05,  "tq": 0.0,  "biomes": ["River", "Volcanic", "Ocean"],
							"tables": {"Volcanic": [10, 20, 35, 27, 8], "Ocean": [35, 54, 9, 2, 0]}, "desc": "Empowered lava rod to catch even more fish."},
	"Oceanium Rod":        {"cost": 75000000,          "level": 100,  "min": 11, "max": 14, "tc": 0.05,  "tq": 0.0,  "biomes": ["River", "Ocean"],
							"tables": {"Ocean": [35, 40, 18, 7, 0.1]}, "desc": "Made of rare ocean materials."},
	"Golden Rod":          {"cost": 120000000,         "level": 100,  "min": 4,  "max": 6,  "tc": 0.13,  "tq": 0.0,  "biomes": ["River", "Volcanic", "Ocean", "Sky"],
							"tables": {"Ocean": [45, 40, 10, 5, 0]}, "desc": "Made of pure gold. Catch treasure like you never thought possible."},
	"Superium Rod":        {"cost": 250000000,         "level": 100,  "min": 8,  "max": 18, "tc": 0.055, "tq": 0.0,  "biomes": ["River", "Volcanic", "Ocean", "Sky"],
							"tables": {"Ocean": [3, 30, 40, 25, 2]}, "desc": "Ultra light strong design for incredible fish catching abilities."},
	"Infinity Rod":        {"cost": 1000000000,        "level": 100,  "min": 15, "max": 18, "tc": 0.06,  "tq": 0.0,  "biomes": ["River", "Volcanic", "Ocean", "Sky"],
							"tables": {"Ocean": [0, 15, 35, 45, 5], "Sky": [60, 24, 9.7, 5.5, 0.8]}, "desc": "From 6 stones..."},
	"Floating Rod":        {"cost": 50000000000,       "level": 250,  "min": 15, "max": 30, "tc": 0.065, "tq": 0.0,  "biomes": ["River", "Volcanic", "Ocean", "Sky", "Space"],
							"tables": {"Sky": [40, 40, 10, 8, 2]}, "desc": "Emits so much energy it appears to float."},
	"Sky Rod":             {"cost": 250000000000,      "level": 250,  "min": 30, "max": 34, "tc": 0.067, "tq": 0.0,  "biomes": ["River", "Volcanic", "Ocean", "Sky", "Space"],
							"tables": {"Sky": [20, 40, 26, 10, 4], "Space": [50, 33, 12.4, 4.4, 0.2]}, "desc": "The ultimate rod - made from elements found in the sky biome."},
	"Meteor Rod":          {"cost": 500000000000,      "level": 500,  "min": 20, "max": 24, "tc": 0.15,  "tq": 0.30, "biomes": ["Space", "Alien"],
							"tables": {"Space": [40, 32.3, 20, 7.5, 0.2], "Alien": [30, 40, 27.5, 2, 0.5]}, "desc": "Extremely dense rod capable of attracting much high quality treasure."},
	"Space Rod":           {"cost": 1000000000000,     "level": 500,  "min": 33, "max": 37, "tc": 0.068, "tq": 0.0,  "biomes": ["River", "Volcanic", "Ocean", "Sky", "Space", "Alien"],
							"tables": {"Space": [40, 25, 20, 14.5, 0.5], "Alien": [30, 40, 25, 4, 1]}, "desc": "SPAAAAAAAAAAAACE."},
	"Alien Rod":           {"cost": 5000000000000,     "level": 1000, "min": 37, "max": 42, "tc": 0.07,  "tq": 0.05, "biomes": ["River", "Volcanic", "Ocean", "Sky", "Space", "Alien", "Abyss"],
							"tables": {"Alien": [20, 30, 45, 7, 1.5], "Abyss": [64, 25, 10, 1, 0]}, "desc": "An extremely complex rod built with alien technology."},
	"Ultimate Depths Rod": {"cost": 50000000000000,    "level": 2500, "min": 40, "max": 47, "tc": 0.07,  "tq": 0.05, "biomes": ["River", "Volcanic", "Ocean", "Sky", "Space", "Alien", "Abyss"],
							"tables": {"Alien": [10, 35, 45, 8.1, 1.9], "Abyss": [42, 42, 15.7, 2, 0.01]}, "desc": "A rod capable of fishing in extreme depths."},
	"Abyssal Supermagnet": {"cost": 250000000000000,   "level": 2500, "min": 22, "max": 28, "tc": 0.05,  "tq": 0.50, "biomes": ["Abyss"],
							"tables": {"Abyss": [42, 42, 14, 2, 0.01]}, "desc": "A magnetic rod capable of attracting the highest quality treasure."},
	"Dark Rod":            {"cost": 1000000000000000,  "level": 2500, "min": 42, "max": 50, "tc": 0.07,  "tq": 0.10, "biomes": ["River", "Volcanic", "Ocean", "Sky", "Space", "Alien", "Abyss"],
							"tables": {"Alien": [15, 25, 46, 11, 3], "Abyss": [40, 40, 17, 2.7, 0.3]}, "desc": "The ultimate fishing rod."},
	# exclusive rods (1.0): never sold for money, kept through prestige. "exclusive" says where they come from,
	# "reel" is their Reel it in! power (regular rods get it from their place in ROD_ORDER)
	"Supporter Rod":       {"cost": 0,                 "level": 0,    "min": 7,  "max": 10, "tc": 0.065, "tq": 0.10,
							"exclusive": "pack", "reel": 1.0,
							"biomes": ["River", "Volcanic", "Ocean", "Sky", "Space", "Alien", "Abyss"],
							"biome_mult": {"River": 1.0, "Volcanic": 1.2, "Ocean": 1.4, "Sky": 2.0, "Space": 3.2, "Alien": 4.0, "Abyss": 4.6},
							"tables": {"River": [14, 32, 47, 6.3, 0.7], "Volcanic": [10, 24, 42, 20, 4], "Ocean": [30, 40, 23, 6.8, 0.2],
									   "Sky": [39.8, 39.8, 12.7, 6.7, 1], "Space": [40, 32.7, 20, 7.05, 0.25], "Alien": [30, 30, 36, 5, 1],
									   "Abyss": [60, 26.4, 12.303, 1.29, 0.007]},
							"desc": "Comes with every Supporter Pack. Scales with every biome."},
	"Starfall Rod":        {"cost": 0,                 "level": 0,    "min": 8,  "max": 11, "tc": 0.075, "tq": 0.20,
							"exclusive": "event", "reel": 0.9,
							"biomes": ["River", "Volcanic", "Ocean", "Sky", "Space", "Alien", "Abyss"],
							"biome_mult": {"River": 1.1, "Volcanic": 1.3, "Ocean": 1.55, "Sky": 2.2, "Space": 3.5, "Alien": 4.4, "Abyss": 5.0},
							"tables": {"River": [12, 30, 48, 8.6, 1.4], "Volcanic": [9, 22, 42, 22, 5], "Ocean": [27, 40, 24, 8.5, 0.5],
									   "Sky": [36, 39, 14, 9, 2], "Space": [37, 32, 21, 9.4, 0.6], "Alien": [27, 30, 37, 4.5, 1.5],
									   "Abyss": [56, 28, 14, 1.98, 0.02]},
							"desc": "Event Shop exclusive: forged from fallen stars. Scales with every biome."},
	"Pearl Rod":           {"cost": 0,                 "level": 0,    "min": 9,  "max": 12, "tc": 0.08,  "tq": 0.25,
							"exclusive": "pearl", "reel": 0.95,
							"biomes": ["River", "Volcanic", "Ocean", "Sky", "Space", "Alien", "Abyss"],
							"biome_mult": {"River": 1.15, "Volcanic": 1.4, "Ocean": 1.65, "Sky": 2.35, "Space": 3.7, "Alien": 4.6, "Abyss": 5.3},
							"tables": {"River": [11, 29, 49, 9.2, 1.8], "Volcanic": [8, 21, 42, 23, 6], "Ocean": [25, 40, 25, 9.3, 0.7],
									   "Sky": [34, 39, 15, 9.5, 2.5], "Space": [35, 32, 22, 10.2, 0.8], "Alien": [25, 30, 38, 5, 2],
									   "Abyss": [53, 29, 15.5, 2.47, 0.03]},
							"desc": "Pearl exclusive: lustrous and strong. Scales with every biome."},
	"Legend Rod":          {"cost": 0,                 "level": 0,    "min": 11, "max": 15, "tc": 0.09,  "tq": 0.35,
							"exclusive": "pack", "reel": 1.0,
							"biomes": ["River", "Volcanic", "Ocean", "Sky", "Space", "Alien", "Abyss"],
							"biome_mult": {"River": 1.3, "Volcanic": 1.6, "Ocean": 1.9, "Sky": 2.7, "Space": 4.2, "Alien": 5.2, "Abyss": 6.0},
							"tables": {"River": [9, 27, 50, 11, 3], "Volcanic": [6, 19, 42, 25, 8], "Ocean": [22, 40, 26, 11, 1],
									   "Sky": [30, 39, 17, 10.5, 3.5], "Space": [32, 32, 23, 11.8, 1.2], "Alien": [22, 30, 39, 6, 3],
									   "Abyss": [48, 31, 17.5, 3.45, 0.05]},
							"desc": "Legend Pack exclusive: the best rod in the game. Scales with every biome."},
}

const ROD_ORDER := ["Plastic Rod", "Improved Rod", "Steel Rod", "Fiberglass Rod", "Heavy Rod",
	"Alloy Rod", "Lava Rod", "Magma Rod", "Oceanium Rod", "Golden Rod", "Superium Rod",
	"Infinity Rod", "Floating Rod", "Sky Rod", "Meteor Rod", "Space Rod", "Alien Rod",
	"Ultimate Depths Rod", "Abyssal Supermagnet", "Dark Rod", "Supporter Rod", "Starfall Rod", "Pearl Rod", "Legend Rod"]

## Rods that are never sold for money (packs, pearls, events) and survive prestige.
static func is_exclusive_rod(r: String) -> bool:
	return RODS.has(r) and RODS[r].has("exclusive")

## Every boat: -0.25s cooldown and +1 fish per cast (wiki Boat page).
const BOATS := {
	"Rowboat":          {"level": 1,    "cost": 5000},
	"Fishing Boat":     {"level": 1,    "cost": 25000},
	"Speedboat":        {"level": 1,    "cost": 100000},
	"Pontoon":          {"level": 1,    "cost": 250000},
	"Sailboat":         {"level": 1,    "cost": 1000000},
	"Yacht":            {"level": 1,    "cost": 20000000},
	"Luxury Yacht":     {"level": 50,   "cost": 100000000},
	"Cruise Ship":      {"level": 100,  "cost": 500000000},
	"Gold Boat":        {"level": 250,  "cost": 2500000000},
	"Sky Cruiser":      {"level": 250,  "cost": 10000000000},
	"Satellite":        {"level": 500,  "cost": 50000000000},
	"Space Shuttle":    {"level": 500,  "cost": 250000000000},
	"Cruiser":          {"level": 500,  "cost": 1000000000000},
	"Alien Raft":       {"level": 1000, "cost": 2500000000000},
	"Alien Submarine":  {"level": 1000, "cost": 5000000000000},
	"Dark Explorer":    {"level": 2500, "cost": 50000000000000},
	"Abyssal Surveyor": {"level": 2500, "cost": 500000000000000},
}

const BOAT_ORDER := ["Rowboat", "Fishing Boat", "Speedboat", "Pontoon", "Sailboat", "Yacht",
	"Luxury Yacht", "Cruise Ship", "Gold Boat", "Sky Cruiser", "Satellite", "Space Shuttle",
	"Cruiser", "Alien Raft", "Alien Submarine", "Dark Explorer", "Abyssal Surveyor"]

## Bait effects are fractions (0.2 = +20%). "fish" is flat extra fish per cast.
const BAITS := {
	"Worms":           {"cost": 4,   "level": 1,   "fish": 2, "xp": -0.10,
						"desc": "Increases amount of fish caught."},
	"Leeches":         {"cost": 25,  "level": 10,  "fish": 3, "catch": 0.20, "quality": 0.20, "xp": -0.20,
						"desc": "Increases amount of fish caught and slightly improves the quality of fish caught."},
	"Magnet":          {"cost": 25,  "level": 20,  "catch": -0.10, "quality": -0.10, "tc": 0.50, "xp": 0.20,
						"desc": "Causes fewer fish to bite but significantly increases your chances of finding treasure."},
	"Wise Bait":       {"cost": 35,  "level": 30,  "xp": 1.50,
						"desc": "Increases XP per fish catch."},
	"Fish":            {"cost": 70,  "level": 40,  "fish": 1, "catch": 0.50, "quality": 1.00, "xp": -0.30,
						"desc": "Increases your fish catch and the quality of fish."},
	"Artifact Magnet": {"cost": 75,  "level": 60,  "catch": -0.30, "quality": -0.30, "tc": 0.40, "tq": 0.50, "xp": 0.30,
						"desc": "Fewer fish bite, but more and better treasure."},
	"Magic Bait":      {"cost": 250, "level": 80,  "fish": 2, "catch": 1.00, "quality": 0.50, "tc": 0.15, "tq": 0.15, "xp": -0.20,
						"desc": "Causes you to catch more, better quality fish and treasure."},
	"Support Bait":    {"cost": 500, "level": 150, "pet_chance": 0.40, "pet_eff": 0.35, "pet_xp": 0.35,
						"desc": "Helps you find pets. Increases effectiveness of pets."},
}

const BAIT_ORDER := ["Worms", "Leeches", "Magnet", "Wise Bait", "Fish", "Artifact Magnet", "Magic Bait", "Support Bait"]

## Chest tiers. "w" is the DERIVED base weight before treasure quality is
## applied; drop tables started as the encyclopedia percentages. 1.1: charms come more often from the better chests,
## and a charm drop is "charms" of one kind (min..max, times _charm_qty_mult) instead of one: maxing them all in a
## prestige's run is hard but doable (owner, 2026-11-12; measured: tools/pace_sim.gd -- --charms).
const CHESTS := [
	{"id": "common",    "name": "Common",    "mult": 1.0, "w": 55.0,
	 "drops": {"gold": 15, "emerald": 2, "lava": 1, "xpmoney": 82}},
	{"id": "uncommon",  "name": "Uncommon",  "mult": 1.0, "w": 27.0,
	 "drops": {"gold": 25, "emerald": 5, "lava": 1.9, "diamond": 1, "xpmoney": 67.1}},
	{"id": "rare",      "name": "Rare",      "mult": 1.4, "w": 12.0, "charms": [1, 3],
	 "drops": {"gold": 38, "emerald": 15, "lava": 6.5, "diamond": 6, "charm": 6, "xpmoney": 28.5}},
	{"id": "epic",      "name": "Epic",      "mult": 1.7, "w": 4.5, "charms": [3, 6],
	 "drops": {"gold": 17.5, "emerald": 17.5, "lava": 10, "diamond": 15, "charm": 40}},
	{"id": "legendary", "name": "Legendary", "mult": 2.2, "w": 1.3, "charms": [6, 12],
	 "drops": {"gold": 10, "emerald": 5, "lava": 10, "diamond": 20, "charm": 55}},
	{"id": "artifact",  "name": "Artifact",  "mult": 3.0, "w": 0.2, "charms": [15, 30],
	 "drops": {"gold": 3, "emerald": 3, "lava": 3, "diamond": 6, "charm": 85}},
]

const CHARMS := {
	"marketing":  {"name": "Marketing Charm",  "desc": "+5% Sell Price (compounding to T50)"},
	"endurance":  {"name": "Endurance Charm",  "desc": "+2.5% Fish Catch"},
	"haste":      {"name": "Haste Charm",      "desc": "-0.05s Fishing Cooldown"},
	"quantity":   {"name": "Quantity Charm",   "desc": "+5% Extra Chest Items"},
	"worker":     {"name": "Worker Charm",     "desc": "+3% Worker Fish"},
	"treasure":   {"name": "Treasure Charm",   "desc": "+2.5% Treasure Chance"},
	"quality":    {"name": "Quality Charm",    "desc": "+2.5% Treasure Quality"},
	"experience": {"name": "Experience Charm", "desc": "+5% XP"},
}

const CHARM_ORDER := ["marketing", "endurance", "haste", "quantity", "worker", "treasure", "quality", "experience"]

## Pet buffs in percent: value = a + b * level (wiki Pet "General Formula").
const PETS := {
	"Puffer":    {"desc": "Boosts Fish Catch.", "buffs": {"catch": [10.0, 0.75]}},
	"Zebrafish": {"desc": "Boosts Fish Quality and slightly boosts Fish Catch.",
				  "buffs": {"catch": [2.5, 0.1875], "quality": [10.0, 0.75]}},
	"Dolphin":   {"desc": "Boosts XP and Treasure Chance.", "buffs": {"xp": [7.5, 0.5625], "tc": [7.5, 0.5625]}},
	"Axolotl":   {"desc": "Boosts Treasure Quality and slightly boosts Treasure Chance.",
				  "buffs": {"tc": [2.5, 0.1875], "tq": [10.0, 0.75]}},
	"Tuna":      {"desc": "Slightly boosts every stat.",
				  "buffs": {"catch": [3.0, 0.225], "quality": [3.0, 0.225], "xp": [3.0, 0.225], "tc": [3.0, 0.225], "tq": [3.0, 0.225]}},
}

const PET_ORDER := ["Puffer", "Zebrafish", "Dolphin", "Axolotl", "Tuna"]

## Pet XP needed to go from level i+1 to i+2 (wiki Pet appendix; sums to
## 9,774,225 at Lv100 and 44,574,225 at Lv125).
const PET_XP := [50, 75, 100, 150, 200, 250, 300, 350, 400, 450, 500, 575, 650, 725, 800, 900, 1000,
	1100, 1200, 1300, 1400, 1500, 1600, 1750, 1900, 2050, 2200, 2350, 2500, 2600, 2800, 3000, 3250,
	3500, 3750, 4000, 4250, 4500, 4750, 5000, 5500, 6000, 6500, 7000, 8000, 9000, 10000, 12000, 14000,
	16000, 18000, 20000, 22000, 24000, 26000, 28000, 30000, 32500, 35000, 40000, 45000, 50000, 55000,
	60000, 65000, 70000, 75000, 80000, 85000, 90000, 95000, 100000, 105000, 110000, 120000, 130000,
	140000, 150000, 160000, 170000, 185000, 200000, 220000, 240000, 260000, 280000, 300000, 320000,
	340000, 360000, 380000, 400000, 430000, 465000, 500000, 550000, 600000, 650000, 700000, 750000,
	800000, 850000, 900000, 950000, 1000000, 1050000, 1100000, 1150000, 1200000, 1250000, 1300000,
	1350000, 1400000, 1450000, 1500000, 1550000, 1600000, 1650000, 1700000, 1800000, 1900000,
	2000000, 2100000, 2500000]

## Shop upgrades (/shop upgrades). "total" = cost to max (wiki Upgrade page).
## Per-level prices are DERIVED: a x1.45 geometric curve summing to "total".
const UPGRADES := {
	"better_fish":         {"name": "Better Fish",         "max": 21, "total": 14902000,  "desc": "+5% Fish Quality"},
	"salesman":            {"name": "Salesman",            "max": 20, "total": 34058000,  "desc": "+5% Sell Price"},
	"bait_efficiency":     {"name": "Bait Efficiency",     "max": 9,  "total": 220500,    "desc": "-5% chance to consume bait"},
	"more_chests":         {"name": "More Chests",         "max": 11, "total": 6087000,   "desc": "+5% Treasure Chance"},
	"worker_motivation":   {"name": "Worker Motivation",   "max": 12, "total": 777310000, "desc": "+10% Worker Fish Catch"},
	"artifact_specialist": {"name": "Artifact Specialist", "max": 7,  "total": 521500,    "desc": "+0.1 Treasure rewards (not charms)"},
	"experienced":         {"name": "Experienced",         "max": 5,  "total": 555550000, "desc": "+10% XP Gain"},
	"better_chests":       {"name": "Better Chests",       "max": 5,  "total": 131100000, "desc": "+10% Treasure Quality"},
	"better_dailies":      {"name": "Better Dailies",      "max": 10, "total": 2990000,   "desc": "+10% Daily reward items"},
}
const UPGRADE_ORDER := ["better_fish", "salesman", "bait_efficiency", "more_chests", "worker_motivation",
	"artifact_specialist", "experienced", "better_chests", "better_dailies"]

## Special upgrades (/shop special), paid in exotic fish.
const SPECIALS := {
	"fish_ovens":         {"name": "Fish Ovens",         "cur": "lava",    "max": 20, "total": 3360, "level": 50,  "desc": "+5% Sell Price"},
	"bait_lover":         {"name": "Bait Lover",         "cur": "diamond", "max": 4,  "total": 385,  "level": 100, "desc": "+15% Bait effectiveness"},
	"aquatic_expert":     {"name": "Aquatic Expert",     "cur": "diamond", "max": 4,  "total": 385,  "level": 100, "desc": "+5% Fish Catch"},
	"worker_extender":    {"name": "Worker Extender",    "cur": "diamond", "max": 4,  "total": 385,  "level": 100, "desc": "+10% Worker duration"},
	"ultimate_salesman":  {"name": "Ultimate Salesman",  "cur": "diamond", "max": 4,  "total": 385,  "level": 100, "desc": "+15% Sell Price"},
	"highly_experienced": {"name": "Highly Experienced", "cur": "diamond", "max": 4,  "total": 385,  "level": 100, "desc": "+15% XP Gain"},
	"boost_booster":      {"name": "Boost Booster",      "cur": "diamond", "max": 4,  "total": 385,  "level": 100, "desc": "Stronger Fish/Treasure boosts, faster workers"},
	"statistician":       {"name": "Statistician",       "cur": "gold",    "max": 10, "total": 4000, "level": 250, "desc": "+2% to all multipliers"},
	"duplicator":         {"name": "Duplicator",         "cur": "emerald", "max": 10, "total": 4400, "level": 500, "desc": "+2% chance to duplicate a trip's fish"},
	"charmer":            {"name": "Charmer",            "cur": "lava",    "max": 10, "total": 3200, "level": 500, "desc": "+2.5% Charms found"},
}
const SPECIAL_ORDER := ["fish_ovens", "bait_lover", "aquatic_expert", "worker_extender", "ultimate_salesman",
	"highly_experienced", "boost_booster", "statistician", "duplicator", "charmer"]

## League upgrades (/shop league), paid in Hooks. Never reset.
## Price lists are DERIVED to match the stated totals (1050 / 1185).
const LEAGUE := {
	"super_crates":   {"name": "Super Crates",   "costs": [50, 100, 200, 300, 400], "desc": "Unlocks Super Crates (1/4000 x TQ x level)"},
	"bait_helper":    {"name": "Bait Helper",    "costs": [50, 100, 200, 300, 400], "desc": "+10% Bait effectiveness"},
	"fishing_frenzy": {"name": "Fishing Frenzy", "costs": [50, 100, 200, 300, 400], "desc": "+10% Worker speed, stronger boosts"},
	"duplicator2":    {"name": "Duplicator 2.0", "costs": [75, 80, 90, 100, 110, 120, 130, 140, 160, 180], "desc": "+3% Duplication chance"},
	"pet_helper":     {"name": "Pet Helper",     "costs": [50, 100, 200, 300, 400], "desc": "+5 max Pet level"},
	"worker_crates":  {"name": "Worker Crates",  "costs": [50, 100, 200, 300, 400], "desc": "Workers can find chests"},
}
const LEAGUE_ORDER := ["super_crates", "bait_helper", "fishing_frenzy", "duplicator2", "pet_helper", "worker_crates"]

## Prestige perks: 1 Azure Fish each; cap per perk = 1 + floor(P/5).
const PRESTIGE_PERKS := {
	"international_ties": {"name": "International Ties", "short": "IT", "unlock": 1, "desc": "+10% to all multipliers"},
	"business_education": {"name": "Business Education", "short": "BE", "unlock": 1, "desc": "+40% Sell Price"},
	"fish_whisperer":     {"name": "Fish Whisperer",     "short": "FW", "unlock": 1, "desc": "+25% Fish Catch"},
	"ancient_one":        {"name": "Ancient One",        "short": "AO", "unlock": 1, "desc": "+35% XP Gain"},
	"virtual_fisher":     {"name": "Virtual Fisher",     "short": "VF", "unlock": 5, "desc": "+40% Fish Quality, +20% Sell Price, +20% XP"},
}
const PERK_ORDER := ["international_ties", "business_education", "fish_whisperer", "ancient_one", "virtual_fisher"]

## Shop boosts (/shop boosts), unlocked at level 10.
const BOOSTS := {
	"fish5m":      {"name": "Fish Boost",     "kind": "fish",     "cur": "gold",    "cost": 6, "secs": 300},
	"fish20m":     {"name": "Fish Boost",     "kind": "fish",     "cur": "emerald", "cost": 6, "secs": 1200},
	"treasure5m":  {"name": "Treasure Boost", "kind": "treasure", "cur": "gold",    "cost": 6, "secs": 300},
	"treasure20m": {"name": "Treasure Boost", "kind": "treasure", "cur": "emerald", "cost": 6, "secs": 1200},
	"auto10m":     {"name": "Worker",         "kind": "worker",   "cur": "gold",    "cost": 8, "secs": 600},
	"auto30m":     {"name": "Worker",         "kind": "worker",   "cur": "emerald", "cost": 8, "secs": 1800},
}
const BOOST_ORDER := ["fish20m", "treasure20m", "auto30m", "fish5m", "treasure5m", "auto10m"]

const WORKER_BASE_COOLDOWN := 20.0

## Daily quests (wiki Quest page). Normal quests pay money/XP; the special
## quest pays 10 Hooks.
const QUESTS := [
	{"id": "levelups", "name": "Daily Level-ups",       "stat": "levelups", "goals": [1, 2, 3]},
	{"id": "fishing",  "name": "Daily Fishing",         "stat": "fish",     "goals": [100, 500, 1000, 2500, 5000]},
	{"id": "chests",   "name": "Daily Artifact Hunter", "stat": "chests",   "goals": [5, 10, 25, 100]},
]
const SPECIAL_QUESTS := [
	{"id": "fisherman",  "name": "Fisherman",        "stat": "trips",    "goal": 1000},
	{"id": "charmer",    "name": "Charmer",          "stat": "charms",   "goal": 100},
	{"id": "exotic",     "name": "Exotic Fisherman", "stat": "chests",   "goal": 250},
	{"id": "booster",    "name": "Booster",          "stat": "boostmin", "goal": 360},
	{"id": "leveler",    "name": "Extreme Leveler",  "stat": "levelups", "goal": 20},
	{"id": "pet",        "name": "Pet Locator",      "stat": "pets",     "goal": 1},
]

## Prestige requirements, all DERIVED (the bot's P0 was level 250, 440 charms and $5B, days of play for a first goal).
## The first rebirth takes about 4 to 6 hours of normal play; the owner then asked for the second to take about 6 hours
## (it took 95), and each after it takes about 10% longer than the one before (tools/pace_sim.gd --table and --chain,
## 2026-11-03). The Azure Fish make you faster every time, and not evenly: a prestige with a big new perk (P3, P5, P10)
## asks for a bigger step, P4 (no new perk) for a small one. After the table: a little more every time, up to the
## 25,000 level cap at P160 (as the community buy-order chart notes). No rebirth needs charms.
const FIRST_REBIRTH_LEVEL := 60
const FIRST_REBIRTH_MONEY := 5_000_000
const REBIRTH_LEVELS := [FIRST_REBIRTH_LEVEL, 78, 94, 113, 115, 137, 152, 159, 174, 183, 226]
const REBIRTH_MONEY := [FIRST_REBIRTH_MONEY, 11_000_000, 24_000_000, 40_000_000, 50_000_000, 140_000_000, 250_000_000,
	440_000_000, 870_000_000, 1_100_000_000, 3_300_000_000]
const REBIRTH_CAP_AT := 160       # the prestige whose rebirth asks for the 25,000 cap
const REBIRTH_MONEY_GROWTH := 1.12

static func prestige_level_req(p: int) -> int:
	if p < REBIRTH_LEVELS.size(): return REBIRTH_LEVELS[maxi(p, 0)]
	var last: float = REBIRTH_LEVELS[-1]
	var k := float(p - REBIRTH_LEVELS.size() + 1) / float(REBIRTH_CAP_AT - REBIRTH_LEVELS.size() + 1)
	return mini(25000, int(round(last * pow(25000.0 / last, k))))

static func prestige_money_req(p: int) -> int:
	if p < REBIRTH_MONEY.size(): return REBIRTH_MONEY[maxi(p, 0)]
	return int(minf(1e18, float(REBIRTH_MONEY[-1]) * pow(REBIRTH_MONEY_GROWTH, p - REBIRTH_MONEY.size() + 1)))

## every charm maxed, as in Virtual Fisher on Discord (the owner, 2026-11-13: "ye", after measuring a charm hunter with
## Magnet baits and the chest upgrades: every charm in 5-6 h of a run, about when the level and money are there)
static func prestige_charm_req(p: int) -> int:
	return charm_total_cap(p)

## the top tier of every charm this prestige (1.1: 6, and one more every two prestiges, so a run's charms can be
## filled; it was 10 + p, 440 charms at P0 when a run got about 7 of them. The old tier 10 comes at P8 now)
static func charm_tier_cap(p: int) -> int:
	return 6 + maxi(p, 0) / 2

static func charm_total_cap(p: int) -> int:
	var t := charm_tier_cap(p)
	return 8 * t * (t + 1) / 2

## Community Prestige Shop buy-order chart (the image the player shared).
## Returns {"main": String, "max": String} for the prestige you just reached.
static func prestige_guide(p: int) -> Dictionary:
	var d := p % 10
	match p:
		1: return {"main": "IT", "max": ""}
		2: return {"main": "FW | AO", "max": ""}
		3: return {"main": "AO | FW", "max": ""}
		4: return {"main": "SKIP", "max": ""}
		5: return {"main": "IT + VF", "max": ""}
		6: return {"main": "AO", "max": ""}
		7: return {"main": "FW", "max": ""}
		8: return {"main": "BE", "max": ""}
		9: return {"main": "SKIP", "max": ""}
		10: return {"main": "IT + VF", "max": ""}
		11: return {"main": "AO", "max": ""}
		12: return {"main": "FW", "max": ""}
		13, 14: return {"main": "SKIP", "max": ""}
		15: return {"main": "IT + VF + AO", "max": ""}
		16: return {"main": "FW", "max": ""}
		101: return {"main": "BE", "max": ""}
		141: return {"main": "AO", "max": ""}
		142: return {"main": "SKIP", "max": "AO27"}
		143, 144: return {"main": "SKIP", "max": ""}
		145: return {"main": "IT + VF + FW + BE", "max": "IT + VF + FW"}
		156: return {"main": "AO31", "max": "AO32"}
		157: return {"main": "AO32", "max": "SKIP"}
		158, 159: return {"main": "SKIP", "max": ""}
		160: return {"main": "IT + VF + FW", "max": "IT + VF + FW + AO"}
	if p >= 17 and p <= 85:
		if d == 1 or d == 6: return {"main": "BE", "max": ""}
		if d == 0 or d == 5: return {"main": "IT + VF + AO + FW", "max": ""}
		return {"main": "SKIP", "max": ""}
	if p >= 86 and p <= 100:
		if d in [1, 2, 6, 7]: return {"main": "BE", "max": ""}
		if d == 0 or d == 5: return {"main": "IT + VF + FW", "max": ""}
		return {"main": "SKIP", "max": ""}
	if p >= 102 and p <= 140:
		if d == 1 or d == 6: return {"main": "AO", "max": ""}
		if d == 0 or d == 5: return {"main": "IT + VF + FW + BE", "max": ""}
		return {"main": "SKIP", "max": ""}
	if p >= 146 and p <= 155:
		if d in [1, 2, 6, 7]: return {"main": "AO", "max": ""}
		if d == 0 or d == 5: return {"main": "IT + VF + FW", "max": ""}
		return {"main": "SKIP", "max": ""}
	return {"main": "—", "max": ""}

## Geometric price for upgrade level `lvl` (1-based) so all levels sum to total.
static func curve_cost(total: float, max_lvl: int, lvl: int, ratio: float = 1.45) -> int:
	var first := total * (ratio - 1.0) / (pow(ratio, max_lvl) - 1.0)
	return maxi(1, int(round(first * pow(ratio, lvl - 1))))

static func slug(name: String) -> String:
	return name.to_lower().replace(" ", "_").replace(".", "")


## Beginner goals shown one at a time under the HUD. Not part of the bot —
## they give new players a short-term target and speed up the first levels.
## stat: fish | sells | rods | bait_casts | species | level | boats | crews | prestige
## (new goals go at the end: saves only count how many are done)
const STARTER_GOALS := [
	{"id": "first_fish", "text": "Catch your first fish", "stat": "fish", "goal": 1, "reward": {"money": 20}},
	{"id": "sell", "text": "Sell your catch", "stat": "sells", "goal": 1, "reward": {"bait": ["Worms", 25]}},
	{"id": "fish50", "text": "Catch 50 fish", "stat": "fish", "goal": 50, "reward": {"money": 100}},
	{"id": "improved", "text": "Buy the Improved Rod at the shop", "stat": "rods", "goal": 2, "reward": {"money": 150}},
	{"id": "bait", "text": "Fish with bait 10 times", "stat": "bait_casts", "goal": 10, "reward": {"money": 150}},
	{"id": "species", "text": "Discover all 5 River fish", "stat": "species", "goal": 5, "reward": {"money": 400}},
	{"id": "lv5", "text": "Reach level 5", "stat": "level", "goal": 5, "reward": {"chest": "rare"}},
	{"id": "steel", "text": "Buy the Steel Rod", "stat": "rods", "goal": 3, "reward": {"money": 1200}},
	{"id": "boat", "text": "Buy your first boat (Rowboat)", "stat": "boats", "goal": 1, "reward": {"money": 1500}},
	{"id": "lv10", "text": "Reach level 10 — chests & boosts unlock", "stat": "level", "goal": 10, "reward": {"chest": "epic", "gold": 12, "emerald": 6}},
	{"id": "crew", "text": "Hire a crew: they fish for you (Shop - Fleet)", "stat": "crews", "goal": 1, "reward": {"chest": "rare"}},
	# (these two say FIRST_REBIRTH_LEVEL and FIRST_REBIRTH_MONEY: tests/vf_sim_test.gd checks they match)
	{"id": "lv60", "text": "Reach level 60: your first rebirth is close", "stat": "level", "goal": FIRST_REBIRTH_LEVEL, "reward": {"chest": "rare"}},
	{"id": "rebirth", "text": "Your first rebirth: have $5M and every charm maxed, then Menu - Prestige", "stat": "prestige", "goal": 1, "reward": {"chest": "legendary"}},
]


# ====================================================================== 1.0
## Everything a little easier: money and XP earned x EASE (progress about 10% faster).
const EASE := 1.10

# ------------------------------------------------------------------ events
## One event starts after every EVENT_EVERY seconds of active play (casting in the last
## EVENT_IDLE seconds) and lasts its "secs". Effects multiply the normal rules.
const EVENT_EVERY := 600.0
const EVENT_IDLE := 90.0
const EVENTS := {
	"golden_hour":   {"name": "Golden Hour",   "secs": 120, "color": Color("#ffb627"), "icon": "sun-horizon",
		"desc": "Every fish sells for double", "money": 2.0, "fish_id": "Golden Koi"},
	"frenzy":        {"name": "Fish Frenzy",   "secs": 90,  "color": Color("#14b8a6"), "icon": "lightning",
		"desc": "Casts recharge twice as fast and bring +50% fish", "cooldown": 0.5, "fish": 1.5, "fish_id": "Frenzy Piranha"},
	"treasure_tide": {"name": "Treasure Tide", "secs": 120, "color": Color("#a855f7"), "icon": "treasure-chest",
		"desc": "Triple treasure chance and better chests", "treasure": 3.0, "tq": 1.5, "fish_id": "Treasure Crab"},
	"meteor_shower": {"name": "Meteor Shower", "secs": 120, "color": Color("#6366f1"), "icon": "shooting-star",
		"desc": "Shiny fish turn up five times as often", "shiny": 5.0, "fish_id": "Meteor Fish"},
	"boss":          {"name": "Boss Fish!",    "secs": 150, "color": Color("#ef4444"), "icon": "skull",
		"desc": "The Leviathan is near: every catch wears it down", "boss_hp": 25, "fish_id": "Leviathan"},
}
const EVENT_ORDER := ["golden_hour", "frenzy", "treasure_tide", "meteor_shower", "boss"]
## Event fish only bite during their event; each one pays money (scaled to your level) and Event Stars.
## You also get 1 Star for every catch during an event.
const EVENT_FISH := {
	"Golden Koi":     {"event": "golden_hour",   "chance": 0.10, "money": 6.0,  "stars": 3},
	"Frenzy Piranha": {"event": "frenzy",        "chance": 0.12, "money": 4.0,  "stars": 2},
	"Treasure Crab":  {"event": "treasure_tide", "chance": 0.10, "money": 5.0,  "stars": 3},
	"Meteor Fish":    {"event": "meteor_shower", "chance": 0.08, "money": 8.0,  "stars": 4},
	"Leviathan":      {"event": "boss",          "chance": 0.0,  "money": 40.0, "stars": 25},
}
const EVENT_FISH_ORDER := ["Golden Koi", "Frenzy Piranha", "Treasure Crab", "Meteor Fish", "Leviathan"]
## The Event Shop: exclusive things for Event Stars.
const EVENT_SHOP := {
	"starfall_rod": {"name": "Starfall Rod",  "cost": 400, "rod": "Starfall Rod", "desc": "Exclusive rod: +treasure, scales with every biome"},
	"event_chest":  {"name": "Event Chest",   "cost": 40,  "chest": "legendary",  "desc": "A legendary chest"},
	"shiny_lure":   {"name": "Shiny Lure",    "cost": 80,  "lure": 25,            "desc": "Your next 25 catches: shiny fish 3x as often"},
	"star_boost":   {"name": "Frenzy Boost",  "cost": 30,  "boost": [["fish", 1800]], "desc": "30 minutes of Fish Boost"},
}
const EVENT_SHOP_ORDER := ["starfall_rod", "shiny_lure", "event_chest", "star_boost"]

# ------------------------------------------------------------------ shinies
## Shiny fish: a rare sparkling version of every species, only SHINY_SUPPLY numbered copies of each
## worldwide. The game asks the server for a roll on SHINY_TICKET of your catches (signed in only);
## the server decides (supabase/schema.sql try_shiny: stock left, a cooldown, per-player caps, odds that
## fall for every copy you own), so nobody can collect a whole stock.
const SHINY_SUPPLY := 3000
const SHINY_TICKET := 1.0 / 50.0
const SHINY_LURE_MULT := 3.0
const SHINY_MAX_EACH := 3            # copies of one species a player can own (enforced by the server)
const SHINY_SELL_BONUS := 0.02       # +2% sell price for every shiny species you own
const SHINY_SERVER_ODDS := 1.0 / 70.0  # = base_odds in supabase/schema.sql try_shiny (shown to players as odds)

# --------------------------------------------------------- pearls & packs
## Pearls: the premium currency (Supporter Packs, Pearl Packs, ads), spent in the Pearl Shop.
## Prices here are only fallbacks: the store shows Google Play's real, local price.
const PACKS := {
	"pack_starter": {"name": "Starter Pack", "price": "$1.49", "pearls": 150, "color": Color("#22c55e"),
		"perks": {"money": 0.05}, "boost": [["fish", 2400]]},
	"pack_fisher":  {"name": "Fisher Pack",  "price": "$4.99", "pearls": 600, "color": Color("#0ea5e9"),
		"perks": {"money": 0.10, "xp": 0.05}, "rods": ["Pearl Rod"]},
	"pack_captain": {"name": "Captain Pack", "price": "$9.99", "pearls": 1500, "color": Color("#a855f7"),
		"perks": {"money": 0.20, "xp": 0.10, "worker": 0.25}, "boost": [["fish", 7200], ["treasure", 7200], ["worker", 7200]]},
	"pack_legend":  {"name": "Legend Pack",  "price": "$19.99", "pearls": 3500, "color": Color("#f59e0b"),
		"perks": {"money": 0.35, "xp": 0.15, "shiny": 0.25}, "rods": ["Legend Rod"],
		"boost": [["fish", 18000], ["treasure", 18000], ["worker", 18000]]},
}
const PACK_ORDER := ["pack_starter", "pack_fisher", "pack_captain", "pack_legend"]
const PEARL_PACKS := {
	"pearls_100":  {"pearls": 100,  "price": "$0.99"},
	"pearls_550":  {"pearls": 550,  "price": "$4.99"},
	"pearls_1200": {"pearls": 1200, "price": "$9.99"},
	"pearls_2600": {"pearls": 2600, "price": "$19.99"},
}
const PEARL_PACK_ORDER := ["pearls_100", "pearls_550", "pearls_1200", "pearls_2600"]
const PEARL_SHOP := {
	"fish1h":      {"name": "Fish Boost 1h",     "cost": 30,   "boost": [["fish", 3600]], "icon": "fish"},
	"treasure1h":  {"name": "Treasure Boost 1h", "cost": 30,   "boost": [["treasure", 3600]], "icon": "treasure-chest"},
	"worker1h":    {"name": "Worker 1h",         "cost": 40,   "boost": [["worker", 3600]], "icon": "robot"},
	"mega1h":      {"name": "Mega Boost 1h",     "cost": 80,   "boost": [["fish", 3600], ["treasure", 3600], ["worker", 3600]], "icon": "rocket-launch"},
	"money_bag":   {"name": "Bag of Money",      "cost": 40,   "money_levels": 20, "icon": "money"},
	"xp_potion":   {"name": "XP Potion",         "cost": 50,   "xp_frac": 0.5, "icon": "flask"},
	"chest":       {"name": "Legendary Chest",   "cost": 60,   "chest": "legendary", "icon": "treasure-chest"},
	"event_now":   {"name": "Start an Event",    "cost": 100,  "event": true, "icon": "confetti"},
	"shiny_lure":  {"name": "Shiny Lure",        "cost": 150,  "lure": 50, "icon": "sparkle"},
	"pearl_rod":   {"name": "Pearl Rod",         "cost": 1200, "rod": "Pearl Rod", "icon": "crown"},
}
const PEARL_SHOP_ORDER := ["mega1h", "fish1h", "treasure1h", "worker1h", "money_bag", "xp_potion", "chest", "event_now", "shiny_lure", "pearl_rod"]
## Rewarded ads (Android): watch one, get the reward. AD_DAILY_MAX ads a day in all.
const AD_REWARDS := {
	"ad_money2x": {"name": "Double Money",  "desc": "x2 money from selling for 10 minutes (stacks up to an hour)", "money2x": 600, "icon": "coins"},
	"ad_fish":    {"name": "Free Fish Boost", "desc": "15 minutes of Fish Boost", "boost": [["fish", 900]], "icon": "fish"},
	"ad_pearls":  {"name": "+10 Pearls",    "desc": "Up to 3 times a day", "pearls": 10, "max": 3, "icon": "circle"},
	# (not in the Store's Free tab: offered on the welcome-back card and by the daily spin)
	"ad_offline2x": {"name": "Double the catch", "desc": "x2 what your crews caught while you were away", "offline2x": true, "max": 3, "icon": "anchor"},
	"ad_spin":      {"name": "Extra spin", "desc": "One more spin of the wheel", "spin": 1, "max": 3, "icon": "star"},
}
const AD_ORDER := ["ad_money2x", "ad_fish", "ad_pearls"]
const AD_DAILY_MAX := 8

## Odds shown next to random things you can get with bought currency (Google Play's loot box rule).
## A chest's prizes: "Charms 40%, Diamond Fish 20%, ..." (what your level can't use yet comes as XP + money)
static func chest_odds(tier: String) -> String:
	var names := {"charm": "Charms", "gold": "Gold Fish", "emerald": "Emerald Fish", "lava": "Lava Fish",
		"diamond": "Diamond Fish", "xpmoney": "XP + money"}
	for c in CHESTS:
		if c.id != tier: continue
		var total := 0.0
		for k in c.drops: total += float(c.drops[k])
		var keys: Array = c.drops.keys()
		keys.sort_custom(func(a, b): return c.drops[a] > c.drops[b])
		var bits := []
		for k in keys:
			var pct := 100.0 * float(c.drops[k]) / total
			bits.append("%s %s%%" % [names.get(k, k), ("%d" % int(round(pct))) if absf(pct - round(pct)) < 0.05 else ("%.1f" % pct)])
		return ", ".join(bits) + " (what you can't use yet comes as XP + money)"
	return ""


## the chance of a shiny on one catch, before and with the lure (a species you don't have yet)
static func shiny_odds() -> String:
	var base := SHINY_TICKET * SHINY_SERVER_ODDS
	return "Odds of a shiny: about 1 in %s catches, 1 in %s with the lure (lower for species you already have, and as the %s run out)" % [
		_commas(int(round(1.0 / base))), _commas(int(round(1.0 / (base * SHINY_LURE_MULT)))), _commas(SHINY_SUPPLY)]


static func _commas(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


# ==================================================================== idle
## Idle play (not in the bot, numbers DERIVED): your boat can fish by itself, crews you hire fish for you
## all the time, and they keep fishing while the game is closed.
## Auto-fish: Relax casts on their own, AUTO_SLOW times the cooldown apart (holding the button is faster,
## the Reel it in! mini-game faster still). Auto casts roll no shiny tickets and aren't active play (events).
const AUTO_LEVEL := 5
const AUTO_SLOW := 1.5
## The Fleet: the k-th crew sails the k-th boat of BOAT_ORDER and makes a trip every CREW_TRIP seconds
## with your rod, biome and catch buffs (like the bot's workers: Worker Motivation and Worker charms count,
## bait doesn't). Their fish give CREW_XP of the XP (levels come from your own fishing). The first crew
## costs CREW_COST, every next one CREW_GROWTH times the last. Prestige resets the fleet, like your boats.
## (Tuned with tests/idle_balance_probe.gd: 4 hours away pay about 35 minutes of your own fishing at level
## 10, an hour and a half at level 100, two and a half at level 250; the crews' XP adds a few levels early
## on, less than one late; hiring crews as you go gets a run to level 100 about 15% sooner.)
const FLEET_LEVEL := 5
const CREW_TRIP := 15.0
const CREW_XP := 0.25
const CREW_COST := 250.0
const CREW_GROWTH := 6.0
## Fleet upgrades, bought with money: the price of the next level = cost * growth^level; each level adds "step"
## (nets: fish per trip, speed: trips, cooler: seconds away, sealegs: the offline rate)
const FLEET_UPGRADES := {
	"nets":    {"name": "Bigger Nets",   "max": 8, "step": 0.05, "cost": 5000.0,  "growth": 5.0,  "icon": "fish", "desc": "+5% fish on every crew trip"},
	"speed":   {"name": "Faster Crews",  "max": 6, "step": 0.05, "cost": 8000.0,  "growth": 6.0,  "icon": "lightning", "desc": "Crews make their trips 5% faster"},
	"cooler":  {"name": "Bigger Cooler", "max": 4, "step": 3600.0, "cost": 50000.0, "growth": 12.0, "icon": "hourglass-medium", "desc": "Crews keep fishing an hour longer while you're away"},
	"sealegs": {"name": "Sea Legs",      "max": 5, "step": 0.05, "cost": 30000.0, "growth": 10.0, "icon": "anchor", "desc": "+5% of the catch while you're away"},
}
const FLEET_UPGRADE_ORDER := ["nets", "speed", "cooler", "sealegs"]
## While you're away the crews fish at OFFLINE_RATE (Sea Legs: more) for up to OFFLINE_HOURS (Bigger
## Cooler: longer). Away for less than OFFLINE_MIN seconds: nothing to report.
const OFFLINE_RATE := 0.35
const OFFLINE_HOURS := 4.0
const OFFLINE_MIN := 120.0
## Away this long and there's a parcel waiting by the boat (DERIVED): a cast's worth an hour, PARCEL_CASTS at most.
const PARCEL_AWAY := 3.0 * 3600.0
const PARCEL_CASTS := [3.0, 10.0]

## The daily reward (the bot's /daily, here from level DAILY_LEVEL) also pays a 7-day calendar: claim every
## day (within 48 hours, or the streak starts over) to move along it; day 7 is the big one, then it repeats.
const DAILY_EVERY := 20.0 * 3600.0       # (not 24 hours: whoever plays at the same time every day would find it a little later each day)
const DAILY_LEVEL := 3
const CALENDAR := [
	{"name": "Bag of Money", "money_levels": 2, "icon": "money"},
	{"name": "50 Best Bait", "bait_best": 50, "icon": "fish"},
	{"name": "Fish Boost 30m", "boost": [["fish", 1800]], "icon": "lightning"},
	{"name": "2 Spins", "spin": 2, "icon": "star"},
	{"name": "Epic Chest", "chest": "epic", "icon": "treasure-chest"},
	{"name": "25 Pearls", "pearls": 25, "icon": "drop"},
	{"name": "Jackpot", "pearls": 100, "chest": "legendary", "boost": [["fish", 3600], ["treasure", 3600]], "icon": "crown"},
]
## The daily spin: one free spin a day, more from the calendar and ads. "w" = the chance in percent (shown).
const SPIN := [
	{"name": "Money",      "money_levels": 1,                "w": 26, "color": Color("#22c55e")},
	{"name": "XP",         "xp_frac": 0.25,                  "w": 20, "color": Color("#3b82f6")},
	{"name": "Bait",       "bait_best": 25,                  "w": 16, "color": Color("#f59e0b")},
	{"name": "Fish Boost", "boost": [["fish", 900]],         "w": 12, "color": Color("#14b8a6")},
	{"name": "Big Money",  "money_levels": 5,                "w": 10, "color": Color("#0e9f6e")},
	{"name": "Rare Chest", "chest": "rare",                  "w": 8,  "color": Color("#a855f7")},
	{"name": "10 Pearls",  "pearls": 10,                     "w": 6,  "color": Color("#6366f1")},
	{"name": "JACKPOT",    "pearls": 50, "chest": "legendary", "w": 2, "color": Color("#ef4444")},
]


# ================================================================== Gerald
## The Most Wanted (not in the bot, all DERIVED): seven outlaw fish, one per biome; Gerald is only the first and smallest crook
## (the internal names GERALD / gerald_* stay). In that biome, at that level, the row's outlaw bites instead of a fish, in either
## catch mode, never on auto-fish. "who": the name you see. "look": their picture (mini/<look>.png, plain Gerald while it isn't
## there). "bounty": what catching them pays, in casts' worth (VF.pay_find). Win and they're caught, and the next one is wanted
## in the next biome; the end of a run ("hat") gives a hat, and "note" comes in a bottle. Lose and they laugh, leave a tip
## (GERALD_TIP) and come back sooner and a bit easier, so nobody gets stuck: losing costs nothing. "tough": a bit harder (run 2).
## Their own lines: "intro" (under the card's title), "say" (during the round: the first time, the times after, when the fish
## slips out, when it's in the net, when it's nearly reeled in), "lose", "caught", "tease" (the shape that passes when they're
## near, vf_fun.gd), and "gags" (their own, in vf_minigame.gd). Funny and kind: never mean to the player.
const GERALD := [
	{"who": "Gerald", "biome": "River", "level": 10, "bounty": 20.0, "look": "Gerald", "size": 1.0,
		"intro": "It's Gerald. Of course it's Gerald.",
		"say": {"first": ["So you're the new fisher. I'm Gerald. Remember it.", "Nobody fishes here without meeting Gerald."],
			"start": ["You again?", "Back for more?", "I've been practising. Have you?"],
			"escape": ["Too slow!", "Is that all?", "Over here, champ!"],
			"caught": ["Hey! Mind the moustache!", "This proves nothing!"],
			"almost": ["Wait! Let's talk about this!", "MUM!", "I have a bad fin!"]},
		"lose": ["Here's a shrimp for your trouble.", "Tell your friends you met Gerald.", "Buy yourself a better hook. My treat."],
		"caught": "Fine. You got me. Tell my mum I was brave.",
		"tease": ["Something big just laughed at you.", "Was that a moustache?", "Something down there knows your name."],
		"gags": ["moustache", "poster", "mum"]},
	{"who": "Sizzle", "biome": "Volcanic", "level": 50, "bounty": 30.0, "look": "sizzle", "size": 0.9,
		"intro": "Sizzle is on the line. Mind the whiskers, they're on fire.",
		"say": {"first": ["Name's Sizzle. Don't touch the whiskers.", "You caught Gerald? Cute. I'm hotter."],
			"start": ["Hot enough for you?", "Back for more heat?", "I've been simmering."],
			"escape": ["Too slow, too cold!", "Sizzle sizzle!", "Can't hold the heat!"],
			"caught": ["Ow! Ow! Hot! Hot!", "Careful, I'm spicy!"],
			"almost": ["I'm cooling down! No!", "Not the cold bucket!", "I'm only medium-rare!"]},
		"lose": ["Too hot to handle! Here, cool off.", "Don't sweat it. Well, sweat a bit. It's a volcano.", "Come back when you're fireproof."],
		"caught": "Fine. Put me in a cool bucket. A COOL one.",
		"tease": ["Something down there is steaming.", "Did that lava just wink at you?", "Something hot-headed is circling."],
		"gags": ["smoke", "marshmallow"]},
	{"who": "Captain Swordbeard", "biome": "Ocean", "level": 100, "bounty": 45.0, "look": "swordbeard", "size": 1.5,
		"intro": "Captain Swordbeard is on the line. Arr.",
		"say": {"first": ["Captain Swordbeard, terror of the seven seas!", "Ye caught Sizzle? Then ye'll face the Captain!"],
			"start": ["Ahoy again, landlubber!", "Ready to cross swords?", "Arr, it's you!"],
			"escape": ["Ha! Missed me, matey!", "Too slow for a pirate!", "Yo ho ho!"],
			"caught": ["Avast! Unhand me!", "Not the beard!"],
			"almost": ["Parley! I call parley!", "Ye wouldn't sink a captain!", "Me treasure! Take me treasure!"]},
		"lose": ["Arr! A doubloon for yer trouble.", "Good fight, matey. Here's a tip.", "Back to yer boat, and well fought!"],
		"caught": "Arr, ye got me fair and square. Mind the beard.",
		"tease": ["Something down there said 'arr'.", "Was that a sword or a nose?", "A gold tooth just glinted at you."],
		"gags": ["swordfight", "plank"]},
	{"who": "Baron von Flap", "biome": "Sky", "level": 250, "bounty": 80.0, "look": "baron", "size": 1.0, "final": true, "hat": "crown",
		"note": "You caught the Baron? Cute. Come down to the deep. - The Duchess",
		"intro": "Baron von Flap is on the line. Tally-ho!",
		"say": {"first": ["Baron von Flap, at your service! Catch me if you can, old chap.", "I heard you sank the Captain. Jolly good!"],
			"start": ["Back again, old bean?", "Chocks away!", "What a splendid day for it!"],
			"escape": ["Wheee! Up and away!", "Too high for you, old chap!", "Tally-ho!"],
			"caught": ["I say! Steady on!", "Mind the monocle!"],
			"almost": ["Mayday! Mayday!", "Not the bucket, old boy!", "I'm far too dashing for a bucket!"]},
		"lose": ["Jolly good effort, old bean. Have a tip.", "Tally-ho, and better luck next time!", "Splendid try! Do come again."],
		"caught": "Oh, well done! Do keep the crown. I insist.",
		"tease": ["Something just flew past. With a monocle.", "Did a fish just salute you?", "Something up there says 'tally-ho'."],
		"gags": ["fly", "monocle"]},
	{"who": "Commander Chomp", "biome": "Space", "level": 500, "bounty": 80.0, "look": "chomp", "size": 0.6, "tough": true,
		"intro": "Commander Chomp is on the line. Small. Very confident.",
		"say": {"first": ["Commander Chomp, the most feared shark in space. All three feet of me!", "The Duchess sent me. I'm her best."],
			"start": ["Ready for launch?", "Back for round two, cadet?", "Commander on deck!"],
			"escape": ["Thrusters on!", "Too slow for light speed!", "Wheee, no gravity!"],
			"caught": ["Hey! I'm a COMMANDER!", "Mind the helmet!"],
			"almost": ["Abort mission! Abort!", "This was not in the briefing!", "Houston, help!"]},
		"lose": ["Chomp wins again! Have some space snacks.", "Mission accomplished. Tip enclosed.", "Good try, cadet. Here's your pay."],
		"caught": "Fine. You can be my co-pilot. Just this once.",
		"tease": ["Something small and confident just floated by.", "Was that a jetpack?", "A tiny shark just waved from orbit."],
		"gags": ["zero_g", "bite"]},
	{"who": "Zlorp", "biome": "Alien", "level": 1000, "bounty": 120.0, "look": "zlorp", "size": 0.9, "tough": true,
		"intro": "Zlorp is on the line. Zlorp says hello. With all three eyes.",
		"say": {"first": ["Greetings, Earth fisher. Zlorp has heard of your 'hooks'.", "Zlorp is studying you. Zlorp is impressed."],
			"start": ["Zlorp is back! Zlorp is excited!", "Hello again, Earth friend.", "Blib! (That means hi.)"],
			"escape": ["Zlorp slips through dimensions!", "Wheee, says Zlorp!", "Zlorp is over here now!"],
			"caught": ["Zlorp is ticklish!", "Not the tentacles!"],
			"almost": ["Zlorp requests diplomacy!", "Zlorp has nine cousins!", "Zlorp surrenders! No, wait!"]},
		"lose": ["Zlorp wins! Zlorp leaves you a shiny rock.", "Earth fishing is very cute. Zlorp gives a tip.", "Zlorp will tell the others you tried hard."],
		"caught": "Zlorp is caught! Zlorp will write home about this.",
		"tease": ["Something down there blinked three times.", "Did that water just say 'zlorp'?", "Something purple is studying you."],
		"gags": ["beam", "alien"]},
	{"who": "The Duchess", "biome": "Abyss", "level": 2500, "bounty": 200.0, "look": "duchess", "size": 1.8, "final": true, "hat": "tiara", "tough": true,
		"intro": "The Duchess is on the line. Do curtsy.",
		"say": {"first": ["So you caught the Baron. How adorable.", "Welcome to the deep, darling. Wipe your feet."],
			"start": ["Back again, darling?", "Mind the carpet.", "Tea? No? Fishing it is."],
			"escape": ["Too slow, darling.", "Oh, do keep up.", "Not like that, dear."],
			"caught": ["Mind the pearls!", "How dare you, darling!"],
			"almost": ["Jeeves! JEEVES!", "Not the tiara!", "This is most irregular!"]},
		"lose": ["Darling, how sweet. Here's a little something.", "You may try again. Eventually.", "Do have a biscuit on your way out."],
		"caught": "Well, well. You've earned the tiara, darling.",
		"tease": ["A chandelier just glowed down there.", "Something enormous is wearing pearls.", "Someone down there rang for the butler."],
		"gags": ["chandelier", "butler"]},
]
const GERALD_TIP := 2.0
const GERALD_FIRST := 80          # casts in the River before the first meeting (level 10 too: within about 15 minutes)
const GERALD_TEASE := 10          # this many casts before they're due, the stage teases them (VF.gerald_soon)
const GERALD_BACK := 45           # after one beats you they're back after this many casts, GERALD_BACK_STEP fewer each time ...
const GERALD_BACK_STEP := 10
const GERALD_BACK_MIN := 20       # ... but never at once
const RIVAL_EASE := 0.25          # every time one has beaten you they're this much closer to easy (1 = as easy as they get)
const GERALD_PLACES := {"River": "the River", "Volcanic": "the Volcano", "Ocean": "the Ocean", "Sky": "the Sky", "Space": "Space", "Alien": "the Alien sea", "Abyss": "the Abyss"}

## casts between meetings: every 60 to 120 for each new stage (a different number each, no dice), sooner after they beat you
static func gerald_need(stage: int, tries: int) -> int:
	if tries > 0: return maxi(GERALD_BACK_MIN, GERALD_BACK - GERALD_BACK_STEP * (tries - 1))
	return GERALD_FIRST if stage <= 0 else 60 + (stage * 23) % 61

## The outlaw's round: the rarest fish's difficulty (a beginner's first rounds stay easy, see ROOKIE_ROUNDS), a bit easier for
## every time they've beaten you. The "tough" ones of run 2 are a bit harder. Measured with tools/reel_sim.gd.
static func rival_params(stage: int, power: float, desktop: bool, tries: int, rounds := ROOKIE_ROUNDS) -> Dictionary:
	var p := minigame_params(4, power, desktop, rounds)
	if GERALD[clampi(stage, 0, GERALD.size() - 1)].get("tough", false):
		p.zone_h -= 0.03
		p.fish_speed *= 1.1
	var e := clampf(float(tries) * RIVAL_EASE, 0.0, 1.0)
	p.zone_h = lerpf(p.zone_h, 0.5, e)
	p.fish_speed *= 1.0 - 0.45 * e
	p.drain_rate = lerpf(p.drain_rate, 0.05, e)
	p.time_limit += 6.0 * e
	return p


# =================================================================== finds
## Things to find when sailing (not in the bot, all DERIVED): three residents in every biome, away from the shop, so sailing has
## a reason. One at a time turns up (VF.find_pick, vf_fun.gd) and stays about FIND_SECS. Tap it from close by: the first time pays
## about FIND_FIRST casts' worth, later ones about FIND_AGAIN, at most once every FIND_PAY_CD seconds. "rare": turns up less often.
const FINDS := {
	"River": {
		"otter": {"name": "Otter", "line": "Floating on its back. Living better than you.", "rare": false},
		"frog": {"name": "Frog", "line": "It has its own rod. It's not giving you tips.", "rare": false},
		"old_boot": {"name": "Old Boot", "line": "A tiny fish lives in it. Nice window. The rent is very reasonable.", "rare": true},
	},
	"Volcanic": {
		"capybara": {"name": "Capybara", "line": "In a hot spring, an orange on its head. It has no notes.", "rare": false},
		"lava_crab": {"name": "Lava Crab", "line": "Lives in lava. Wears oven gloves. It's not taking any chances.", "rare": false},
		"marshmallow": {"name": "Marshmallow", "line": "Toasted on one side. Very worried about the other.", "rare": true},
	},
	"Ocean": {
		"turtle": {"name": "Turtle", "line": "A hat of barnacles. It took eighty years. Worth it.", "rare": false},
		"fake_fin": {"name": "Fake Fin", "line": "A little fish with a shark fin on a stick. Please act scared.", "rare": false},
		"treasure": {"name": "Treasure Chest", "line": "On a sandbar. The map was wrong about everything else.", "rare": true},
	},
	"Sky": {
		"cloud_sheep": {"name": "Cloud Sheep", "line": "It has never touched the ground. It's heard good things.", "rare": false},
		"kite": {"name": "Lost Kite", "line": "Its string goes nowhere. It's fine. It's on a journey.", "rare": false},
		"paper_plane": {"name": "Paper Plane", "line": "Homework, with a big red F. It flies better than it scored.", "rare": true},
	},
	"Space": {
		"astro_cat": {"name": "Astro Cat", "line": "It knocked the moon off a table. It would do it again.", "rare": false},
		"satellite": {"name": "Satellite", "line": "Mended with tape. Picks up one station. It's all fish news.", "rare": false},
		"space_duck": {"name": "Space Duck", "line": "Helmet. Jetpack. Still squeaks. Nobody knows how.", "rare": true},
	},
	"Alien": {
		"ufo": {"name": "UFO", "line": "Beaming up a fish, tail first. The pilot is new.", "rare": false},
		"blob": {"name": "Blob", "line": "Three eyes, one tooth. All of them disappointed.", "rare": false},
		"glow_shroom": {"name": "Glow Shroom", "line": "Glows when you compliment it. The big one's asleep, so whisper.", "rare": true},
	},
	"Abyss": {
		"anglerfish": {"name": "Anglerfish", "line": "That's a kitchen light bulb. Don't ask where it plugs in.", "rare": false},
		"tiny_sub": {"name": "Tiny Sub", "line": "A bath toy with a crew of one. Very serious. Wave back.", "rare": false},
		"sunken_tv": {"name": "Sunken TV", "line": "Still on. Only colour bars. The starfish says it gets good.", "rare": true},
	},
}
const FIND_FIRST := 10.0
const FIND_AGAIN := 0.5
const FIND_PAY_CD := 60.0
const FIND_SECS := 90.0
const FIND_WAIT := [45.0, 120.0]  # seconds between one leaving and the next turning up
const FIND_RARE := 0.25           # once you've found the other two: how often the rare one is the one that turns up

static func find_def(id: String) -> Dictionary:
	for b in FINDS:
		if FINDS[b].has(id): return FINDS[b][id]
	return {}

static func finds_total() -> int:
	var n := 0
	for b in FINDS: n += FINDS[b].size()
	return n


# ============================================================== collecting
## Achievements (not in the bot, all DERIVED): a goal to reach, a few Pearls to claim, about half of them jokes. "stat" is what
## VF.stat_value reads: something about the game itself, or a counter in VF.stats that goes up when the thing happens (VF.stat_add).
const ACHIEVEMENTS := [
	{"id": "first_fish", "name": "It's a Start", "desc": "Catch your first fish.", "stat": "fish", "goal": 1, "pearls": 2},
	{"id": "fish_1k", "name": "A Thousand Fish", "desc": "Catch 1,000 fish.", "stat": "fish", "goal": 1000, "pearls": 5},
	{"id": "fish_100k", "name": "Overfishing", "desc": "Catch 100,000 fish. Leave some for the others.", "stat": "fish", "goal": 100000, "pearls": 15},
	{"id": "trips_1k", "name": "Regular", "desc": "Cast 1,000 times.", "stat": "trips", "goal": 1000, "pearls": 5},
	{"id": "species_10", "name": "Getting the Hang of It", "desc": "Discover 10 species.", "stat": "species", "goal": 10, "pearls": 5},
	{"id": "species_all", "name": "Every Fish", "desc": "Discover all 20 species.", "stat": "species", "goal": 20, "pearls": 25},
	{"id": "level_25", "name": "Not a Beginner", "desc": "Reach level 25.", "stat": "level", "goal": 25, "pearls": 5},
	{"id": "level_100", "name": "Salty", "desc": "Reach level 100.", "stat": "level", "goal": 100, "pearls": 10},
	{"id": "million", "name": "First Million", "desc": "Earn $1M in all.", "stat": "money_earned", "goal": 1000000, "pearls": 5},
	{"id": "billion", "name": "Fish Tycoon", "desc": "Earn $1B in all.", "stat": "money_earned", "goal": 1000000000, "pearls": 15},
	{"id": "chests_100", "name": "Treasure Hunter", "desc": "Open 100 chests.", "stat": "chests", "goal": 100, "pearls": 5},
	{"id": "rebirth", "name": "Born Again", "desc": "Your first rebirth.", "stat": "prestige", "goal": 1, "pearls": 15},
	{"id": "finds_7", "name": "Sightseer", "desc": "Find 7 residents while sailing.", "stat": "finds", "goal": 7, "pearls": 5},
	{"id": "finds_all", "name": "Seen It All", "desc": "Find all 21 residents.", "stat": "finds", "goal": 21, "pearls": 25},
	{"id": "book_1", "name": "First Stamp", "desc": "Finish a biome in the Fish Book.", "stat": "books", "goal": 1, "pearls": 5},
	{"id": "crews_5", "name": "Admiral", "desc": "Hire 5 crews.", "stat": "crews", "goal": 5, "pearls": 5},
	{"id": "won_100", "name": "Reel Good", "desc": "Win 100 rounds of Reel it in!", "stat": "reel_wins", "goal": 100, "pearls": 5},
	{"id": "perfect_10", "name": "Not a Scratch", "desc": "Win 10 rounds without the fish slipping out once.", "stat": "perfect_rounds", "goal": 10, "pearls": 5},
	{"id": "honks_100", "name": "Honk If You're Lonely", "desc": "Honk the boat 100 times.", "stat": "honks", "goal": 100, "pearls": 5, "joke": true},
	{"id": "robbed", "name": "Mugged by a Gull", "desc": "Let a gull fly off with your fish.", "stat": "robbed", "goal": 1, "pearls": 3, "joke": true},
	{"id": "thieves_10", "name": "Neighbourhood Watch", "desc": "Stop 10 thieving gulls.", "stat": "thieves", "goal": 10, "pearls": 5, "joke": true},
	{"id": "gerald_5", "name": "Good Sport", "desc": "Lose to the outlaws 5 times. They send their regards.", "stat": "gerald_losses", "goal": 5, "pearls": 5, "joke": true},
	{"id": "gerald_caught", "name": "Moustache Envy", "desc": "Catch Gerald. Finally.", "stat": "gerald_caught", "goal": 1, "pearls": 10, "joke": true},
	{"id": "mum_caught", "name": "Her Grace Is Not Amused", "desc": "Catch The Duchess.", "stat": "mum_caught", "goal": 1, "pearls": 25, "joke": true},
	{"id": "ducks_10", "name": "It's Just a Phase", "desc": "Collect 10 rubber ducks.", "stat": "ducks", "goal": 10, "pearls": 3, "joke": true},
	{"id": "ducks_50", "name": "The Ducks Are Concerned", "desc": "Collect 50 rubber ducks.", "stat": "ducks", "goal": 50, "pearls": 10, "joke": true},
	{"id": "crabs_100", "name": "Crab Botherer", "desc": "Poke crabs 100 times. They know things.", "stat": "crab_pokes", "goal": 100, "pearls": 5, "joke": true},
	{"id": "gulls_50", "name": "Gull Friend", "desc": "Poke gulls 50 times. They hate it.", "stat": "gull_pokes", "goal": 50, "pearls": 3, "joke": true},
	{"id": "bottles_10", "name": "Pen Pal", "desc": "Read 10 messages in bottles.", "stat": "bottles", "goal": 10, "pearls": 3, "joke": true},
	{"id": "lost_25", "name": "They Seemed Nice", "desc": "Let 25 fish get away.", "stat": "reel_losses", "goal": 25, "pearls": 3, "joke": true},
	{"id": "blanks_10", "name": "Not Even a Boot", "desc": "Catch nothing at all, 10 times.", "stat": "blanks", "goal": 10, "pearls": 3, "joke": true},
	{"id": "hats_5", "name": "Hat Person", "desc": "Own 5 hats.", "stat": "hats", "goal": 5, "pearls": 5, "joke": true},
	{"id": "glass_50", "name": "Please Don't Tap the Glass", "desc": "Tap the aquarium 50 times.", "stat": "glass_taps", "goal": 50, "pearls": 3, "joke": true},
	{"id": "voyages_25", "name": "Are We There Yet?", "desc": "Sail to another biome 25 times.", "stat": "voyages", "goal": 25, "pearls": 5, "joke": true},
	{"id": "bull_1", "name": "Bullseye", "desc": "Cast into the middle of a hot spot.", "stat": "bullseyes", "goal": 1, "pearls": 2},
	{"id": "bull_50", "name": "Sharpshooter", "desc": "Hit 50 bullseyes.", "stat": "bullseyes", "goal": 50, "pearls": 10},
	{"id": "streak_5", "name": "On a Roll", "desc": "Hit 5 bullseyes in a row.", "stat": "best_streak", "goal": 5, "pearls": 10},
	{"id": "orders_7", "name": "Regular Customer", "desc": "Fill 7 of the merchant's orders.", "stat": "orders", "goal": 7, "pearls": 10},
	{"id": "giant_1", "name": "This Big!", "desc": "Catch a giant. No need to exaggerate this time.", "stat": "giants", "goal": 1, "pearls": 3, "joke": true},
	{"id": "gold_10", "name": "Wall of Fame", "desc": "Gold medals for 10 kinds of fish: a giant of each.", "stat": "gold_medals", "goal": 10, "pearls": 15},
	{"id": "wish_10", "name": "Starry-Eyed", "desc": "Wish on 10 falling stars. It was fish every time.", "stat": "wishes", "goal": 10, "pearls": 5, "joke": true},
	{"id": "rainbow_5", "name": "Wet Gold", "desc": "Find the end of 5 rainbows.", "stat": "rainbows", "goal": 5, "pearls": 5, "joke": true},
]
const BOOK_BONUS := 0.05          # every fish of a biome in the Fish Book: this much more money there, for good
const AQUARIUM_MAX := 0.30        # every species in the aquarium: visitors add this much to the catch while you're away

static func ach_def(id: String) -> Dictionary:
	for a in ACHIEVEMENTS:
		if a.id == id: return a
	return {}


# ==================================================================== hats
## Silly hats for the captain (not in the bot, all DERIVED). They buy nothing but laughs: no stat looks at them. "price" is in casts'
## worth (VF.hat_price), so it follows your progress; none is sold for Pearls. "ducks": yours once you've found that many rubber
## ducks. "from": the outlaw who gives it when they're caught (VFData.GERALD "hat").
const HATS := {
	"straw": {"name": "Straw Hat", "price": 0.0, "desc": "This hat has seen things."},
	"pirate": {"name": "Pirate Hat", "price": 15.0, "desc": "Arr. That's all he knows."},
	"chef": {"name": "Chef's Hat", "price": 25.0, "desc": "The fish don't find this funny."},
	"propeller": {"name": "Propeller Cap", "price": 40.0, "desc": "Doesn't make the boat go faster. He checked."},
	"viking": {"name": "Viking Helmet", "price": 60.0, "desc": "For raiding the buffet."},
	"traffic_cone": {"name": "Traffic Cone", "price": 80.0, "desc": "Nobody asked where he got it."},
	"top_hat": {"name": "Top Hat", "price": 120.0, "desc": "Very distinguished. Still smells of fish."},
	"sombrero": {"name": "Sombrero", "price": 160.0, "desc": "Shade for the whole boat."},
	"duck": {"name": "Duck Hat", "price": 0.0, "ducks": 25, "desc": "It squeaks when he thinks."},
	"crown": {"name": "The Baron's Crown", "price": 0.0, "from": "Baron von Flap", "desc": "He insisted. Very gracious, for a fish."},
	"tiara": {"name": "The Duchess's Tiara", "price": 0.0, "from": "The Duchess", "desc": "Do curtsy when you wear it."},
	"derby_cup": {"name": "Derby Cup", "price": 0.0, "from": "a top-three week in the Fishing Derby", "desc": "He polishes it between casts."},
}
const HAT_ORDER := ["straw", "pirate", "chef", "propeller", "viking", "traffic_cone", "top_hat", "sombrero", "duck", "crown", "tiara", "derby_cup"]
