class_name ThemeAssets
extends RefCounted

## ThemeAssets: Theme-aware asset resolver with automatic fallback to classic noir.
## Resolves art paths across active theme (e.g. res://themes/circus/) and fallback assets (res://assets/).
## Supports bars, zockers, razzia, and character portraits (both 256px face and 384px bust).

const Settings = preload("res://ui/settings.gd")

static var _cache: Dictionary = {}
static var cache_generation: int = 0


## Clear texture cache (e.g. when theme switches)
static func clear_cache() -> void:
	_cache.clear()
	cache_generation += 1


## Resolves and loads a texture with caching. Returns null if neither theme nor fallback exists.
static func get_art(kind: String, id: String = "") -> Texture2D:
	var path := resolve_art_path(kind, id)
	if path == "":
		return null
	if _cache.has(path):
		return _cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path)
	elif FileAccess.file_exists(path) or FileAccess.file_exists(ProjectSettings.globalize_path(path)):
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null:
			tex = ImageTexture.create_from_image(img)
	_cache[path] = tex
	return tex


## Returns the best existing resource path for the requested art piece from res://assets/.
static func resolve_art_path(kind: String, id: String = "") -> String:
	var noir_candidates: Array[String] = _get_candidates("res://assets", kind, id)
	for p in noir_candidates:
		if _path_exists(p):
			return p
	return ""


static func _get_candidates(root: String, kind: String, id: String) -> Array[String]:
	var list: Array[String] = []
	match kind:
		"bar":
			if id != "":
				list.append("%s/bars/%s.jpg" % [root, id])
				list.append("%s/art/bars/%s.jpg" % [root, id])
		"zocker":
			if id != "":
				list.append("%s/cards/zocker_%s.jpg" % [root, id])
				list.append("%s/art/cards/zocker_%s.jpg" % [root, id])
		"razzia":
			# ONE police card illustration for every venue (assets/art/cards/razzia.jpg): replacing that file changes the
			# card everywhere. Per-venue copies (razzia_<BAR>.jpg) used to win over it, so a new illustration dropped into
			# razzia.jpg kept showing the old art. The venue is carried by the card's colour rail, tint and name plate instead.
			list.append("%s/cards/razzia.jpg" % root)
			list.append("%s/art/cards/razzia.jpg" % root)
		"back":
			list.append("%s/cards/card_back.jpg" % root)
			list.append("%s/art/cards/card_back.jpg" % root)
		"character":
			if id != "":
				list.append("%s/characters/%s.png" % [root, id])
		"character_full":
			if id != "":
				list.append("%s/characters_full/%s.png" % [root, id])
	return list


static func _path_exists(path: String) -> bool:
	if ResourceLoader.exists(path):
		return true
	if FileAccess.file_exists(path):
		return true
	var global_p := ProjectSettings.globalize_path(path)
	return FileAccess.file_exists(global_p)
