extends RefCounted
## The free demo (Steam Next Fest). One switch, read everywhere:
##   - an exported build whose preset carries the custom feature "demo" (export_presets.cfg: "... (Demo)" presets), or
##   - a run with  -- --demo  (or env ZOCARI_DEMO=1) for testing.
## What the demo is (docs/DEMO.md): Sal's tutorial; a classic game for 3-5 at the table (rivals Vito, Lola, Mack, Dutch);
## a short Syndicate Run - Act I (rounds 1-4) and a Boss Night final round, 8 of the 18 relics, no ascension.
## The rest is shown, locked, as the full version. Saves live in their own files (user://demo_*), never the full game's.
## No preloads here: Settings reads this while its own static vars are built.

const MAX_PLAYERS := 5
const RIVALS := ["Vito", "Lola", "Mack", "Dutch"]
const RELIC_POOL := ["lucky_coin", "protection_racket", "informant", "loaded_dice", "bribed_judge", "dirty_cop", "high_roller", "bootleg_truck"]
const RELIC_ROUNDS := 5            # Act I is rounds 1-4; the 5th (last) round is Boss Night (relic_manager.act_for)
## The store page, for the "wishlist" button. Empty until the Steam app exists: then the button says "soon on Steam".
## Fill with  https://store.steampowered.com/app/<APP_ID>/  (or steam://store/<APP_ID>)
const STORE_URL := ""

static var _forced := -1           # tests: 1 / 0 forces the switch; -1 = read the build


static func on() -> bool:
	if _forced >= 0:
		return _forced == 1
	return OS.has_feature("demo") or OS.get_environment("ZOCARI_DEMO") == "1" or "--demo" in OS.get_cmdline_user_args()


static func force(v: bool) -> void:
	_forced = 1 if v else 0


## Same table rules as the full game, sized for the demo. Applied to every game the demo starts (main._start_new).
static func apply(cfg: Dictionary) -> Dictionary:
	if not on():
		return cfg
	var c := cfg.duplicate(true)
	var n := clampi(int(c.get("playerCount", 4)), 3, MAX_PLAYERS)
	c["playerCount"] = n
	if c.get("names", null) is Array:
		var names: Array = [(c["names"] as Array)[0] if not (c["names"] as Array).is_empty() else "나"]
		for i in range(n - 1):
			names.append(RIVALS[i % RIVALS.size()])
		c["names"] = names
	if c.get("aiDifficulties", null) is Array:
		c["aiDifficulties"] = (c["aiDifficulties"] as Array).slice(0, n - 1)
	c["demo"] = true
	if c.has("relics"):
		c["relicPool"] = RELIC_POOL.duplicate()
		c["ascension"] = 0
		var per := 5 if n == 3 else 7            # engine setups: 4 venues + 1 for three players, 6 + 1 otherwise
		c["moneyDeckLimit"] = per * RELIC_ROUNDS
	return c


static func is_locked_rival(name: String) -> bool:
	return on() and not (name in RIVALS)
