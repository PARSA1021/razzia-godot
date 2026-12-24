extends RefCounted
## The AI players' characters (Phase 13). The engine already gives every AI a personality (ai/ai.gd PERSONALITY); this file only
## gives those personalities a face: a short name, a one-line description and a few spoken lines. Presentation only.

const T = preload("res://ui/tokens.gd")

const INFO := {
	"CONSERVATIVE": {"label": "신중파", "short": "신중", "blurb": "안전한 카드를 고르고, 제안은 후하게 하고, 상대 제안도 잘 받아들여요."},
	"AGGRESSIVE": {"label": "공격파", "short": "공격", "blurb": "위험한 카드도 던지고, 제안은 짜게 하고, 마음에 안 들면 바로 결투를 걸어요."},
	"OPPORTUNIST": {"label": "기회주의자", "short": "기회", "blurb": "상황 따라 움직이는 균형형. 손해만 아니면 협상에 응해요."},
}

## Voice bible: docs/VOICE_GUIDE.md. The line tables below are generated from tools/i18n/voice_src.py (Korean + English side by
## side) by tools/i18n/gen_voice.py: edit the source there, not here. Each named character keeps one speech level toward the player.
# --- generated:begin
const PERS_LINES := {
	"CONSERVATIVE": {
		"propose": ["공평하게 나눕시다.", "다들 조금씩 양보합시다."],
		"accept": ["좋소, 받겠소.", "그 정도면 충분하오."],
		"duel": ["원치 않았지만, 좋소.", "승부를 봅시다."],
		"win": ["운이 따랐구려.", "조용히 챙기겠소."],
		"lose": ["다음엔 다를 거요.", "이런 날도 있는 법이오."],
		"win_upset": ["하늘이 도왔구려."],
		"win_big": ["큰돈일수록 조용히 챙겨야 하오."],
		"lose_big": ["큰 수업료를 냈구려."],
		"offer_low": ["이건 받기 어렵소."],
		"offer_mid": ["생각해 보겠소."],
		"offer_good": ["좋은 제안이오."],
	},
	"AGGRESSIVE": {
		"propose": ["내 몫이 먼저야.", "싫으면 주사위로 가."],
		"accept": ["흥, 이번만이다.", "다음엔 이렇게 안 끝나."],
		"duel": ["주사위로 말해!", "덤벼!"],
		"win": ["이게 실력이지!", "다 내 거야."],
		"lose": ["운이 나빴을 뿐이야!", "다음엔 가만 안 둬!"],
		"win_upset": ["봤지? 불리해도 이기는 게 나야!"],
		"win_big": ["이 맛에 하는 거지!"],
		"lose_big": ["젠장! 이게 말이 돼?"],
		"offer_low": ["장난해? 결투하자는 거지?"],
		"offer_mid": ["좀 짜다."],
		"offer_good": ["흥, 나쁘지 않네."],
	},
	"OPPORTUNIST": {
		"propose": ["서로 남는 선에서 하자.", "합리적인 제안이지?"],
		"accept": ["계산이 맞네.", "남는 장사야."],
		"duel": ["계산이 안 맞아. 승부다.", "확률에 맡겨 보자."],
		"win": ["타이밍이 좋았지.", "계산대로야."],
		"lose": ["계산 착오야.", "손해가 크진 않아."],
		"win_upset": ["낮은 확률이 제일 비싸게 팔리지."],
		"win_big": ["큰 판은 역시 남는 장사야."],
		"lose_big": ["이번 손실은 적어 둔다."],
		"offer_low": ["숫자가 안 맞아."],
		"offer_mid": ["조금만 더."],
		"offer_good": ["합리적이네."],
	},
}

const BY_NAME := {
	"Vito": {
		"propose": ["이 정도면 다들 불만 없을 거요.", "내 몫부터 정하고 시작합시다.", "거절해도 좋소. 대가는 치르게 될 거요."],
		"accept": ["좋소. 거래 성립이오.", "받겠소. 이 호의는 기억해 두겠소.", "나쁘지 않은 제안이오."],
		"duel": ["굳이 피를 보겠다면 말리지 않겠소.", "예의를 모르는구려. 던지시오.", "좋소. 주사위에 맡깁시다."],
		"win": ["이 바닥에서 오래 버티는 비결이오.", "조용히 챙기겠소.", "욕심낸 쪽이 지는 법이오."],
		"lose": ["다음 판에서 봅시다.", "오늘은 당신 몫이오. 오늘만.", "이 빚은 잊지 않겠소."],
		"win_upset": ["운도 실력이라 하더이다.", "불리한 판일수록 침착해야 하오."],
		"win_big": ["큰돈일수록 소리 없이 챙기는 거요."],
		"lose_big": ["비싼 수업료였소. 갚을 날이 올 거요."],
		"win_streak": ["오늘 밤은 일이 술술 풀리는구려.", "이기는 만큼 적도 늘어나는 법이오."],
		"lose_streak": ["오늘은 흐름이 영 좋지 않소.", "지는 날엔 말을 아끼는 게 좋소."],
		"offer_low": ["이걸 제안이라고 내민 거요?", "나를 우습게 보는구려.", "이 돈이면 차라리 주사위를 던지겠소."],
		"offer_mid": ["생각해 보겠소.", "모자라오. 조금만 더.", "애매한 숫자구려."],
		"offer_good": ["예의를 아는 사람이구려.", "이 정도면 악수할 만하오.", "좋은 제안이오."],
		"rematch_ahead": ["지난번엔 당신이 웃었소. 오늘은 다를 거요."],
		"rematch_behind": ["또 왔구려. 지난번처럼 조용히 끝냅시다."],
	},
	"Lola": {
		"propose": ["내 몫은 이만큼. 불만 있어?", "싫으면 주사위 굴리든가.", "이 판 키운 건 나야. 알지?"],
		"accept": ["흥, 이번만 봐줄게.", "좋아, 받을게. 빚진 거다?", "깔끔하네. 마음에 들어."],
		"duel": ["좋아, 한판 붙자.", "그 배짱, 얼마나 가나 볼까?", "후회해도 난 몰라."],
		"win": ["미안, 이 판은 내 거야.", "어머, 다 내 거네?", "손이 빨라야 먹는 거야."],
		"lose": ["흥, 두고 봐.", "오늘은 운이 안 따르네.", "이번만 져 준 거야."],
		"win_upset": ["불리하다고 누가 그래?", "숫자만 믿다간 이렇게 돼."],
		"win_big": ["이 정도는 돼야 밤샐 맛이 나지."],
		"lose_big": ["그 돈, 금방 찾으러 갈 거야."],
		"win_streak": ["오늘 밤은 내가 주인공이네.", "계속 이러면 미안해지는데?"],
		"lose_streak": ["오늘따라 왜 이래...", "슬슬 짜증 나려고 해."],
		"offer_low": ["장난해? 이걸 받으라고?", "푼돈 던져 놓고 생색은.", "나 싸게 보지 마."],
		"offer_mid": ["조금만 더 써 봐.", "고민되네. 그 정도로는 좀.", "아슬아슬한데?"],
		"offer_good": ["어머, 통 크네?", "이러면 할 말이 없지.", "좋아, 이런 거래 좋아해."],
		"rematch_ahead": ["지난번 일, 아직 안 잊었어. 오늘 갚아 줄게."],
		"rematch_behind": ["어머, 또 털리러 왔어?"],
	},
	"Mack": {
		"propose": ["반반. 깔끔하게 가자.", "계산해 봤다. 이게 맞는 숫자야.", "이 선 넘으면 장부에 적는다."],
		"accept": ["계산 끝. 받겠어.", "숫자가 맞네. 좋아.", "손해는 아니군."],
		"duel": ["그럼 숫자로 정리하자.", "결투. 장부엔 그렇게 적는다.", "좋아, 확률대로 가 보지."],
		"win": ["계산대로야.", "장부에 플러스 하나.", "숫자는 거짓말 안 해."],
		"lose": ["한 판 잃었을 뿐이다.", "계산 착오. 다시 맞춘다.", "적어 뒀다. 잊지 않아."],
		"win_upset": ["확률이 낮을수록 값이 비싸지.", "이런 날도 장부에 남는다."],
		"win_big": ["큰 숫자다. 기분 좋군."],
		"lose_big": ["이번 손실은 장부에 빨간 줄이야."],
		"win_streak": ["연승. 숫자가 붙고 있어.", "이 흐름, 계산에 넣어 둔다."],
		"lose_streak": ["연패라. 계산을 다시 해야겠군.", "숫자가 안 맞아. 이상하군."],
		"offer_low": ["숫자가 틀렸어. 다시 해.", "이건 거래가 아니라 모욕이야.", "그 돈이면 결투가 낫다."],
		"offer_mid": ["조금 모자라. 다시 계산해 봐.", "애매한 숫자군.", "흠. 따져 보는 중이야."],
		"offer_good": ["숫자가 맞네. 합리적이야.", "이 정도면 남는 장사지.", "좋아. 깔끔한 숫자야."],
		"rematch_ahead": ["장부에 네 이름이 빨간 줄로 남아 있어. 오늘 지운다."],
		"rematch_behind": ["우리 전적, 숫자가 다 말해 주지."],
	},
	"Dutch": {
		"propose": ["젊은이, 이쯤에서 타협하세.", "서로 체면은 세우고 가세나.", "이 정도면 공평하다고 보네."],
		"accept": ["허허, 좋네.", "받겠네. 자네 셈이 바르구먼.", "그 정도면 됐네."],
		"duel": ["늙은이를 얕보지 말게.", "허허, 주사위라. 오랜만이구먼.", "좋네. 한번 굴려 보세."],
		"win": ["늙은이가 아직 안 죽었네.", "경험이란 게 이런 걸세.", "서두르지 않으면 돈이 알아서 오네."],
		"lose": ["나이 먹어도 주사위는 어렵구먼.", "허허, 내가 졌네.", "젊은 손이 빠르구먼."],
		"win_upset": ["오래 앉아 있으면 이런 날도 오네.", "확률은 젊은이들이나 믿는 걸세."],
		"win_big": ["이런 판은 젊을 적 이후 처음일세."],
		"lose_big": ["허허, 큰 수업료를 냈구먼."],
		"win_streak": ["오늘은 패가 술술 풀리는구먼.", "늙은이 운이 아직 남았나 보네."],
		"lose_streak": ["오늘은 영 안 풀리는구먼.", "쉬어 갈 때를 아는 게 노름의 기본일세."],
		"offer_low": ["자네, 늙은이를 놀리는 겐가?", "이건 제안이 아니라 동냥일세.", "허허, 그 돈이면 주사위를 굴리겠네."],
		"offer_mid": ["조금만 더 쓰게.", "고민되는구먼.", "나쁘진 않네만, 아쉽네."],
		"offer_good": ["허허, 자네 셈이 바르구먼.", "이 정도면 웃으며 받겠네.", "젊은 사람이 예의를 아네."],
		"rematch_ahead": ["자네한테 진 빚, 오늘은 갚아야겠네."],
		"rematch_behind": ["허허, 또 왔구먼. 늙은이 용돈 주러 왔나?"],
	},
	"Rosie": {
		"propose": ["우리 사이좋게 나눠요, 네?", "이 정도면 다들 웃을 수 있잖아요.", "싸울 필요 없어요. 이걸로 해요."],
		"accept": ["후후, 고마워요.", "좋아요. 깔끔하네요.", "이런 거래라면 언제든 환영이에요."],
		"duel": ["어머, 승부를 원해요?", "후회 안 할 자신 있어요?", "좋아요. 대신 울지 말아요."],
		"win": ["행운의 여신이 저랑 놀고 싶은가 봐요.", "미안해요, 제가 가져갈게요.", "후후, 잘 먹을게요."],
		"lose": ["아쉽네요. 다음엔 제가 웃을게요.", "어머, 졌네요.", "이번 건 기억해 둘게요."],
		"win_upset": ["불리하다고 다 지는 건 아니에요.", "후후, 놀랐어요?"],
		"win_big": ["이 정도면 오늘 밤 노래값은 충분하네요."],
		"lose_big": ["이건 좀 아프네요."],
		"win_streak": ["오늘 밤은 무대가 제 거네요.", "계속 이기니까 미안해지네요."],
		"lose_streak": ["오늘은 박자가 안 맞네요.", "연달아 지니까 웃음이 안 나오네요."],
		"offer_low": ["어머, 농담이죠?", "저를 너무 싸게 보시네요.", "이 돈이면 주사위가 낫겠어요."],
		"offer_mid": ["조금만 더 써 줄래요?", "고민되네요.", "나쁘진 않은데, 아쉬워요."],
		"offer_good": ["어머, 통이 크시네요.", "이런 제안은 거절 못 하죠.", "좋아요. 신사시네요."],
		"rematch_ahead": ["지난번엔 제가 졌죠. 오늘은 제 무대예요."],
		"rematch_behind": ["또 만났네요. 이번에도 제가 웃을 거예요."],
	},
	"Sal": {
		"propose": ["내 몫은 챙겨야지.", "이 정도면 서로 손해 없어.", "소문나기 싫으면 받아 둬."],
		"accept": ["됐어, 받는다.", "좋아, 이번엔 넘어가 주지.", "깔끔하네. 거래 끝."],
		"duel": ["거리식으로 가자.", "좋아, 굴려 봐.", "말로 안 되면 주사위지."],
		"win": ["이게 거리의 법칙이야.", "받을 건 받아야지.", "정보가 돈이라니까."],
		"lose": ["빚은 갚아 주지.", "쳇, 이번엔 네가 이겼다.", "이 얘긴 소문 안 낼게. 이번만."],
		"win_upset": ["이 바닥에서 확률은 참고만 하는 거야.", "놀랐지? 나도 놀랐어."],
		"win_big": ["이 정도면 한 달은 입 다물고 살겠네."],
		"lose_big": ["이 돈이면 정보 열 개는 샀을 텐데."],
		"win_streak": ["오늘 밤 소문의 주인공은 나네.", "이 정도면 다들 내 얘기 하겠는데."],
		"lose_streak": ["오늘은 정보가 다 틀리네.", "쳇, 연달아 털리는군."],
		"offer_low": ["이 돈 받고 입 다물라고?", "어이, 장난하냐?", "푼돈이네. 주사위로 가자."],
		"offer_mid": ["흠, 좀 짠데.", "조금만 더 얹어 봐.", "애매하네. 생각 좀 하자."],
		"offer_good": ["말이 통하네.", "좋아, 이런 거래면 환영이지.", "후하네. 기억해 둘게."],
		"rematch_ahead": ["너한테 털린 얘기, 거리에 다 퍼졌어. 오늘 되갚는다."],
		"rematch_behind": ["또 왔네. 내 단골 지갑."],
	},
	"Nico": {
		"propose": ["이 정도면 괜찮지?", "반씩 나누자! 공평하잖아.", "에이, 받아 줘. 응?"],
		"accept": ["좋아, 받을게!", "와, 이거면 됐어.", "거래 성립!"],
		"duel": ["재밌겠는데? 가 보자!", "주사위다! 기다렸어!", "좋아, 한번 굴려 보자!"],
		"win": ["오늘 감이 좋은데?", "운이 따라 주네!", "봤어? 내가 이겼어!"],
		"lose": ["에이, 다시 하자!", "아깝다! 거의 이겼는데.", "괜찮아, 다음 판이 있어."],
		"win_upset": ["불리해도 될 땐 되는 거야!", "말도 안 돼, 이겼어!"],
		"win_big": ["와, 이게 다 내 거야?"],
		"lose_big": ["그 돈, 다 날린 거야?"],
		"win_streak": ["또 이겼어! 오늘 무슨 날이야?", "감이 계속 와!"],
		"lose_streak": ["오늘 왜 이렇게 안 풀려...", "또 졌어? 이건 말이 안 돼."],
		"offer_low": ["에이, 이건 너무하잖아.", "나 신참이라고 무시해?", "이거면 주사위가 낫지!"],
		"offer_mid": ["조금만 더 주면 안 돼?", "음, 고민되네.", "애매한데..."],
		"offer_good": ["와, 진짜? 좋아!", "통 크다! 받을게.", "이런 거래면 매일 하고 싶다."],
		"rematch_ahead": ["이번엔 진짜 이길 거야! 연습 많이 했어!"],
		"rematch_behind": ["또 나랑 하는 거야? 좋아, 오늘도 이긴다!"],
	},
}

const SCENES := {
	"intro": {
		"CONSERVATIVE": ["오늘 밤 판돈은 모두 {total}. 서두를 것 없소.", "무리하지 않는 게 오래 가는 법이오.", "경찰 카드를 조심하시오. 단속이 제일 무섭소.", "술집 여섯 곳, 판돈 {total}. 천천히 나눠 먹읍시다."],
		"AGGRESSIVE": ["판돈 {total}? 전부 내 주머니로 들어갈 돈이야.", "잔말 말고 카드나 내. 오늘 밤은 내가 접수한다.", "겁나면 지금 일어나. 주사위는 자비가 없거든.", "협상? 난 결투가 더 좋아."],
		"OPPORTUNIST": ["좋은 밤이야. 판돈은 모두 {total}. 기회는 어디서든 생기지.", "손해 볼 장사는 안 해. 서로 좋게 가자고.", "다들 몰리는 술집은 피하는 게 상책이지.", "숫자는 거짓말을 안 해. 오늘 밤도 계산대로 가지."],
	},
	"final_lead": {
		"CONSERVATIVE": ["{gap} 앞서 있소. 차분히 마무리하겠소.", "마지막 라운드요. 이대로만 끝나면 좋겠소."],
		"AGGRESSIVE": ["차이는 {gap}. 따라올 수 있으면 따라와 봐!", "마지막 판이다. 이 자리는 아무도 못 뺏어."],
		"OPPORTUNIST": ["{gap} 차이로 1등. 막판엔 숫자가 전부야.", "마지막 라운드. 지킬 건 지키고, 먹을 건 먹고."],
	},
	"final_chase": {
		"CONSERVATIVE": ["1등은 {leader}, 차이는 {gap}. 마지막에 뒤집히는 일도 흔하오.", "아직 끝난 게 아니오. 술집 하나면 충분하오."],
		"AGGRESSIVE": ["1등이 {leader}? 마지막 판에 다 뺏어 주지.", "{gap} 차이? 결투 한 번이면 끝나는 숫자야!"],
		"OPPORTUNIST": ["차이는 {gap}. 한 판이면 뒤집히는 숫자야.", "{leader}, 막판에 방심하면 큰일 나지."],
	},
	"final_even": {
		"CONSERVATIVE": ["다들 엇비슷하니 술집 하나가 승부를 가르겠소."],
		"AGGRESSIVE": ["막상막하라고? 이번 판에 끝장을 내 주지!"],
		"OPPORTUNIST": ["숫자가 다 비슷해. 막판 한 수가 전부야."],
	},
	"duel_win": {
		"CONSERVATIVE": ["{bar}, 판돈 {pot}. 미안하게 됐소.", "운이 따라 줬구려. 조용히 챙기겠소."],
		"AGGRESSIVE": ["판돈 {pot}, 내 거다! 주사위도 내 편이군.", "봤지? 이게 실력이야!"],
		"OPPORTUNIST": ["{bar} 판은 내가 가져가지. 타이밍이 좋았어.", "확률은 확률일 뿐. 판돈 {pot}, 잘 받겠어."],
	},
	"duel_lose": {
		"CONSERVATIVE": ["판돈 {pot}. 놓쳤구려. 인정하겠소.", "역시 결투는 하는 게 아니었소."],
		"AGGRESSIVE": ["젠장! 판돈 {pot}, 날아가 버렸어!", "다음엔 어림없어! 두고 봐!"],
		"OPPORTUNIST": ["{bar}에서 계산 착오였나.", "판돈 {pot}짜리 수업료라. 비싸군."],
	},
	"react": {
		"CONSERVATIVE": ["판돈 {pot}짜리 결투라니, 무서운 승부구려.", "저런 판은 피하는 게 상책이오."],
		"AGGRESSIVE": ["판돈 {pot}! 이제 판세가 바뀌겠는데?", "하하, 볼만했어! 다음은 내 차례야."],
		"OPPORTUNIST": ["판돈 {pot}, 주인이 바뀌었군. 판세가 바뀌겠어.", "저 돈이 어디로 흐를지 지켜보자고."],
	},
	"raided": {
		"CONSERVATIVE": ["단속이라니. {bar} 판돈 {pot}, 통째로 뺏겼구려.", "경찰 카드를 그렇게 쓰는구려. 기억해 두겠소."],
		"AGGRESSIVE": ["경찰을 불러? {bar}에서 이렇게 나온다 이거지!", "다음엔 각오해. 나도 경찰 카드 있어."],
		"OPPORTUNIST": ["경찰 카드라. 판돈 {pot}짜리 한 수 배웠군.", "{bar} 판을 키운 건 나였는데. 계산 착오야."],
	},
	"raiding": {
		"CONSERVATIVE": ["미안하오, 법은 법이오. {bar}, 단속이오.", "도박꾼이 모이는 곳엔 경찰이 오기 마련이오."],
		"AGGRESSIVE": ["하하, {bar} 단속이다! 판돈 {pot}, 내가 접수하지.", "판을 키워 줘서 고마워."],
		"OPPORTUNIST": ["{bar}에 도박꾼이 몰릴 줄 알았지.", "판돈 {pot}, 깔끔하게 회수하겠어."],
	},
	"lead": {
		"CONSERVATIVE": ["1등이라. 아직 갈 길이 멀소.", "선두는 지키는 게 더 어렵소."],
		"AGGRESSIVE": ["신입이 1등이라고? 웃기지 마!", "그 자리, 오래 못 갈 거다."],
		"OPPORTUNIST": ["선두가 바뀌었군. 이제 다들 너를 노릴 거야.", "1등은 과녁이 되는 법이지."],
	},
	"end_win": {
		"CONSERVATIVE": ["최종 {pot}. 꾸준함이 이긴다는 걸 보여 줬구려.", "좋은 승부였소. 다음에 또 봅시다."],
		"AGGRESSIVE": ["최종 {pot}! 당연한 결과지!", "다들 수고했어. 내가 제일 잘했지만."],
		"OPPORTUNIST": ["최종 {pot}. 끝까지 기회를 노린 보람이 있군.", "이번 판은 내가 가져가지."],
	},
	"end_lose": {
		"CONSERVATIVE": ["훌륭한 승부였소, {leader}. 축하하오.", "다음 판에서는 지지 않겠소."],
		"AGGRESSIVE": ["한 판 더 해! 이대로는 못 끝내!", "{leader}, 다음엔 가만 안 둬."],
		"OPPORTUNIST": ["아쉽지만 배운 게 있었어.", "{leader}, 다음 판은 좀 더 영리하게 해 보지."],
	},
}

const SCENES_BY_NAME := {
	"Vito": {
		"intro": ["처음 보는 얼굴이구려. 욕심만 안 부리면 오래 앉아 있을 거요.", "오늘 밤 판돈은 {total}. 서두를 것 없소."],
		"final_lead": ["{gap} 앞서 있소. 이대로 마무리합시다.", "마지막 판이오. 실수만 없으면 되오."],
		"final_chase": ["{leader}, 아직 한 판이 남았소.", "차이는 {gap}. 뒤집지 못할 숫자는 아니오."],
		"final_even": ["다들 엇비슷하구려. 마지막 술집 하나가 가를 거요."],
		"duel_win": ["{bar} 판돈 {pot}, 잘 받겠소.", "덤빈 쪽이 값을 치르는 법이오."],
		"duel_lose": ["판돈 {pot}. 이번엔 인정하겠소.", "주사위가 당신 편이었구려."],
		"react": ["판돈 {pot}짜리 결투라. 피곤한 일이오.", "저런 판에는 끼지 않는 게 상책이오."],
		"raided": ["{bar} 판을 경찰에 넘기다니. 이 일은 기억하겠소.", "경찰을 부를 줄도 아는구려."],
		"raiding": ["미안하게 됐소. {bar}, 단속이오.", "판이 커지면 경찰이 오는 법이오."],
		"lead": ["1등이라. 그 자리는 지키기가 더 어렵소.", "조심하시오. 이제 모두 당신을 볼 거요."],
		"end_win": ["최종 {pot}. 서두르지 않은 덕이오.", "좋은 승부였소. 다음에 또 봅시다."],
		"end_lose": ["축하하오, {leader}. 오늘은 당신 밤이오.", "이번 판은 내주겠소. 다음은 모르오."],
	},
	"Lola": {
		"intro": ["어머, 새 얼굴이네? 오늘 밤 재밌겠다.", "판돈 {total}. 제일 큰 데는 내가 찜했어."],
		"final_lead": ["{gap} 차이. 따라올 수 있으면 와 봐.", "마지막 판이네. 이 자리는 안 내줘."],
		"final_chase": ["{leader}, 마지막에 웃는 사람은 따로 있어.", "{gap} 차이? 한 판이면 뒤집혀."],
		"final_even": ["다들 비슷하네? 그럼 배짱 싸움이지."],
		"duel_win": ["미안, 이 판돈은 내 거야.", "{bar}에선 내가 주인이야."],
		"duel_lose": ["판돈 {pot}. 다음엔 내가 가져간다.", "흥, 운 좋은 줄 알아."],
		"react": ["판돈 {pot}! 구경할 맛 나네.", "저기 낄 걸 그랬나?"],
		"raided": ["경찰을 불러? {bar}에서 이렇게 나온다 이거지.", "좋아, 나도 경찰 카드 있어."],
		"raiding": ["미안, {bar}에 경찰 보낸 거 나야.", "판 키워 줘서 고마워."],
		"lead": ["어머, 1등? 귀엽네. 오래 가나 보자.", "그 자리, 곧 내가 가져갈 거야."],
		"end_win": ["최종 {pot}. 다들 수고했어.", "오늘 밤 주인공은 나였네."],
		"end_lose": ["축하해, {leader}. 다음엔 안 봐줘.", "흥, 오늘만 양보한 거야."],
	},
	"Mack": {
		"intro": ["계산은 간단해. 많이 먹는 사람이 이긴다.", "판돈 {total}. 전부 장부에 적어 둘 거야."],
		"final_lead": ["{gap} 앞서 있다. 지키기만 하면 돼.", "마지막 라운드. 숫자만 지키면 끝이야."],
		"final_chase": ["{gap} 차이. 한 판이면 뒤집히는 숫자다.", "{leader}, 아직 정산 안 끝났어."],
		"final_even": ["숫자가 다 비슷해. 막판 한 수가 전부야."],
		"duel_win": ["판돈 {pot}. 정산 끝.", "{bar} 판은 내 장부로 간다."],
		"duel_lose": ["판돈 {pot}. 계산이 틀렸군.", "이 숫자, 기억해 둔다."],
		"react": ["판돈 {pot}, 주인이 바뀌었군.", "저 돈이 어디로 가나 보자."],
		"raided": ["경찰이라. 판돈 {pot}짜리 한 수 배웠다.", "{bar} 판을 키운 건 난데. 계산 착오야."],
		"raiding": ["{bar}에 몰릴 줄 알았지. 회수한다.", "판돈 {pot}, 깔끔하게 회수."],
		"lead": ["1등은 과녁이 되는 법이야.", "선두 교체라. 장부에 적어 둔다."],
		"end_win": ["최종 {pot}. 계산대로 끝났군.", "정산 끝. 내가 제일 많아."],
		"end_lose": ["{leader}, 숫자는 인정하지.", "이번 장부는 졌다. 다음 장부가 있어."],
	},
	"Dutch": {
		"intro": ["허허, 젊은이. 이 늙은이도 아직 판을 읽을 줄 안다네.", "오늘 판돈은 {total}일세. 천천히 가세."],
		"final_lead": ["{gap} 앞섰구먼. 이대로만 가세.", "마지막 판일세. 욕심내면 그르치네."],
		"final_chase": ["{leader}, 마지막 판은 아무도 모르는 걸세.", "{gap} 차이라. 아직 해볼 만하네."],
		"final_even": ["다들 엇비슷하구먼. 마지막 술집 하나가 가르겠네."],
		"duel_win": ["판돈 {pot}, 잘 받겠네.", "허허, 늙은 손도 아직 쓸 만하네."],
		"duel_lose": ["졌네. 판돈 {pot}, 가져가게.", "젊은 운은 못 당하겠구먼."],
		"react": ["판돈 {pot}짜리 결투라. 심장에 안 좋구먼.", "저런 판은 구경이 제일일세."],
		"raided": ["경찰을 부르다니, 자네도 독하구먼.", "{bar} 판을 날렸네. 이 늙은이가 방심했네."],
		"raiding": ["미안하네. {bar}엔 경찰을 보냈네.", "판이 커지면 경찰이 오는 법일세."],
		"lead": ["자네가 1등이라. 앞으로가 더 어렵네.", "허허, 젊은 사람이 빠르구먼."],
		"end_win": ["최종 {pot}. 늙은이가 오늘은 웃는구먼.", "좋은 판이었네. 다들 고생했네."],
		"end_lose": ["허허, 늙은이가 졌구먼. 축하하네.", "{leader}, 오늘 밤은 자네 거일세."],
	},
	"Rosie": {
		"intro": ["후후, 오늘 밤 행운의 여신은 누구 편일까요?", "판돈 {total}. 다들 사이좋게 해요, 네?"],
		"final_lead": ["{gap} 앞섰네요. 이대로 끝내 줘요.", "마지막 곡이네요. 끝까지 제 무대예요."],
		"final_chase": ["{leader}, 마지막에 웃는 게 진짜예요.", "{gap} 차이요? 금방 따라잡을게요."],
		"final_even": ["다들 비슷하네요. 마지막 한 판이 전부예요."],
		"duel_win": ["미안해요, 판돈 {pot} 잘 받을게요.", "주사위도 제 편이네요."],
		"duel_lose": ["판돈 {pot}. 아까워라.", "축하해요. 이번엔 제가 졌어요."],
		"react": ["어머, 판돈 {pot}짜리 결투라니.", "보는 제가 다 떨리네요."],
		"raided": ["경찰을 부르다니, 너무하네요.", "{bar} 판을 날렸네요. 기억해 둘게요."],
		"raiding": ["미안해요, {bar} 신고는 제가 했어요.", "판이 너무 커 보여서요. 후후."],
		"lead": ["어머, 1등이에요? 오래가면 좋겠네요.", "이제 다들 당신을 볼 거예요."],
		"end_win": ["최종 {pot}. 오늘 밤은 제 무대였네요.", "다들 고마워요. 즐거웠어요."],
		"end_lose": ["축하해요, {leader}. 다음엔 제가 이길게요.", "아쉽지만 좋은 밤이었어요."],
	},
	"Sal": {
		"intro": ["이 거리 정보는 내가 다 꿰고 있지. 조심해.", "판돈 {total}. 어디가 뜨거운지는 나만 알지."],
		"final_lead": ["{gap} 앞서 있어. 이 정도면 안전하지.", "마지막 판이야. 몸 사릴 때지."],
		"final_chase": ["{leader}, 막판에 방심하면 큰일 나.", "{gap} 차이? 소문 하나면 뒤집혀."],
		"final_even": ["다들 비슷하네. 이제 정보 싸움이야."],
		"duel_win": ["판돈 {pot}, 잘 받을게.", "{bar}에선 내 정보가 맞았지."],
		"duel_lose": ["쳇, 판돈 {pot} 날렸네.", "이번엔 정보가 틀렸어."],
		"react": ["판돈 {pot}! 내일 아침 소문 하나 났네.", "저 결투, 거리에 금방 퍼지겠군."],
		"raided": ["정보원한테 경찰을 보내? 웃기네.", "{bar} 판을 날렸네. 이건 갚는다."],
		"raiding": ["{bar}에 도박꾼 몰린다는 정보가 있었거든.", "미안, 경찰한테 귀띔했어."],
		"lead": ["신입이 1등이라고? 소문 퍼지겠네.", "1등은 과녁이야. 조심해."],
		"end_win": ["최종 {pot}. 정보가 돈이라니까.", "이번 판은 내 거야."],
		"end_lose": ["{leader}, 오늘 밤 소문의 주인공은 너야.", "졌어. 그래도 정보는 남았지."],
	},
	"Nico": {
		"intro": ["오, 새 상대! 오늘 감이 좋은데?", "판돈 {total}? 다 따 갈 거야!"],
		"final_lead": ["{gap} 앞서 있어! 이대로만 가자!", "마지막 판! 떨리는데?"],
		"final_chase": ["{leader}, 마지막 판은 몰라!", "{gap} 차이? 한 판이면 돼!"],
		"final_even": ["다 비슷해! 마지막 판이 진짜다!"],
		"duel_win": ["판돈 {pot}! 오늘 감 좋다고 했지?", "이겼다! {bar} 판돈은 내 거야!"],
		"duel_lose": ["판돈 {pot}... 아깝다.", "졌어. 근데 재밌었어!"],
		"react": ["판돈 {pot}! 저거 봤어?", "와, 나도 저런 판 해 보고 싶다."],
		"raided": ["경찰?! 그런 게 어딨어!", "{bar} 판 다 날렸잖아..."],
		"raiding": ["미안! {bar}엔 경찰 보냈어.", "판이 너무 커 보였거든!"],
		"lead": ["1등? 대단한데! 금방 따라잡을게.", "와, 1등이네. 나도 질 수 없지."],
		"end_win": ["최종 {pot}! 이겼다!", "오늘 밤 최고야!"],
		"end_lose": ["{leader}, 축하해! 다음엔 내가 이긴다.", "아쉽다! 한 판 더 하자!"],
	},
}
# --- generated:end


static func info(personality) -> Dictionary:
	var key := str(personality) if personality != null else ""
	var d: Dictionary = INFO.get(key, {"label": "", "short": "", "blurb": ""})
	if d["label"] == "":
		return {"label": "", "short": "", "blurb": "", "lines": {}}
	# the words a player reads, in the chosen language (the lines are translated where they are picked)
	return {"label": T.t(d["label"]), "short": T.t(d["short"]), "blurb": T.t(d["blurb"]), "lines": PERS_LINES.get(key, {})}


## One spoken line for `situation`; `seed_n` picks it deterministically (no randomness: the same event always gets the same line).
static func line(personality, situation: String, seed_n: int) -> String:
	var lines: Dictionary = info(personality)["lines"]
	var list: Array = lines.get(situation, [])
	if list.is_empty() and "_" in situation:
		list = lines.get(situation.get_slice("_", 0), [])       # "win_upset" falls back to "win"
	if list.is_empty():
		return ""
	return T.t(str(list[absi(seed_n) % list.size()]))


## Per-character lines (BY_NAME, generated above) win over the personality lines, so the seven characters keep their own voice.


## Signature tactical tells per rival (matched to ai/ai.gd CHARACTER_BIAS) so solo players can read & counter-play them.
const TELL_BY_NAME := {
	"Vito": "단속 선호 · 협상에 강경함",
	"Lola": "최고 판돈 집중 · 결투는 피하는 편",
	"Mack": "원한 시 결투 집착 · 큰 눈 선호",
	"Dutch": "중형 술집 빈집 털이 선호",
	"Rosie": "평화 합의 선호 · 안정적 분배",
	"Sal": "딜러일 때 공격적 · 단속 경계",
	"Nico": "하이리스크 올인 성향",
}


static func tell_for(name: String, personality) -> String:
	if TELL_BY_NAME.has(name):
		return T.t(str(TELL_BY_NAME[name]))
	return str(info(personality).get("blurb", ""))


## `line()` for a named character: a name-specific line if there is one, otherwise the personality's line.
static func line_for(name: String, personality, situation: String, seed_n: int) -> String:
	var by: Dictionary = BY_NAME.get(name, {})
	var list: Array = by.get(situation, [])
	if list.is_empty() and "_" in situation:
		list = by.get(situation.get_slice("_", 0), [])          # "win_upset" falls back to the character's own "win"
	if not list.is_empty():
		return T.t(str(list[absi(seed_n) % list.size()]))
	if not by.is_empty():
		return ""                                               # never borrow another voice's line
	return line(personality, situation, seed_n)


## ---------------------------------------------------------------- streaks: the same event reads differently the third time
## A character remembers its own run of duel wins (+) and losses (-) in this game; a plain "win"/"lose" after another one
## becomes "win_streak"/"lose_streak". Presentation only. Reset when a game begins (ui/game_screen.gd).
static var _runs := {}


static func reset_runs() -> void:
	_runs.clear()


static func mood(name: String, situation: String) -> String:
	var r: int = int(_runs.get(name, 0))
	if situation.begins_with("win"):
		r = r + 1 if r > 0 else 1
	elif situation.begins_with("lose"):
		r = r - 1 if r < 0 else -1
	else:
		return situation
	_runs[name] = r
	if situation == "win" and r >= 2:
		return "win_streak"
	if situation == "lose" and r <= -2:
		return "lose_streak"
	return situation


## ---------------------------------------------------------------- Phase 25: scenes that know what happened
## Templates per scene kind and personality. Placeholders come from the moment itself (never hidden information):
##   {total} money in the whole game · {bar} venue · {pot} amount at stake · {gap} lead in money · {leader} who leads
## A per-name entry (SCENES_BY_NAME) wins over the personality, so the seven characters keep their own voice.
## SCENES (by personality) and SCENES_BY_NAME are generated above.

## a short title over each scene: where we are, what is at stake
const SCENE_TITLES := {
	"intro": "ROUND 1 · 오늘 밤의 테이블", "final": "FINAL ROUND · 마지막 라운드", "duel": "결투 · {bar} · {pot}",
	"raid": "단속 · {bar} · {pot}", "lead": "선두 교체", "end": "게임 종료",
}


## A filled-in line for `kind`. `seed_n` picks the line deterministically; `ctx` fills the placeholders.
static func scene_text(kind: String, name: String, personality, seed_n: int, ctx: Dictionary = {}) -> String:
	# a named character speaks only in its own voice; a seat with no voice of its own speaks by its personality
	var pool: Array = []
	if SCENES_BY_NAME.has(name):
		pool.append_array(SCENES_BY_NAME[name].get(kind, []))
	else:
		pool.append_array(SCENES.get(kind, {}).get(str(personality) if personality != null else "", []))
	# only lines whose blanks this moment can fill (a scene without a venue never shows "{bar}")
	pool = pool.filter(func(t): return not ("{" in str(t).format(ctx)))
	if pool.is_empty():
		return ""
	var t := T.t(str(pool[absi(seed_n) % pool.size()]))         # the template is translated, then filled
	return t.format(ctx)


static func scene_title(kind: String, ctx: Dictionary = {}) -> String:
	var t := T.t(str(SCENE_TITLES.get(kind, ""))).format(ctx)
	if "{" in t:
		t = t.get_slice(" · ", 0)          # a blank this moment cannot fill: keep the part that it can
	return t


## Situation to emotion mapping for live portrait expressions
static func emotion_for(situation: String, personality: String = "") -> String:
	match situation:
		"win", "win_big", "win_upset", "win_streak", "duel_win", "end_win", "raiding", "offer_good":
			return "TRIUMPHANT"
		"lose", "lose_big", "lose_streak", "duel_lose", "raided":
			return "ANGRY" if personality == "AGGRESSIVE" else "DEFEATED"
		"offer_low":
			return "ANGRY"
		"offer_mid":
			return "NERVOUS"
		"propose", "lead":
			return "CONFIDENT"
		"duel", "react", "final":
			return "CONFIDENT" if personality == "AGGRESSIVE" else "NERVOUS"
		"accept", "intro":
			return "NEUTRAL"
		_:
			return "NEUTRAL"

