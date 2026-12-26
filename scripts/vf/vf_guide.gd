class_name VFGuide
extends RefCounted
## In-game guide text. Each tab is a list of [title, icon, body]; icon is
## [kind, name] for VFMain.icon_for(). Kept short — GUIDE.md has the long version.

const TABS := {
	"Basics": [
		["Welcome to fosh&fish", ["ui", "inventory"],
		"Cast, catch, sell, upgrade, repeat. Everything you catch goes into your hold (bucket). Sell it for money, spend the money on better rods, bait, boats and upgrades, and travel to new biomes as you level up."],
		["Fishing", ["rod", "Plastic Rod"],
		"Tap the water, press FISH or hit Space. After every cast there is a short cooldown (the green bar on the FISH button). Each cast catches several fish at once — how many depends on your rod, boats, bait and buffs.\n\nReel it in! (the pill beside the FISH button) turns every bite into a little mini-game: hold to lift the net and keep the fish inside it. Win and that cast brings +200% fish, and the fish you beat is always in the catch. Lose twice in a row and the next round is a little easier; win and it's back to normal. Relax mode just catches, no mini-game."],
		["Selling", ["ui", "money"],
		"Press SELL (or E) to sell your whole hold. Fish are worth more with a higher Sell Price (Salesman, Fish Ovens, Marketing charms…). Tip: sell right before a big purchase."],
		["Sailing", ["boat", "Rowboat"],
		"Press on your boat and drag it (or use WASD / the arrow keys). Hold a straight course and it picks up speed; every better boat is faster.\n\nThe sea is big: south of the bay lies open water with islands, and something to pick up on the way (just sail over it). An arrow at the edge of the screen points back to the shop, or to a spot where the fish are biting. Far out to the left and right are the next worlds — later ones need a higher level. The Map takes you anywhere you've unlocked."],
		["Weather and hot spots", ["ui", "biomes"],
		"The sky changes: rain brings more fish, a storm brings rarer ones, fog washes up chests. Every fish has a time or a weather it likes best (the Fish Book says which), and the pill under your level shows what's biting now and what weather is coming.\n\nEvery day the merchant orders a fish, to be caught while it's biting best ('5 Pufferfish, caught at night'). Fill the order for money and Event Stars. It's in the Fish Book, and the pill counts it.\n\nRings on the water are hot spots. Cast into one: a school gives more fish, a big shadow is one good fish, and that's the one you'll catch, gold glints give coins and a better chance of a chest. Hit the small ring in the middle for a BULLSEYE, worth double, and every bullseye in a row after the first is worth 10% more (up to +50%). After rain, tap the end of the rainbow. At night, tap a falling star to make a wish."],
		["Poke things", ["ui", "inventory"],
		"Everything's alive and it doesn't mind (much). Tap crabs and gulls. Tap your boat to honk (or H). Bottles and rubber ducks float by: tap them or sail over them for a little money and a note. The ducks then follow your boat. Take them to the shop: the more you bring at once, the more you get. And if a gull flies off with your fish, tap it before it's gone."],
		["The merchant", ["ui", "shop"],
		"The fish shop on the island is the merchant. Tap it (or the Shop button) to buy rods, bait, boats, boosts, crews for your fleet, upgrades, hats and Pearls: everything you can buy is in the Shop, one tab each."],
		["Next goal", ["ui", "xp"],
		"The bar under your level shows the next rod or boat you're saving for. Tap it to jump straight to that item in the shop."],
	],
	"Gear": [
		["Rods", ["rod", "Lava Rod"],
		"Rods decide how many fish you catch, which fish bite and your treasure chance. Some rods only work in certain biomes — the Buffs panel shows your exact catch odds. The rod you equip is the one your fisher holds."],
		["Bait", ["bait", "Leeches"],
		"Bait is used up one per cast (Bait Efficiency can save it). Worms » Leeches (Lv10) » Magnet (Lv20, treasure) » Wise Bait (Lv30, XP) » Fish (Lv40) » Artifact Magnet (Lv60) » Magic Bait (Lv80) » Support Bait (Lv150, pets)."],
		["Boats", ["boat", "Rowboat"],
		"Every boat gives +1 fish per cast, a shorter wait (−0.25s) and more speed. They're bought in order, and later boats need higher levels."],
		["Upgrades", ["ui", "stats"],
		"Shop upgrades cost money (Better Fish, Salesman, More Chests…). Special upgrades (Lv50+) cost exotic fish. League upgrades cost Hooks and are never reset."],
	],
	"Progress": [
		["Levels & biomes", ["ui", "biomes"],
		"XP levels you up and every level-up pays money. New biomes unlock at Lv50 Volcanic, Lv100 Ocean, Lv250 Sky, Lv500 Space, Lv1000 Alien and Lv2500 Abyss. Better fish, but fewer per cast and a longer cooldown."],
		["Chests & exotic fish", ["chest", "epic"],
		"From Lv10 casts can find chests (Common » Artifact). They give money, XP, charms and exotic fish: Gold & Emerald (Lv10), Lava (Lv50), Diamond (Lv100). Exotic fish pay for boosts and special upgrades — check your Wallet."],
		["Charms", ["charm", "quality"],
		"Rare, Epic, Legendary and Artifact chests drop charms from Lv20, a few of one kind at a time (the better the chest, the more). Each kind goes up in tiers: tier n takes n charms, up to tier 6 (one more every two prestiges). They make you a lot stronger, a rebirth needs every charm maxed, and they start over when you prestige. Menu - Charms shows how close you are.\n\nTo find more: Magnet bait (Lv20) brings more chests, Artifact Magnet (Lv60) more and better ones, and the More Chests and Better Chests upgrades, a Treasure boost, the Treasure Tide event, Dolphin and Axolotl and won Reel it in! rounds all help."],
		["Pets", ["pet", "Puffer"],
		"Pets can't be bought: every cast has a 1 in 10,000 chance to find one. Equipped pets level up as you fish and give big buffs."],
		["Boosts, workers & quests", ["ui", "boosts"],
		"Boosts (Lv10) cost Gold/Emerald fish: Fish boost, Treasure boost and Workers that fish for you. Daily quests pay money/XP, the league quest pays Hooks, and the Daily reward (Lv3) grows with your streak."],
		["How big was it?", ["ui", "medal_3"],
		"One fish of every cast goes on the ruler. The longer it is, the better its medal: bronze, silver, and gold for a giant. Giants are rare, pay extra and never quietly. A fish measured while it bites best is a giant more often, and so is one from a bullseye.\n\nThe Fish Book has a page for every fish with your longest one. Tap a fish to turn to its page."],
		["Today's Five", ["ui", "star"],
		"Daily - Today's Five: five fish, one go at each, and everyone in the world gets the same five that day. Green squares are caught, gold ones are perfect, blue ones are still in the water. Share your squares and see who does better. Gifts come after 3, 7, 14 and 30 days played, and missing a day costs nothing."],
		["Fishing Derby", ["ui", "star"],
		"Menu - Derby: three minutes of Reel it in! rounds back to back, the same for everyone (your rod and level don't count). Each win scores points, more for rarer fish, a perfect round and a streak of wins. Play as often as you like: your best run of the week goes on the weekly board. When the week ends, the top three get the Derby Cup hat and Event Stars, and everyone who played gets some Stars."],
		["Leaderboard", ["ui", "prestige"],
		"Menu - Leaderboard (or L): the top fishers by prestige and level, and this week's Derby board. You need a free account to be on them."],
		["Fish with friends", ["ui", "quests"],
		"Menu - Friends: make a party and send the code to your friends. In the same biome you see each other's boats sail, live, and you hear about each other's new catches. Wave from the Friends panel. Other players who played lately also sail through your bay now and then: tap one to see who it is."],
		["The story", ["ui", "menu/story"],
		"Menu - Story: how a man who sold umbrellas became a fisherman and set off after the thing that ate his lunch, a page and a painting for every biome. A page opens by itself the first time you sail somewhere new (the first one when the tutorial ends), and every page you have reached can be read again here. A page still ahead says where it is and at which level. Tap the paintings: five things in each have something to say."],
		["Share", ["ui", "star"],
		"Caught a shiny, or set a Derby score you're proud of? Press Share for a picture with your name and the game's link. On a phone it opens the share menu; on a computer it's saved in Pictures/fosh&fish and the text is copied."],
	],
	"Prestige": [
		["Prestiging", ["ui", "prestige"],
		"Your first rebirth comes at Level 60 with $5M and every charm maxed (Menu - Charms shows how close you are). You restart from Level 1 but keep pets, Hooks, league upgrades and prestige perks, and earn an Azure Fish. Each rebirth after that asks for a little more and takes a little longer: about 6 hours for the second."],
		["Prestige shop", ["exotic", "azure"],
		"Spend Azure Fish on permanent perks: International Ties, Business Education, Fish Whisperer, Ancient One and Virtual Fisher (P5+). Each perk's cap is 1 + prestige/5. The Guide tab in the Prestige panel shows the community buy order."],
	],
	"Controls": [
		["Desktop", ["ui", "settings"],
		"Click the water — cast right there (hold to keep fishing)\nSpace / F — cast where you aimed last (hold to keep fishing)\nE — sell everything · Tab — Fish Book · P — phone (FishTok sits beside the game, so you keep fishing while you scroll; D, with the pointer on the phone, makes it full screen)\nEsc — menu (or close a panel) · 1–9 — Shop, Map, Fish Book, Charms, Pets, Boosts, Quests, Prestige, Buffs\nL — leaderboard · G — guide · O — settings (music, sound, fullscreen)"],
		["Phone & tablet", ["ui", "settings"],
		"Tap the water to cast exactly there; keep your finger down to keep fishing. The round button bottom-right casts too. The Phone button opens FishTok beside the game: scroll it with one hand and keep fishing with the other (the little icon at the top of the phone makes it full screen). Tap the fish shop to buy. On the web version use your browser's \"Add to Home Screen\" to play full-screen. It plays upright or sideways, whichever you like: it turns with the phone, or pick one in Settings."],
		["Saving", ["ui", "daily"],
		"The game saves automatically every 20 seconds and when you close it. Desktop and web keep separate saves. Settings (O) has the music/sound switches and Reset save."],
	],
}
const TAB_ORDER := ["Basics", "Gear", "Progress", "Prestige", "Controls", "Credits", "Feedback"]

const AUTHOR := "afosh"
const SOCIALS := [["LinkedIn", "https://www.linkedin.com/in/mostafa-kmal-3731453a9/"],
	["GitHub", "https://github.com/iiafosh"]]
const ASSET_CREDITS := "Captain, shopkeeper, trees & rocks: KayKit by Kay Lousberg (CC0) · Fish: Quaternius (CC0) · Shop, boats, particles, UI & sounds: Kenney (CC0) · Resting gulls & some boat parts: Poly by Google (CC-BY 3.0) · Space Shuttle: Zoe XR (CC-BY 3.0) · Music: Scott Buckley, www.scottbuckley.com.au (CC-BY 4.0) · Sound effects: OpenGameArt (CC0) · Fonts: Fredoka & Cairo (OFL) · Interface icons: Phosphor Icons (MIT) · Game data: Virtual Fisher Encyclopaedia, virtualfisher.miraheze.org wiki and the Prestige 0 Guide. Full list in CREDITS.md."
