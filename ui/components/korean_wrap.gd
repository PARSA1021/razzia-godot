extends RefCounted
class_name KoreanWrap
## Korean word-boundary wrapping helper (어절 단위 줄바꿈).
## Godot 4's AUTOWRAP_WORD_SMART breaks CJK syllables mid-word ("챙깁니 / 다.", "추 / 가")
## and splits currency signs from digits ("+ / $10,000").
## Inserting WORD JOINER (U+2060) inside every whitespace-delimited token keeps Korean eojeols,
## currency figures (+$10,000), and parenthetical tokens ((최대 6)) intact without altering visuals.

const WJ := "\u2060"
const NBSP := "\u00a0"


## Wraps `text` with U+2060 inside each whitespace-separated word so lines break ONLY at spaces/newlines.
static func wrap_text(text: String) -> String:
	if text == "":
		return ""
	# Keep "+ $10,000" / "(최대 6)" together across single internal spaces when needed
	var normalized := text.replace("+ $", "+" + NBSP + "$").replace("− $", "−" + NBSP + "$")
	var lines := normalized.split("\n")
	var out_lines := PackedStringArray()
	for line in lines:
		var tokens := line.split(" ")
		var out_tokens := PackedStringArray()
		for tok in tokens:
			if tok.length() <= 1:
				out_tokens.append(tok)
			else:
				var joined := ""
				for i in range(tok.length()):
					var ch := tok.substr(i, 1)
					if ch == WJ:
						continue
					if joined != "":
						joined += WJ
					joined += ch
				out_tokens.append(joined)
		out_lines.append(" ".join(out_tokens))
	return "\n".join(out_lines)


## Convenience helper: configures a Label for Korean word-boundary wrapping and sets its text.
static func apply(lbl: Label, text: String) -> Label:
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.text = wrap_text(text)
	return lbl


## Strips WORD JOINER characters when comparing or testing raw string contents.
static func strip(text: String) -> String:
	return text.replace(WJ, "").replace(NBSP, " ")

