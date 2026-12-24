# In-game v23 — one place for the negotiation, outcomes on the venues, rank shifts

Stage 1 of the GOTY plan (see the v22 review). Target: PC, Steam Deck (1280×800), UMPC (1280×720), 1080p and up.

## 1. The negotiation panel no longer travels
Before: one negotiation could visit four places: the bottom dock when it opened, a side (left or right depending on
which venue was contested) once the proposal UI grew, a centred wide stage for the duel, and the compact duel over the
bar for AI-only duels. The eye had to find the panel again at every step.

Now (`nego_panel.anchored`, set in `board_replay._ev_negotiation_started` for landscape, non-phone screens):
- always the right side, full table height, slide-in from the right edge;
- width only grows during a session (`_anchor_w`), never shrinks between steps;
- offer → answer → duel → settlement swap content inside the same frame; the duel's felt fills that frame;
- the contested venue stays lit above the dim.
Portrait and small phones keep the previous docking (there the bottom sheet is the right answer).
AI-only duels still use the compact view over the bar when the setting asks for it (they are glanceable, not a prompt).

## 2. Outcomes are told on the venue
`BarView.stamp(title, sub, colour)`: an Art Deco plaque pops onto the venue art and settles small until the next round:
단독 차지 (gold), 합의 (green), 결투 승리 + winner (red), 단속 성공 (blue), 단속 허탕 + "판돈 유지" (grey).
The board now doubles as the round's summary. The bottom line was demoted: prompts stay bright, narration is dimmed
(`_now_live(fn, prompt)`), since it is a log, not the show.

## 3. Rank shifts
At ROUND_ENDED, places (competition ranking by purse) are compared with the start of the round; changed chips show
▲N / ▼N through the result board, cleared when the next round starts (`PlayerChip.show_shift` / `clear_shift`; no long tween, so the board is not held up). Chips are not reordered: a moving rail is harder to follow than a tag.

## Checked
Real captures (human prompts) at 1280×800, 1280×720, 1920×1080 and portrait 430×932; a filmed round at 1280×800;
focus audit 0 problems; full suite on Godot 4.3.
