# What other games do, and what we take from it

Read on 2026-12-26. For each subject: what the reference does, whether we have it, what to do.
**Done** = in the game now. **Idea** = only if afosh picks it. **No** = doesn't fit us.

## The loop (what you do over and over)

| Game | What it does | Us |
|---|---|---|
| Dredge | Go out, fish, sell, upgrade, go out further. Its mini-game is optional: the fish comes up anyway. | Same loop. Relax / Reel it in! is the same choice. |
| Stardew Valley | The catch bar grows with your level. A perfect catch pays more. | The net grows with the rod; a perfect round pays more. |
| Cast n Chill | Two ways to play: hold the rod, or leave it running and watch. A game for the second screen. | Relax, Auto, crews, and Just listen on the Radio. |
| WEBFISHING | Very simple fishing. The fun is other people in a small room. | Parties by code, friends' boats. Rooms with strangers: **No** (they need moderating). |
| Fisch (Roblox) | A book that says where and when each fish bites. Rare looks of the same fish. | Fish Book habits, shiny fish. |

Three loops turn at once: seconds (a cast), minutes (the next rod or level), days (quests, calendar).
We have all three. We don't need a fourth.

## The first minutes

- The guides for web games (Poki, Defold) ask for: fun in about 10 seconds, no title screen for a new player, no way to
  fail at the start, buttons that arrive one at a time.
  - **Done:** a new player lands on the water. The title screen comes from the second visit.
  - **Done:** new things arrive one at a time instead of three at once (see "Measured").
- Poki says a game that also works upright on a phone gets more players.
  - **Done:** the game plays upright. Before, it said "Turn your phone sideways".
- Loading over 10 seconds loses people, and Defold's guide asks for less than about 20 MB. Ours is about 36 MB the
  first time.
  - **Idea 1:** load the far worlds, the turning boats and the story pictures after the game has started.

## Numbers (the algorithms)

- The usual idle price: `cost = first price x rate ^ how many you own`, with a rate of 1.07 to 1.15, while income grows
  slower. That gap is what makes a rebirth worth it.
- Our prices are Virtual Fisher's and stay so. Check what is ours (crews, hats, bounties) against the rule above.
- Offline earnings have a limit in most idle games, so there's a reason to come back. Ours: 35% for 4 hours.
- Idle Idol's players said "it's too slow". The real problem was a screen that was hard to find. Check that first.
- Test the pace with a script, not by feel.

## Look

- Dredge: simple shapes, small shared textures, one mood per place. A small style they could finish.
- Dredge changed its waves so they don't push the boat about. Ours don't either.
- Cast n Chill is praised for its water and its sound.
- For us: one style (real 3D from the game's camera), and nothing new that breaks it.

## Interface

- Few buttons, a picture and a word on each, always in the same place. **Done** (Shop, Map, Fish Book).
- A small answer for every action (sound, pop, number), big effects only for big moments. Shake rarely.
- Cozy games often show the fish big on the catch card, with its size and "New!".
  - **Idea 2:** give each catch a size and keep your record for every fish ("Cod, 91 cm, your biggest!").

## Code

- Save to a new file, then swap it in, and keep the old one. **Done.**
- Work out the balance in a script that plays the game without drawing it. **Done** (tests, and the simulation below).
- Very big numbers lose their small digits. Fine for us: money is rounded when it's shown.
- Vlambeer kept a design to one page. If a feature needs more than a sentence, it's too big for this game.

## Keeping it alive

- Plan updates for the team you have. Ours is one person, so: something small, on a day you can keep.
- Fisch does events and updates very often. Copy the rhythm, not the size.
  - **Idea 3:** one guest fish a week, the same for everyone, that leaves on Sunday.
- WEBFISHING began as a jam game made in days. Its developer expected about 100 players and over 20,000 came. Moments
  people make themselves and film matter more than more content.
- Cast n Chill lets streamers use its footage freely. Say the same on our page.
- Between updates, post short clips. An event with nobody watching does nothing.
- To compare with: about 30% of new players back the next day is a top-quarter game. Look at `play_stats`.
- Finishing a game is allowed.

## Measured on our own game

When a new player in Relax mode gets each thing (minutes:seconds). The script plays the real rules without drawing,
sells as it goes and buys the next rod or boat when it can.

| | Before | Now |
|---|---|---|
| Quests | 0:38 | 0:38 |
| Fleet | 1:34 | 1:34 |
| Phone | 1:00 | 3:17 |
| Achievements | 2:21 | 5:48 |
| Upgrades and boosts | 7:10 | 7:10 |
| Hats | 3:17 | 9:40 |
| Events | 7:10 | 11:49 |
| Derby | 11:49 | 16:46 |
| Pearls | 19:38 | 22:43 |
| Charms | 36:50 | 36:50 |

The longest empty stretch is still 9 minutes, after 22:43. The rods there cost what they do in Virtual Fisher.

## Where this comes from

- Poki: [easy access](https://developers.poki.com/guide/easy-access), [engagement](https://developers.poki.com/guide/engagement), [web games in 2026](https://poki.com/blog/building-web-browser-games-2026). Defold: [best practices for Poki](https://defold.com/extension-poki-sdk/best-practices)
- [The maths of idle games](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-i), [part 3](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-iii), [Idle game design principles](https://ericguan.substack.com/p/idle-game-design-principles), [the maths of Idle Idol](https://www.gamedeveloper.com/design/balancing-tips-how-we-managed-math-on-idle-idol)
- Dredge: [how it was made](https://www.gamedeveloper.com/design/trawling-in-the-deep-how-black-salt-games-made-spooky-fishing-rpg-i-dredge-i-), [its look](https://unity.com/resources/crafting-dredge-cozy-atmospheric-horror)
- [WEBFISHING's developer in PC Gamer](https://www.pcgamer.com/games/sports/webfishing-dev-thought-like-100-people-would-play-it-ever-thanks-the-24-000-people-who-flooded-in-to-play-their-silly-project-and-hints-at-future-updates)
- [Cast n Chill in VICE](https://www.vice.com/en/article/cast-n-chill-is-an-idle-and-active-fishing-game-that-has-become-my-new-go-to-when-i-want-to-relax-review/), [fishing in Stardew Valley](https://stardewvalleywiki.com/Fishing)
- [Plans for after the launch](https://www.positioniseverything.net/indie-game-updates-how-to-build-a-sustainable-post-launch-plan/), [small updates](https://www.wayline.io/blog/incremental-updates-indie-game-dev)
