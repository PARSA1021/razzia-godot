# In-game v24 — a hand you can hold, and rivals who answer back

## 1. Portrait hand
Before: hand cards were `min((W-2m-4·gap)/5, 140u)` wide. On phones `u` is ~0.6, so the cap held them at ~84 px while the
venue posters filled ~60 % of the screen.
Now: `min((W-2m)/3.6, H·0.19/1.385)` — capped by screen height, not by `u`. A hand wider than the screen overlaps
(`_hand_metrics.fit`, `_hand_target` step) like a hand of real cards; the picked / hovered / focused card comes to the
front at full size. Venue posters may be squatter (aspect down to 1.12) to make room; the played-cards row scales with
the hand. Landscape is unchanged (no `fit`).

## 2. Rival barks
`ui/board/bark_bubble.gd` + `board_replay._bark / _bark_bar`. When a venue settles, the character it happened to
speaks one line from its own voice table (`Characters.line_for`):
solo win / raid success → win (or win_big at $60,000+), empty raid → lose, AI-only deal → accept, AI-only duel → win.
Placed beside the speaker's chip (landscape rail) or under the venue's stamp (portrait). One voice at a time, at most
3 a round, none while skipping or in the tutorial; negotiations I sit in are already voiced by the panel.
The bubble fades in `_process`, not with a Tween, so it never holds the round-result board.

## Checked
Portrait captures at 430×932, 390×844, 360×800, 768×1024; filmed rounds at 1280×800 and 430×932; mouse hit test with
the overlapping hand; full suite on Godot 4.3.
