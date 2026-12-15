extends RefCounted
## Design tokens (docs/05 UI, UI_UX_DESIGN.md): colors, type, money formatting. One place, no magic values in the views.

const BG_DEEP := Color("0a0907")
const BG_PANEL := Color("15110c")
const BG_PANEL_2 := Color("1f1810")
const FELT := Color("0f1a14")
const BRASS := Color("be9858")
## v20: the controller / keyboard focus ring. Cream, not gold: gold already means "primary" (a gold button) and
## "selected" (a gold-outlined segment), so a gold focus frame vanished on the one and looked like the other.
const FOCUS := Color("fff1c4")
const GOLD := Color("f0c869")
const GOLD_DIM := Color("9e8455")
const GOLD_LIGHT := Color("ffe4a3")      # v33: pale gold for highlighted words on dark (was a dozen near-identical creams)
## Muted neutral card/UI frames so GOLD is reserved strictly for selectable / active / important emphasis.
const FRAME_MUTED := Color("3e3a35")
const FRAME_DARK := Color("25221f")
const FRAME_OUTLINE := Color("070605")
const DISABLED_BG := Color("221f1c")      # v33: warm charcoal (was a blue-grey)
const DISABLED_BORDER := Color("3d3833")
const DISABLED_TEXT := Color("857d72")
const TEXT := Color("f7f1e1")
const TEXT_DIM := Color("d2c3a4")
const DANGER := Color("e35a4c")          # v32: crimson that still reads as text on walnut (was a neon coral)
const RAID_RED := Color("c41624")
const RAID_BLACK := Color("111216")
const POLICE_BLUE := Color("3b82f6")
const OK := Color("8ccf99")              # v32: muted casino green (was a neon dashboard green)
const INK := Color("120d09")

## v32 palette (docs/IN_GAME_VISUAL_V32.md): one material set for every in-game screen.
## Walnut = what the room is made of, emerald = the felt you play on, burgundy/wine = rivalry and risk,
## brass/gold = reward and the thing to press, ivory/cream = what you read. Crimson stays for raids and losses.
const WALNUT_DEEP := Color("0d0a07")
const WALNUT := Color("1a130d")
const WALNUT_HI := Color("2a1e13")
const EMERALD_DEEP := Color("0b2219")
const EMERALD := Color("1f5c45")
const EMERALD_LIGHT := Color("7cc7a2")    # defender / "holding" text and rims
const BURGUNDY := Color("4d151d")
const WINE := Color("8e2a35")
const WINE_LIGHT := Color("e48c86")       # challenger / "attacking" text and rims
const IVORY := Color("eee2c4")
const CHARCOAL := Color("26221e")
const WARM_GRAY := Color("8c8274")

## 6 CVD-verified (Protan/Deutan/Tritan) venue hues — separated by hue + luminance and distinct from green felt (#15452b) & Police crimson (#c41624)
const BAR_COLORS := {
	"COLIBRI": Color("2d7fd9"),      # Cobalt Blue (mid-dark, cool)
	"COTTON_CLUB": Color("f06a28"),  # Vermilion Orange (warm orange, distinct from Police deep crimson)
	"HAVANA_BAR": Color("f7d147"),   # Champagne Yellow (very bright)
	"THE_JUNGLE": Color("4ae8c8"),   # Bright Lagoon Mint-Cyan (7.1x contrast vs green felt!)
	"LINCOLNS": Color("8a52d6"),     # Deep Royal Violet
	"JAZZ_HOUSE": Color("e673b8"),   # Orchid Rose-Pink
}
const BAR_ORDER := ["COLIBRI", "COTTON_CLUB", "HAVANA_BAR", "THE_JUNGLE", "LINCOLNS", "JAZZ_HOUSE"]
const BAR_NAMES := {
	"COLIBRI": "THE RAINCHECK", "COTTON_CLUB": "SCARLET ALIBI", "HAVANA_BAR": "GREASED PALM",
	"THE_JUNGLE": "SNITCH GARDEN", "LINCOLNS": "VIOLET BLUFF", "JAZZ_HOUSE": "SMOKE & BRASS",
}
## Short venue names for small cards (Phase 28): when the full name would have to shrink below what can be read, the short
## one is drawn larger instead. The colour frame and the poster art carry the same identity, so nothing is lost.
const BAR_SHORT := {
	"COLIBRI": "RAIN", "COTTON_CLUB": "ALIBI", "HAVANA_BAR": "PALM",
	"THE_JUNGLE": "SNITCH", "LINCOLNS": "VIOLET", "JAZZ_HOUSE": "BRASS",
}
const AI_NAMES := ["Vito", "Lola", "Mack", "Dutch", "Rosie", "Sal", "Nico"]

## Text size policy (reference 1280x800): >= 12px on standard screens, absolute floor 9px on tiny compact layouts.
const MIN_SCREEN_PX := 12.0
const MIN_FLOOR_PX := 9.0
static var screen_scale := 1.0
static var _fonts := {}
static var _theme_cache: Theme = null


static func app_theme() -> Theme:
	if _theme_cache == null and ResourceLoader.exists("res://ui/razzia_theme.tres"):
		_theme_cache = load("res://ui/razzia_theme.tres")
	return _theme_cache


## Text-size audit (tests only, off by default): the smallest text actually drawn with draw_string, in real screen px.
static var audit_on := false
static var drawn_min := 999.0
static var drawn_min_text := ""


static var drawn_hangul: Array = []        # tests (English run): Korean text drawn with draw_string


static func note_text(ci: CanvasItem, px: float, s: String) -> void:
	if audit_on and preload("res://ui/i18n.gd").lang == "en" and ci.is_visible_in_tree() and s.unicode_at(0) >= 0:
		for ch in s:
			if ch >= "가" and ch <= "힣":
				if drawn_hangul.size() < 50 and not s in drawn_hangul:
					drawn_hangul.append(s)
				break
	if not audit_on or not ci.is_visible_in_tree() or s.strip_edges() == "":
		return
	if ci is Control and not (ci as Control).scale.is_equal_approx(Vector2.ONE):
		return          # mid-animation (a card flying / popping): not a resting size anyone has to read
	if ci.get_parent() != null and ci.get_parent().name == "FxLayer":
		return          # in flight between two places (see board_layout fx_layer)
	var vp := ci.get_viewport()
	var win: float = (vp as Window).get_final_transform().get_scale().y if vp is Window else 1.0
	var eff: float = px * ci.get_global_transform_with_canvas().get_scale().y * win
	if eff < drawn_min:
		drawn_min = eff
		drawn_min_text = "%s (%s)" % [s.substr(0, 24), ci.get_class() if ci.get_script() == null else str(ci.get_script().resource_path).get_file()]


static func fs(design_px: float, cap: float = 1.7) -> float:
	var want := MIN_SCREEN_PX / maxf(0.2, screen_scale)
	return clampf(maxf(design_px, want), design_px, design_px * cap)


## `s` cut to `width` with "…" (a long player name in a narrow chip ends visibly instead of being sliced mid-letter)
static func ellipsize(font: Font, s: String, px: int, width: float) -> String:
	if font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
		return s
	var t := s
	while t.length() > 1 and font.get_string_size(t + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		t = t.substr(0, t.length() - 1)
	return t.strip_edges() + "…"


## real screen px per px of this canvas item (window stretch x every parent's scale)
static func phys(ci: CanvasItem) -> float:
	var vp := ci.get_viewport()
	var win: float = (vp as Window).get_final_transform().get_scale().y if vp is Window else 1.0
	return ci.get_global_transform_with_canvas().get_scale().y * win


## Translated text for static code (instance code can use tr()). See ui/i18n.gd.
static func t(s: String) -> String:
	return preload("res://ui/i18n.gd").t(s)


static func bar_color(bar_id: String) -> Color:
	return BAR_COLORS.get(bar_id, GOLD)


static func bar_name(bar_id: String) -> String:
	return BAR_NAMES.get(bar_id, bar_id)


static func display_name(names_map: Dictionary, pid: String) -> String:
	var n := str(names_map.get(pid, pid))
	return t(n) if n == "나" else n


static func me_tag(names_map: Dictionary, pid: String, human_id: String) -> String:
	if pid != human_id or str(names_map.get(pid, "")) == "나":
		return ""
	return "  " + t("(나)")


## Fits a venue name in `width` px without silently truncating words ("SCARLET ALIBI" stays "SCARLET ALIBI").
## Only tries BAR_SHORT when `allow_short == true` (narrow mini-cards / compact chips).
static func fit_bar_name(bar_id: String, font: Font, want_px: int, min_px: int, width: float, allow_short: bool = false) -> Dictionary:
	var full_nm := bar_name(bar_id)
	var px := want_px
	while px > min_px and font.get_string_size(full_nm, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	if not allow_short or font.get_string_size(full_nm, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
		return {"text": full_nm, "px": px}
	var short_nm := str(BAR_SHORT.get(bar_id, full_nm))
	var spx := want_px
	while spx > min_px and font.get_string_size(short_nm, HORIZONTAL_ALIGNMENT_LEFT, -1, spx).x > width:
		spx -= 1
	return {"text": short_nm, "px": spx}


## Unified round display format ("라운드 6" / "Round 6") so HUD, banners, and modals never diverge.
static func round_label(n: int) -> String:
	return t("라운드 %d") % n


## "$35,000" (negative uses true minus "−$5,000")
static func money(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	var i := s.length()
	while i > 3:
		out = "," + s.substr(i - 3, 3) + out
		i -= 3
	out = s.substr(0, i) + out
	return ("−$" if n < 0 else "$") + out


## Compact currency for tight chips / chart axes: "$0" (never "$0k"), "$51K" (uppercase K), "$1.23M".
static func money_compact(n: int) -> String:
	if n == 0:
		return "$0"
	var sign_s := "−" if n < 0 else ""
	var a := absi(n)
	if a >= 1000000:
		return "%s$%.2fM" % [sign_s, float(a) / 1000000.0]
	if a >= 1000:
		if a % 1000 == 0:
			return "%s$%dK" % [sign_s, a / 1000]
		return "%s$%.1fK" % [sign_s, float(a) / 1000.0]
	return "%s$%d" % [sign_s, a]


## Signed gain/loss formatter: "+$25,000" / "−$5,000" / "$0"
static func money_signed(n: int, compact: bool = false) -> String:
	if n > 0:
		return "+" + (money_compact(n) if compact else money(n))
	return money_compact(n) if compact else money(n)


static func _load_font_file(path: String) -> FontFile:
	var res = load(path) if ResourceLoader.exists(path) else null
	if res is FontFile:
		return res
	# not imported yet (first run without the editor): read the bytes directly
	if FileAccess.file_exists(path):
		var ff := FontFile.new()
		ff.data = FileAccess.get_file_as_bytes(path)
		return ff
	return null


## Typography: 1 Sans-serif ("ui"/"title": Pretendard) + 1 Serif ("money"/"big_money": Playfair Display).
## All numerals enable OpenType lining ("lnum") + tabular ("tnum") figures so "01" never reads like "O1".
static func font(kind: String, weight: int = 600) -> Font:
	var key := "%s-%d" % [kind, weight]
	if _fonts.has(key):
		return _fonts[key]
	var pret_path := "res://assets/fonts/Pretendard-SemiBold.ttf" if weight >= 600 else "res://assets/fonts/Pretendard-Regular.ttf"
	var paths := {
		"title": pret_path,
		"display": "res://assets/fonts/Hahmlet-Subset.ttf",
		"money": "res://assets/fonts/PlayfairDisplay.ttf",
		"big_money": "res://assets/fonts/PlayfairDisplay.ttf",
		"stamp": pret_path,
		"ui": pret_path,
		"dialogue": "res://assets/fonts/Lora.ttf",
		"story": "res://assets/fonts/Lora.ttf",
		"poster": "res://assets/fonts/PlayfairDisplay.ttf",
		"serif": "res://assets/fonts/NanumMyeongjo-ExtraBold-KS.ttf",
	}
	var base := _load_font_file(paths.get(kind, pret_path))
	var f: Font
	if base == null:
		f = ThemeDB.fallback_font
	else:
		var fv := FontVariation.new()
		fv.base_font = base
		var lnum_tag := _tag("lnum")
		var tnum_tag := _tag("tnum")
		if lnum_tag != 0 and tnum_tag != 0:
			fv.opentype_features = {lnum_tag: 1, tnum_tag: 1}
		else:
			fv.opentype_features = {"lnum": 1, "tnum": 1}
		if kind == "title" or kind == "stamp":
			fv.spacing_glyph = 1
		if kind in ["dialogue", "story"]:
			var hahmlet := _load_font_file("res://assets/fonts/Hahmlet-Subset.ttf")
			var kr := _load_font_file(pret_path)
			var fbs: Array[Font] = []
			if hahmlet != null:
				fbs.append(hahmlet)
			if kr != null:
				fbs.append(kr)
			fv.fallbacks = fbs
		elif kind in ["money", "big_money", "display"]:
			var kr := _load_font_file(pret_path)
			if kr != null:
				fv.fallbacks = [kr]
		elif kind in ["serif", "poster"]:
			# the main menu's film-title voice: Playfair Display (Latin, variable weight) and Nanum Myeongjo ExtraBold
			# (Hangul, the 2,350 KS X 1001 syllables), both OFL; Hahmlet then Pretendard catch anything rarer
			var my := _load_font_file("res://assets/fonts/NanumMyeongjo-ExtraBold-KS.ttf")
			var hh := _load_font_file("res://assets/fonts/Hahmlet-Rare.ttf")  # v16: the 438 non-KS syllables of Hahmlet only
			var kr2 := _load_font_file(pret_path)
			var fb2: Array[Font] = []
			if kind == "poster" and my != null:
				fb2.append(my)
			if hh != null:
				fb2.append(hh)
			if kr2 != null:
				fb2.append(kr2)
			fv.fallbacks = fb2
			if kind == "poster":
				fv.variation_opentype = {_tag("wght"): weight}
		# v16: Pretendard ships subset to KS X 1001 (2,350 syllables) + the game's symbols; the other 8,822 Hangul
		# syllables live in Pretendard-HangulExtra.ttf, last in every chain, so a rare name still renders
		var extra := _load_font_file("res://assets/fonts/Pretendard-HangulExtra.ttf")
		if extra != null:
			var chain: Array[Font] = fv.fallbacks.duplicate()
			chain.append(extra)
			fv.fallbacks = chain
		f = fv
	_fonts[key] = f
	return f


static func _tag(name: String) -> int:
	var ts := TextServerManager.get_primary_interface()
	return ts.name_to_tag(name) if ts != null else 0


## ---- Vector Icons: 6 venues, police badge, and money clip ----
const VENUE_ICONS := {
	"COLIBRI": "res://assets/icons/venues/colibri.svg",
	"COTTON_CLUB": "res://assets/icons/venues/cotton_club.svg",
	"HAVANA_BAR": "res://assets/icons/venues/havana_bar.svg",
	"THE_JUNGLE": "res://assets/icons/venues/the_jungle.svg",
	"LINCOLNS": "res://assets/icons/venues/lincolns.svg",
	"JAZZ_HOUSE": "res://assets/icons/venues/jazz_house.svg",
}
static var _icon_tex := {}

static func _load_tex_file(path: String) -> Texture2D:
	if _icon_tex.has(path):
		return _icon_tex[path]
	var tex = load(path) if ResourceLoader.exists(path) else null
	if not (tex is Texture2D):
		var real_p := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(path) or FileAccess.file_exists(real_p):
			var img := Image.load_from_file(real_p)
			if img != null:
				tex = ImageTexture.create_from_image(img)
	_icon_tex[path] = tex
	return tex

static func venue_icon(bar_id: String) -> Texture2D:
	var p: String = VENUE_ICONS.get(bar_id, "")
	return _load_tex_file(p) if p != "" else null

static func police_icon() -> Texture2D:
	return _load_tex_file("res://assets/icons/police_badge.svg")

static func money_clip_icon() -> Texture2D:
	return _load_tex_file("res://assets/icons/money_clip.svg")

const RELIC_ICONS := {
	"lucky_coin": "res://assets/icons/relics/lucky_coin.svg",
	"protection_racket": "res://assets/icons/relics/protection_racket.svg",
	"informant": "res://assets/icons/relics/informant.svg",
	"swiss_account": "res://assets/icons/relics/swiss_account.svg",
	"bribed_judge": "res://assets/icons/relics/bribed_judge.svg",
	"loaded_dice": "res://assets/icons/relics/loaded_dice.svg",
	"dirty_cop": "res://assets/icons/relics/dirty_cop.svg",
	"syndicate_crest": "res://assets/icons/relics/syndicate_crest.svg",
	"blood_pact": "res://assets/icons/system/challenger.svg",
	"corrupt_chief": "res://assets/icons/system/police_raid.svg",
	"black_ledger": "res://assets/icons/relics/black_ledger.svg",
	"vendetta_contract": "res://assets/icons/system/defender.svg",
	"high_roller": "res://assets/icons/relics/high_roller.svg",
	"bootleg_truck": "res://assets/icons/relics/bootleg_truck.svg",
	"double_down": "res://assets/icons/relics/double_down.svg",
	"golden_scale": "res://assets/icons/relics/golden_scale.svg",
	"hot_hand": "res://assets/icons/relics/hot_hand.svg",
	"poker_face": "res://assets/icons/relics/poker_face.svg",
}

const SYSTEM_ICONS := {
	"reroll": "res://assets/icons/system/reroll.svg",
	"challenger": "res://assets/icons/system/challenger.svg",
	"defender": "res://assets/icons/system/defender.svg",
	"police_raid": "res://assets/icons/system/police_raid.svg",
	"lock": "res://assets/icons/system/lock.svg",
	"die_face": "res://assets/icons/system/die_face.svg",
	"players": "res://assets/icons/system/players.svg",
	"close": "res://assets/icons/system/close.svg",
	"cat_duel": "res://assets/icons/categories/duel.svg",
	"cat_economy": "res://assets/icons/categories/economy.svg",
	"cat_info": "res://assets/icons/categories/info.svg",
	"cat_synergy": "res://assets/icons/categories/synergy.svg",
	"src_solo": "res://assets/icons/sources/solo.svg",
	"src_duel": "res://assets/icons/sources/duel.svg",
	"src_raid": "res://assets/icons/sources/raid.svg",
	"src_relic": "res://assets/icons/sources/relic.svg",
	"status_boss": "res://assets/icons/status/boss.svg",
	"status_event": "res://assets/icons/status/event.svg",
	"status_relic": "res://assets/icons/status/relic.svg",
	"hl_big_hit": "res://assets/icons/highlights/big_hit.svg",
	"hl_big_deal": "res://assets/icons/highlights/big_deal.svg",
	"hl_raid_count": "res://assets/icons/highlights/raid_count.svg",
	"hl_best_round": "res://assets/icons/highlights/best_round.svg",
	"award_duel_king": "res://assets/icons/awards/duel_king.svg",
	"award_raid_chief": "res://assets/icons/awards/raid_chief.svg",
	"award_monopolist": "res://assets/icons/awards/monopolist.svg",
	"award_negotiator": "res://assets/icons/awards/negotiator.svg",
	"die_1": "res://assets/icons/dice/die_1.svg",
	"die_2": "res://assets/icons/dice/die_2.svg",
	"die_3": "res://assets/icons/dice/die_3.svg",
	"die_4": "res://assets/icons/dice/die_4.svg",
	"die_5": "res://assets/icons/dice/die_5.svg",
	"die_6": "res://assets/icons/dice/die_6.svg",
	"fallback_relic": "res://assets/icons/relics/fallback_relic.svg",
}

static func relic_icon(relic_id: String) -> Texture2D:
	var p: String = RELIC_ICONS.get(relic_id, "res://assets/icons/relics/fallback_relic.svg")
	return _load_tex_file(p)

static func system_icon(name: String) -> Texture2D:
	var p: String = SYSTEM_ICONS.get(name, "")
	return _load_tex_file(p) if p != "" else null

static func die_icon_path(face: int) -> String:
	var f := clampi(face, 1, 6)
	return "res://assets/icons/dice/die_%d.svg" % f

static func die_icon(face: int) -> Texture2D:
	return _load_tex_file(die_icon_path(face))

static func die_bbcode(face: int, px: int = 18) -> String:
	return "[img=%dx%d]%s[/img]" % [px, px, die_icon_path(face)]


## ---- illustrations: venue posters + gambler / police portraits (Theme-aware with fallback) ----
const ThemeAssets = preload("res://ui/theme_assets.gd")


## kind: "bar" (venue poster) | "zocker" (gambler portrait) | "razzia" (police portrait). Returns null when the file is missing,
## so every caller keeps its procedural fallback drawing.
static func art(kind: String, id: String = "") -> Texture2D:
	return ThemeAssets.get_art(kind, id)


## Draws `tex` so that it fills `rect` (cover fit, no distortion). focus_y 0..1 picks which part is kept when cropping vertically.
static func draw_cover(ci: CanvasItem, tex: Texture2D, rect: Rect2, focus_y: float = 0.5, modulate: Color = Color.WHITE) -> void:
	var ts := tex.get_size()
	var want := rect.size.x / maxf(1.0, rect.size.y)
	var have := ts.x / ts.y
	var src := Rect2(Vector2.ZERO, ts)
	if have > want:
		src.size.x = ts.y * want
		src.position.x = (ts.x - src.size.x) / 2.0
	else:
		src.size.y = ts.x / want
		src.position.y = (ts.y - src.size.y) * focus_y
	ci.draw_texture_rect_region(tex, rect, src, modulate)
