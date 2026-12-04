# Sounds

Every sound the app makes, and the file name that replaces it.

## How to add one

1. Name the file exactly as in the tables below, e.g. `sheep_baa.wav`.
2. Drop it into this folder: `assets/sounds/`.
3. Open the project in Godot once, so it imports the file.

That's all. The app finds it by its name.

- `.wav`, `.ogg` and `.mp3` all work. If more than one exists, `.wav` wins, then `.ogg`, then `.mp3`.
- Sounds marked "made in code" play a generated placeholder until you add a file.
- Sounds marked "silent" play nothing until you add a file.
- Trim silence at the start of a file. Even 30ms makes a sound feel late.
- Ambience files loop, so make their start and end meet smoothly.
- To change a sound's volume or pitch, or mute it, open `sounds.tres` in Godot and click it.
  You can also drag a file with any name onto a sound there.

## Still to make

Everything here has no recording yet. 56 sounds in all.

- **Taps and screens (5):** `orb_tap`, `map_open`, `locked`, `level_up`, `unlock`
- **Walking (6):** `first_gift`, `gift_odds_up`, `bush_rustle`, `gift_found`, `walk_end`, `thunder`
- **Ending a walk (5):** `walk_gifts`, `gift_pick_up`, `gift_throw`, `gift_splash`, `gift_land`
- **Gifts and shelf (5):** `trade_new_gift`, `trade_not_yet`, `shelf_pick_up`, `shelf_place`, `shelf_remove`
- **Ambience (3):** `wind_ambience`, `rain_ambience`, `ocean_ambience`
- **Animals (32):** every animal sound marked "silent" below.

Already done: `button_click`, `project_complete`, `water_ambience`, `daytime_birds`, `night_ambience`,
`dog_bark`, `cat_meow`, `rabbit_squeak`, `bird_tweet`, `snail_sludge`, `bear_roar`.

## Taps and screens

| File name | When it plays | Now |
|---|---|---|
| `button_click` | Any button goes down | file |
| `orb_tap` | Tapping the focus orb to choose a focus | made in code (bong) |
| `map_open` | The minimap opens | made in code (pop) |
| `locked` | Tapping a locked place or animal (it wiggles) | made in code (pop) |
| `level_up` | The level bar reaches a new level | made in code |
| `unlock` | A new animal or place card pops up after a level up | made in code (chime) |

## Walking

| File name | When it plays | Now |
|---|---|---|
| `first_gift` | The gift button reaches its first gift (10 minutes) | made in code (ding) |
| `gift_odds_up` | The gift button's odds go up a rarity (rises in pitch each time) | made in code (pop) |
| `bush_rustle` | Your pet dives into a bush for a gift | made in code (rustle) |
| `gift_found` | Your pet comes back out with a gift | made in code (chime) |
| `walk_end` | The walk ends | made in code (bong) |
| `thunder` | Lightning during a storm | made in code |

## Ending a walk

| File name | When it plays | Now |
|---|---|---|
| `walk_gifts` | The end-of-walk screen shows what you found | made in code (chime) |
| `gift_pick_up` | You pick up a gift to throw | made in code (pop) |
| `gift_throw` | You throw it | made in code (whoosh) |
| `gift_splash` | It lands in water | made in code (splash) |
| `gift_land` | It lands on the ground | made in code (pop) |

## Gifts and projects

| File name | When it plays | Now |
|---|---|---|
| `trade_new_gift` | A trade-in brings a new gift | made in code (chime) |
| `trade_not_yet` | Clicking a gift without enough to trade | made in code (pop) |
| `shelf_pick_up` | Picking a gift up in the shelf editor | made in code (pop) |
| `shelf_place` | Dropping it onto the shelf | made in code (pop) |
| `shelf_remove` | Dragging it off the shelf | made in code (pop) |
| `project_complete` | Completing a project, or ticking off a timetable activity | file |

## Ambience (loops while you walk or choose)

| File name | Where | Now |
|---|---|---|
| `water_ambience` | Lakeside and Beach by day | file |
| `daytime_birds` | Farm, Forest, City, Jungle, Cherry Blossom Forest, Safari and Prehistoric Valley by day | file |
| `night_ambience` | Any of the places above after dark | file |
| `wind_ambience` | Desert and Tundra, and any place in hazy weather | made in code |
| `rain_ambience` | Any place while it rains | made in code |
| `ocean_ambience` | Ocean (underwater) | silent |

The Moon has no ambience.
Change a place's ambience with its `ambience` field in `data/biomes.json`.

`fire_crackling.mp3` is in the folder but nothing plays it yet.

## Animals

Each animal plays its sound when it brings back a gift, fetches a thrown one, or is adopted.

| File name | Animals | Now |
|---|---|---|
| `dog_bark` | Dog 1, Dog 2, Skeleton Dog | file |
| `cat_meow` | Cat | file |
| `rabbit_squeak` | Rabbit | file |
| `bird_tweet` | Bird | file |
| `snail_sludge` | Snail | file |
| `bear_roar` | Bear | file |
| `sheep_baa` | Sheep | silent |
| `pig_oink` | Pig | silent |
| `tortoise_munch` | Tortoise | silent |
| `frog_croak` | Frog | silent |
| `fox_yip` | Fox | silent |
| `parakeet_chirp` | Parakeet | silent |
| `spider_skitter` | Spider | silent |
| `hyrax_squeak` | Rock Hyrax | silent |
| `lizard_chirp` | Lizard | silent |
| `snake_hiss` | Snake | silent |
| `monkey_ooh` | Monkey | silent |
| `gorilla_grunt` | Gorilla | silent |
| `tiger_roar` | Tiger | silent |
| `giraffe_hum` | Giraffe | silent |
| `elephant_trumpet` | Elephant | silent |
| `rhino_snort` | Rhino | silent |
| `leopard_growl` | Leopard | silent |
| `lion_roar` | Lion | silent |
| `eagle_screech` | Eagle | silent |
| `red_panda_squeak` | Red Panda | silent |
| `mammoth_trumpet` | Mammoth | silent |
| `fish_blub` | Fish | silent |
| `crab_click` | Crab | silent |
| `whale_song` | Whale | silent |
| `pterodactyl_screech` | Pterodactyl | silent |
| `triceratops_snort` | Triceratops | silent |
| `stegosaurus_rumble` | Stegosaurus | silent |
| `diplodocus_call` | Diplodocus | silent |
| `t_rex_roar` | T. rex | silent |
| `reindeer_bell` | Reindeer (Christmas) | silent |
| `egg_wobble` | Easter Egg (Easter) | silent |
| `party_horn` | Birthday Cake (your birthday) | silent |

Change which sound an animal uses with its `sound` field in `data/animals.json`.
Two animals can share one file, like the dogs do.
