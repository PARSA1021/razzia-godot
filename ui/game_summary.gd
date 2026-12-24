extends RefCounted
## Backward-compatible facade forwarding to SummaryStats (ui/summary_stats.gd) — single source of truth.

const Stats = preload("res://ui/summary_stats.gd")
const TITLE_MIN := Stats.TITLE_MIN


static func compute_rankings(ranking: Array) -> Array:
	return Stats.compute_rankings(ranking)


static func compute(events: Array, players: Array) -> Dictionary:
	return Stats.compute(events, players)


static func money_series(summary: Dictionary, players: Array, state: Dictionary = {}) -> Dictionary:
	return Stats.money_series(summary, players, state)


static func best_round(summary: Dictionary, pid: String) -> Dictionary:
	return Stats.best_round(summary, pid)
