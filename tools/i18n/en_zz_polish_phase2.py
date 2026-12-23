# -*- coding: utf-8 -*-
# v14 Phase 2: heat ladder, boss promise, contraband, recommended table sizes
T = {
    "라이벌의 협상이 날카로워져요": "Rivals bargain like experts",
    "암시장 진열이 3칸으로 줄어요": "The Black Market shows only 3 relics",
    "보스 결투 점수 +1 · 반칙 위력 ×1.5": "Boss duel score +1 · tricks ×1.5",
    "라이벌 전원이 고수처럼 판단해요": "Every rival thinks like an expert",
    "보스 결투 점수 +2 · 반칙 위력 ×2": "Boss duel score +2 · tricks ×2",
    "유물 결투 보너스 합계 최대 +3": "Relic duel bonuses: +3 max in total",
    "이번 라운드 공작 완료": "One job per round: done",
    "[보스 예고] %s 님이 반드시 %s에 와요 · 결투나 단속으로 꺾으면 +%s, 다음 라운드 반칙 차단": "[Boss] %s WILL be at %s · beat them in a duel or raid for +%s and no cheating next round",
    "권장": "Best",
    "파티": "Party",
    "술집 4곳 · 권장 인원 · 한 수 한 수가 결과를 크게 바꾸는 테이블": "4 venues · recommended · every move swings the game",
    "술집 6곳 · 권장 인원 · 눈치싸움과 결투가 균형 잡힌 정통 테이블": "6 venues · recommended · mind games and duels in balance",
    "술집 6곳 · 파티 테이블 · 사람이 많아 결과에 운의 비중이 커요": "6 venues · party table · with this many players, luck weighs more",
}
T.update({
    "자세히 보기  ▼": "More detail  ▼",
    "입문 1판째 · 유물만 · 다음 판에 호외가 열려요": "Intro run 1 · relics only · Extras open next run",
    "입문 2판째 · 유물과 호외 · 다음 판에 보스가 와요": "Intro run 2 · relics and Extras · the boss arrives next run",
    "모든 규칙 켜짐 ✓": "All rules on ✓",
    "모든 규칙으로 시작": "Start with all rules",
    "라이벌 성향 · 최근 4라운드 공개 기록 · 아이콘 = 지난 판 행선지": "Rival habits · last 4 rounds, public · icon = where they went last round",
})
T.update({
    "이 기기에만 저장되는 익명 플레이 기록이에요. 이름 없이 판별 숫자만 남고, 어디로도 보내지 않아요.": "An anonymous play log kept on this device only: numbers per game, no names, never sent anywhere.",
    "한 번 더 누르면 지워요": "Press again to delete",
    "플레이 기록 %d판 · 지우기": "Play log: %d games · delete",
})

# v18 (optimization phase 2): frame settings
T.update({
    "자동": "Auto",
    "수직 동기화": "VSync",
    "켜기": "On",
    "끄기": "Off",
    "자동은 기기에 맞춰 골라요. 균형(60fps)·핸드헬드(40fps)·배터리(30fps+대기 시 절전)로 발열과 배터리를 조절해요. 수직 동기화를 끄면 화면 주사율에 맞춘 상한이 걸려요.":
        "Auto picks for your device. Balanced (60 fps), Handheld (40 fps) and Battery (30 fps + idle sleep) trade smoothness for heat and battery. With VSync off, the frame rate is capped at your screen's refresh rate.",
})

# v19 (optimization phase 3): input prompts
T.update({
    "아래 버튼": "Bottom button",
    "오른쪽 버튼": "Right button",
    "왼쪽 버튼": "Left button",
    "위 버튼": "Top button",
    "시작 버튼": "Start button",
    "선택 버튼": "Select button",
    "왼쪽·오른쪽 어깨 버튼": "Left / right shoulder",
    "왼쪽 트리거": "Left trigger",
    "방향 버튼": "D-pad",
    "오른쪽 스틱": "Right stick",
    "마우스 휠": "Mouse wheel",
    "탭 누르기": "Tap a tab",
    "누르고 있기": "Press and hold",
    "끌어서 넘기기": "Drag to scroll",
    "만들기": "Create",
    "슬라이더 · %s ±$5,000 · [Enter] 확정": "Slider · %s ±$5,000 · [Enter] to confirm",
})

# v22: in-game screen (stage preview, PLAY note, rank)
T.update({
    "카드를 고르세요": "Choose a card",
    "제출 %d / %d · ★ = 가장 큰 판돈": "Played %d / %d · ★ = biggest pot",
    "이 카드를 내면": "Play this card to",
    "현재 판돈": "pot now",
    "도박꾼을 쫓아내고 판돈 차지 · 없으면 그대로": "Chase the gamblers out and take the pot · none there: nothing happens",
    "혼자면 전부 · 여럿이면 협상": "Alone: all of it · with others: negotiate",
    "%d위": "#%d",
    "단속 → %s": "RAID → %s",
    "모두 제출 완료": "All players ready",
})
T.update({
    "단속 허탕": "Raid busted",
    "판돈 %s 유지": "Pot stays %s",
})
T.update({
    "제출 %d / %d": "Played %d / %d",
})
T.update({
    "경찰청장": "Police Commissioner",
    "누적 경찰 단속 10번": "Call 10 police raids in total",
    "주사위의 신": "Dice God",
    "누적 결투 15승": "Win 15 duels in total",
    "숙적": "Nemesis",
    "같은 상대보다 높은 순위로 5번 끝내기": "Finish above the same rival 5 times",
    "밤거리의 주인": "Owner of the Night",
    "단골 7명 모두를 한 번 이상 순위로 앞서기": "Finish above each of the 7 regulars at least once",
    "에메랄드": "Emerald",
    "사파이어": "Sapphire",
    "크림슨": "Crimson",
    "금박": "Gilded",
    "라이벌 전적": "Rivals",
    "아직 만나지 않았어요": "Not met yet",
    "%d판 · 앞섬 %d · 뒤짐 %d": "%d games · ahead %d · behind %d",
    "카드 뒷면": "Card backs",
    "사용 중": "In use",
    "잠김": "Locked",
})
T.update({
    "내 유물 보기": "My relics",
    "내 유물 %d": "My relics %d",
    "이 유물을 살까요?": "Buy this relic?",
    "가격": "Price",
    "지금": "Now",
    "구매 후": "After",
    "그만두기": "Not now",
    "사기 · %s": "Buy · %s",
    "내 유물  %d / %d": "My relics  %d / %d",
    "아직 유물이 없어요. 라운드가 끝나면 열리는 암시장에서 살 수 있어요.": "No relics yet. Buy them in the black market that opens after each round.",
    "이번 게임 유물 수익 합계 +%s": "Relic earnings this game +%s",
    "%d번 발동": "Triggered %d×",
    "내 차례 · 딜러": "Your move · Dealer",
    "추가 머니카드 %s — 술집 하나를 누르세요": "Extra money card %s — tap a venue",
    "술집을 누르세요": "Tap a venue",
})
T.update({
    "단속 %d · 큰판 %d/%d": "Raids %d · top %d/%d",
    "라이벌 성향 (공개 기록)": "Rival habits (public)",
    "지난 판": "Last round",
    "남은 머니카드": "Money cards left",
    "머니카드": "Money cards",
    "남은 머니카드 %d장 · 라운드마다 %d장씩 술집에 깔려요": "%d money cards left · %d are dealt to the venues each round",
    "%d라운드 남음": "%d rounds left",
    "%d 남음": "%d left",
    "라운드 %d / %d · 이번 라운드 뒤 %d라운드 남음": "Round %d / %d · %d more after this one",
    "딜러 추가": "Dealer extra",
    "이번 라운드": "This round",
    "이 술집에 깔린 머니카드 %d장 · 합계 %s": "%d money cards on this venue · total %s",
    "지금은 비어 있어요. 다음 라운드에 머니카드가 깔려요.": "Empty for now. Money cards are dealt next round.",
    "%d장은 지난 라운드부터 쌓인 돈이에요 (아무도 못 가져감)": "%d of them carried over from earlier rounds (nobody took them)",
    "이 술집 카드 (도박꾼 · 경찰)": "This venue's cards (gamblers · police)",
    "덱에 남은 머니카드 %d장 · 라운드마다 %d장": "%d money cards left in the deck · %d per round",
    "이번이 마지막 라운드": "this is the last round",
    "이번 라운드 뒤 %d라운드": "%d more rounds after this one",
})
T.update({
    "무료 데모 · 정식 버전은 스팀에서": "Free demo · full game on Steam",
    "정식 버전": "Full game",
    "데모: 1막 + 보스의 밤 (5라운드) · 유물 8종": "Demo: Act I + Boss Night (5 rounds) · 8 relics",
    "데모는 여기까지예요": "That's the end of the demo",
    "끝까지 해 주셔서 고마워요": "Thanks for playing it through",
    "%s · %d위로 마쳤어요": "%s · you finished #%d",
    "신디케이트 런 1막": "Syndicate Run, Act I",
    "정식 버전에는": "The full game has",
    "3~8명 테이블, 단골 7명 모두 (Rosie · Sal · Nico 합류)": "Tables of 3–8 and all 7 regulars (Rosie, Sal and Nico join)",
    "신디케이트 런 3막 전체 · 유물 18종 · 열기 승천 10단계": "The whole 3-act Syndicate Run · 18 relics · 10 heat levels",
    "오늘의 시드: 매일 모두가 같은 판에 도전": "Daily seed: everyone plays the same table each day",
    "업적 20개와 카드 뒷면 6종, 라이벌 전적": "20 achievements, 6 card backs and rival records",
    "데모 기록은 이 데모 안에만 남아요.": "Demo records stay in the demo.",
    "데모 한 판 더": "Play the demo again",
    "스팀 위시리스트에 추가": "Add to Steam wishlist",
    "곧 스팀 상점에서 만나요": "Coming soon to the Steam store",
    "정식 버전에서 만나요": "Meet them in the full game",
})

# v30: the result card
T.update({
    "최종 순위": "Final standings",
    "결과 카드 저장": "Save result card",
    "저장했어요: %s": "Saved: %s",
    "저장하지 못했어요": "Couldn't save the card",
    "%d인 · %s · %d라운드": "%d players · %s · %d rounds",
})

# v34: the police warning
T.update({
    "경찰 출동 — 내 도박꾼이 있는 %s!": "Police inbound — %s, where my gambler sits!",
    "경찰 출동 — %d곳": "Police inbound — %d venue(s)",
})

# v36: the back room title screen
T.update({
    "앉으시오. 판은 이미 깔렸소.": "Sit down. The table is set.",
    "어머, 다시 왔네? 하던 판 마저 할래?": "Well, look who's back. Finish what you started?",
    "오늘의 시드일세. 모두가 같은 패로 시작하지.": "Today's seed, friend. Everyone starts with the same hand.",
    "처음이면 튜토리얼부터. 손해 볼 일 없어.": "First time? Start with the tutorial. Costs you nothing.",
    "규칙은 간단해. 살아남는 게 어렵지.": "The rules are simple. Surviving is the hard part.",
    "장부는 거짓말을 안 하네, 자네.": "The ledger never lies, friend.",
    "분위기 좀 바꿔 볼까?": "Fancy a change of mood?",
    "벌써 가시오? 문은 늘 열려 있소.": "Leaving already? The door is always open.",
    "오늘 밤 판돈이 두둑하오.": "The pot is fat tonight.",
    "경찰 냄새 안 나? 기분 탓인가.": "Smell cops? Or is it just me?",
    "숫자는 맞춰야지. 언제나.": "The numbers have to add up. Always.",
    "자네 자리는 비워 뒀네.": "We kept your seat, friend.",
    "당신의 자리": "Your seat",
    "다음 등급까지 %d XP": "%d XP to the next rank",
    "마우스 커서": "Mouse cursor",
    "게임 커서": "Game cursor",
    "시스템 커서": "System cursor",
})

# v39
T.update({
    "성향은 인물마다 정해져 있어서, 같은 라이벌은 어느 자리에 앉아도 자기 스타일대로 맞서요.": "Temperament belongs to the character: the same rival plays the same way in any seat.",
    "PLAY 버튼으로 내기": "Press PLAY",
    "받는 돈이 없어요": "Nothing for you",
    "결투에서 져도 똑같이 $0": "Losing the duel also pays $0",
})

# v39: strings in ui/components, ui/menu and ui/cards, which the scanner used to skip (they stayed Korean in English)
T.update({
    "당신의 자리": "Your seat",
    "유물 보너스 %d건 %s": "%d relic bonuses %s",
    "+%d개 더": "+%d more",
    "%d회 발동": "Triggered %d×",
    "변동 없음": "No change",
    "일반": "Common", "고급": "Uncommon", "희귀": "Rare", "전설": "Legendary",
    "경제": "Money", "정보": "Intel", "시너지": "Synergy",
    "클릭": "Click",
    "경찰 단속 → %s · 도박꾼을 쫓아내고 판돈 차지 (주사위 %d)": "Police raid → %s · drives the gamblers out and takes the pot (die %d)",
})

# v40
T.update({
    "내 유물 %d / %d": "My relics %d / %d",
    "막판이에요 · 지금부터 큰돈이 깔려요": "Last call · the big money comes out now",
    "%s 수고비": "%s for the trouble",
    "수고비": "Raid fee",
    "%s 단속 허탕 · 수고비 +%s": "%s: empty raid · fee +%s",
    "도박꾼은 %s에 있었어요 (%d명)": "The gamblers were at %s (%d)",
    "이번엔 도박꾼이 거의 없었어요": "Hardly anyone gambled this round",
    "판돈이 가장 큰 술집엔 경찰도 자주 와요": "The richest venue draws the police too",
    "이번엔 운이 나빴어요. 경찰이 잘 안 오는 자리였어요": "Bad luck. The police rarely come there",
    "승률 %d%% 결투였어요. 선택은 옳았고 주사위가 졌어요": "You had %d%% in that duel. Right call, wrong dice",
    "승률 %d%% 결투였어요. 제안을 받는 쪽이 나았을 수 있어요": "You had %d%% in that duel. Taking the offer may have been better",
    "한 술집에 %d명이 몰렸어요": "%d players crowded one venue",
    "빈 술집: %s %s (내 손에 카드가 있었어요)": "Left empty: %s %s (you held a card for it)",
    "돌아보기": "Looking back",
    "높음": "High", "낮음": "Low",
    "도박꾼이 올 가능성: %s": "Gamblers likely: %s",
    "목표와 한 라운드": "The goal and a round",
    "마지막에 돈이 가장 많은 사람이 이겨요. 한 라운드는 세 단계예요.": "The richest player at the end wins. A round has three steps.",
    "카드의 눈에 주사위를 더해 겨뤄요. 눈은 협상 순서도 정해요.": "A duel adds a die roll to your card's symbol. The symbol also decides who makes the offer.",
    "협상에서는 눈이 가장 높은 사람이 먼저 제안해요. 눈이 같으면 딜러에게서 더 먼 자리의 사람이 먼저예요.": "In a negotiation the highest symbol makes the offer. On a tie, the seat farther from the dealer goes first.",
    "하우스 룰: 돈의 총액은 같지만 큰 머니카드가 마지막 3라운드에 몰려요. 단속이 허탕이면 그 술집에서 $5,000을 받아요. 테이블 세팅에서 원작 룰로 바꿀 수 있어요.": "House rules: the total money is the same, but the big money cards gather in the last 3 rounds. A raid that finds nobody still takes $5,000 from the venue. You can switch to the original rules at table setup.",
    "클래식 모드: 유물과 호외 없이 즐겨요. 테이블 세팅에서 원작 룰을 고르면 1992년 보드게임 규칙 그대로예요.": "Classic: no relics, no headlines. Pick the original rules at table setup to play exactly as the 1992 board game.",
    "유물 없이 카드와 눈치만으로 승부": "No relics: just cards and nerve",
    "큰돈은 막판에 · 허탕 친 경찰도 $5,000": "Big money comes late · an empty raid still pays $5,000",
    "1992년 원작 규칙 그대로": "Exactly the 1992 rules",
    "하우스 룰": "House rules", "원작 룰": "Original rules",
    "승률 %d%%로 이길 결투였어요. 주사위가 등을 돌렸네요": "You had %d%% to win. The dice turned on you",
})

T.update({"희박": "Slim"})

T.update({"단속 %s · 도박꾼을 쫓아내고 이 바의 돈을 차지 · 없으면 수고비 $5,000": "RAID %s · raid the gamblers and take the money · nobody there: $5,000"})

# v41
T.update({
    "거래 명세서": "Bill of Sale", "판돈 합계": "Pot total", "압수금 합계": "Seized total",
    "오늘 밤의 테이블": "Tonight's table", "고르면 오른쪽 테이블이 바로 바뀌어요": "The table on the right follows your choices",
    "추천": "Best", "집중": "Focus", "규칙": "Rules",
    "암시장 유물로 규칙을 비트는 확장판 · 보스전": "Bend the rules with black-market relics · boss fights",
    "추천 · 막판에 큰돈 · 허탕 단속도 $5,000": "Best · big money late · empty raids pay $5,000",
    "1992년 보드게임 그대로": "Exactly the 1992 board game",
    "추천 · 내 전적에 맞춤": "Best · fits you", "실수가 잦아요": "Slips up often", "균형 잡힌 상대": "Well balanced", "확률을 다 계산해요": "Counts every chance",
    "%d명 · %s%s · %s · 라이벌 %s": "%d players · %s%s · %s · rivals: %s",
    "술집 4곳 · 15라운드. 한 수의 무게가 가장 커요": "4 venues · 15 rounds. Every move weighs the most",
    "술집 6곳 · 12라운드. 눈치싸움과 결투가 고루 나와요": "6 venues · 12 rounds. Reading rivals and duels in balance",
    "술집 6곳 · 12라운드. 북적이고 운이 크게 작용해요": "6 venues · 12 rounds. Crowded, and luck has a bigger say",
    "%d명": "%d seats",
    "라운드 %d 정산": "Round %d settled", "술집마다 무슨 일이 있었나": "What happened where", "지금 순위": "Standings",
    "내 돈 %s": "My money %s", "그대로": "No change", "▲ %d계단": "▲ up %d", "▼ %d계단": "▼ down %d",
    "빈 술집": "Empty", "%s 남아 있어요": "%s still there", "돈 없음": "No money",
})

T.update({"첫 라운드": "First round"})

# v42: platform + onboarding
T.update({
    "취소 · 닫기": "Cancel · close", "일시정지": "Pause", "연출 건너뛰기": "Skip animation", "술집 정보": "Venue info",
    "이전 탭 · 금액 내리기": "Previous tab · lower", "다음 탭 · 금액 올리기": "Next tab · raise", "음소거": "Mute",
    "이 행동의 키는 바꿀 수 없어요": "This action's key is fixed",
    "이 키는 메뉴 조작에 꼭 필요해서 쓸 수 없어요": "The menus need that key, so it cannot be used",
    "이 행동의 버튼은 바꿀 수 없어요": "This action's button is fixed",
    "이 버튼은 이동에 쓰거나 게임이 받을 수 없는 버튼이에요": "That button is used for moving, or the game cannot read it",
    "왼쪽 어깨 버튼": "Left shoulder", "오른쪽 어깨 버튼": "Right shoulder",
    "컨트롤러 연결이 끊겨서 멈췄어요. 다시 연결하거나 다른 장치로 계속하세요.": "Controller disconnected, so the game is paused. Reconnect it or carry on with another device.",
    "끝낸 판까지 기억해요. 나중에 이어서 배울 수 있어요.": "Finished rounds are remembered. You can pick the lesson up again later.",
    "Sal의 수첩": "Sal's Notebook", "기본값으로": "Defaults", "모두 기본 버튼으로 되돌렸어요": "Every button is back to its default",
    "바꿀 버튼을 누르세요. 왼쪽은 키보드, 오른쪽은 컨트롤러예요. 방향키 · 십자키 · Enter · Esc는 언제나 같아요.": "Pick a button to change. Left: keyboard, right: controller. Arrows, D-pad, Enter and Esc always stay the same.",
    "누르세요…": "Press…", "새 키를 누르세요 (Esc로 취소)": "Press the new key (Esc cancels)",
    "컨트롤러의 새 버튼을 누르세요 (잠시 기다리면 취소)": "Press the new controller button (wait a moment to cancel)",
    "바꾸지 않았어요": "Nothing changed", "이미 쓰던 버튼이라 '%s'와 서로 바꿨어요": "That one was taken, so it was swapped with '%s'",
    "바꿨어요. 화면의 버튼 안내도 함께 바뀌어요": "Changed. The on-screen button hints follow",
    "규칙 · %d장 %s": "Rules · chapter %d %s",
    "하나를 골라 봐. 틀려도 잃는 건 없어.": "Pick one. A wrong answer costs you nothing.",
    "돈이 제일 많은 술집을 노리고 싶지? 네 손패는 이 세 장이야. 어느 카드를 낼래?": "You want the venue with the most money, right? These three cards are your hand. Which one do you play?",
    "그거야. %s가 걸린 %s에는 낼 카드가 없으니 그림의 떡이지. 갈 수 있는 곳 중엔 여기가 제일 커.": "That's it. There's %s at %s, but you hold no card for it. Of the places you can go, this is the richest.",
    "그 카드로는 %s에만 갈 수 있어. 거긴 %s뿐이야. 카드에 적힌 술집과 위의 돈을 맞춰 봐.": "That card only gets you into %s, and there's just %s there. Match the venue on each card with the money above.",
    "이번 라운드 딜러는 너야. 머니카드 %s 한 장을 원하는 술집에 얹을 수 있어. 넌 이 카드를 낼 생각이고. 어디에 얹을래?": "You're the dealer this round. You may add one %s money card to any venue, and this is the card you mean to play. Where does the money go?",
    "내가 낼 카드": "My card",
    "%s → %s. 네가 갈 판을 네 손으로 키웠어. 아무도 못 가져가면 그 돈은 다음 라운드까지 남아.": "%s → %s. You raised the pot you're going for. If nobody takes it, it stays there for the next round.",
    "거긴 네가 안 갈 판이잖아. 남 좋은 일이지. 미끼로 쓰는 고수도 있지만, 먼저 네 판부터 키워.": "You aren't even going there. That's a gift to someone else. Old hands use it as bait, but feed your own pot first.",
    "소문을 들었어. 누가 어디로 갈지 다 나왔지. 경찰 카드가 한 장 있어. 어디를 덮칠래?": "Word is out: we know who's going where. You hold one police card. Where do you raid?",
    "아무도 없음": "Nobody",
    "허탕이야. 잡을 도박꾼이 없으면 수고비 %s뿐이고 나머지 돈은 그대로 남아. 경찰은 사람이 모인 곳에 써.": "An empty raid. With no gambler to catch you get %s for the trouble and the rest stays put. Send the police where people gather.",
    "단속 성공. 둘 다 빈손으로 쫓겨나고 %s는 전부 네 거야. 남이 키운 판을 뺏는 칼이지.": "Good raid. Both are thrown out with nothing and all %s is yours. It's the knife that takes what others built.",
    "단속은 됐어. %s를 챙겼지. 그런데 사람도 돈도 더 많은 데가 있었어.": "The raid worked and you took %s. But there was a place with more people and more money.",
    "판돈 %s를 두고 Vito와 마주쳤어. 네 눈이 %d, Vito가 %d라서 네가 먼저 제안해. Vito에게 얼마를 줄래? 받아들일 만큼만, 아깝지 않게.": "You and Vito are both after %s. Your die is %d, his is %d, so you make the offer. How much does Vito get? Enough that he takes it, no more.",
    "Vito 몫": "Vito gets", "내 몫 %s": "I keep %s",
    "Vito가 받았어. 결투를 걸어도 평균 %s인데 그보다 많이 주니까. 넌 %s를 확실히 챙겼고.": "Vito took it. A duel is worth %s to him on average and you offered more. You keep %s for certain.",
    "Vito가 결투를 걸었어. 결투가 평균 %s짜리인데 %s를 받을 리가 없지. 조금 더 줘 봐.": "Vito called a duel. It's worth %s to him on average, so why would he take %s? Give a little more.",
    "받긴 받았어. 그런데 넌 %s만 남았네. 평균 %s짜리 상대에게 너무 후했어.": "He took it all right, and left you with %s. Far too kind to a man whose duel is worth %s.",
    "판돈 %s. Lola가 너한테 %s만 주겠대. 눈은 Lola가 %d, 네가 %d. 받을래, 결투를 걸래?": "The pot is %s. Lola offers you just %s. Her die is %d, yours is %d. Take it, or call a duel?",
    "확실한 %s": "A sure %s",
    "%s는 확실해. 하지만 결투로 이길 확률이 %d%%니까 평균 %s짜리 권리를 헐값에 넘긴 거야.": "%s is certain. But you'd win the duel %d%% of the time, so you sold something worth %s on average for pennies.",
    "%d 대 %d. 네가 %s를 다 먹었어! 이길 확률 %d%%, 헐값 제안보다 훨씬 나은 승부였지.": "%d to %d. All %s is yours! A %d%% chance to win, and far better than that cheap offer.",
    "%d 대 %d, 동점. 동점이면 결투를 건 쪽이 이겨. %s는 네 거야.": "%d to %d, a tie. A tie goes to whoever called the duel. %s is yours.",
    "%d 대 %d, 이번엔 졌어. 그래도 맞는 선택이었어. 평균으로는 %s짜리 승부를 %s와 바꿀 순 없지.": "%d to %d, lost this time. Still the right call: you don't trade a duel worth %s on average for %s.",
    "셋에게 똑같이 조금 짠 제안을 한다고 쳐. 누가 제일 먼저 결투로 받아칠까?": "Say you make all three the same slightly stingy offer. Who's the first to answer with a duel?",
    "맞아, %s. 제안 열 번 중 여섯 번 가까이(%d%%) 결투로 답하는 친구야. 넉넉히 주거나, 싸울 각오를 하거나.": "Right, %s. Nearly six offers in ten (%d%%) get a duel for an answer. Pay well, or be ready to fight.",
    "%s 쪽은 결투로 답하는 게 %d%% 정도야. 더 욱하는 친구가 있어. 이름 아래 성향을 봐.": "%s answers with a duel about %d%% of the time. Someone here is hotter-headed. Look under the names.",
    "술집 독차지": "Alone at a venue", "협상 수락": "Deal accepted", "돈 못 번 라운드": "Round with no money", "경찰 단속 성공": "Successful raid",
    "콤보 ×%d을 만들어 봐. 순서대로 눌러. 돈을 받으면 쌓이고, 끊기는 일을 고르면 처음부터야.": "Build a ×%d combo, one press at a time. Money adds to it; pick something that breaks it and you start over.",
    "끊겼어. 콤보는 돈을 못 번 라운드, 결투 패배, 내 도박꾼이 단속에 걸렸을 때 사라져.": "Broken. A combo dies on a round with no money, a lost duel, or your gambler caught in a raid.",
    "콤보 ×%d. 이렇게 라운드를 넘어서도 이어져. 돈 계산은 그대로지만 기록에 남고 축하도 받지.": "Combo ×%d. It carries on from round to round. It pays nothing extra, but it goes in the records and gets you a cheer.",
    "좋아, ×%d. 계속 이어 가.": "Good, ×%d. Keep it going.",
    "곧 눈 %d로 눈 %d짜리에게 결투를 걸어야 해. 지금 승률은 %d%%. 셋 중 이 결투에 도움이 되는 유물은?": "You're about to call a duel with a %d against a %d. Right now you win %d%%. Which of these relics helps in that duel?",
    "결투 점수 +1. 승률이 %d%%에서 %d%%로 뛰었어. 유물은 이렇게 조건이 맞으면 알아서 발동해.": "+1 to your duel score: from %d%% up to %d%%. That's how relics work, on their own when the moment is right.",
    "그건 술집을 혼자 차지했을 때 돈을 더 주는 유물이야. 이 결투는 그대로 %d%%.": "That one pays extra when you have a venue to yourself. This duel is still %d%%.",
    "그건 라이벌이 갈 곳을 알려 줘. 쓸모는 많지만 주사위는 못 바꿔. 승률은 그대로 %d%%.": "That one tells you where a rival is going. Handy, but it can't touch the dice. Still %d%%.",
    "읽지 말고 해 봐. 해 본 장에만 도장이 찍혀.": "Don't read, play. Only chapters you've tried get a stamp.",
    "규칙 자세히": "Full rules", "다시 해 보기": "Try again", "Sal과 실전 세 판": "Three rounds with Sal",
    "진짜 테이블에서 5분 · 직접 해 보며 배워요": "5 minutes at a real table",
    "마쳤어요 · 언제든 다시 앉을 수 있어요": "Done · sit down again any time", "%d번째 판부터 이어서": "Continue from round %d",
    "실전": "In play", "연습": "Practiced", "배운 것 %d / %d": "Learned %d / %d",
    "이제 이 클럽의 게임을 알겠지? 진짜 승부를 시작할 시간이야.": "Now you know how this club plays. Time for the real thing.",
    "다음 장  ▶": "Next chapter  ▶", "자리에 앉기": "Taking a seat", "돈이 쌓이는 곳": "Growing pots",
    "라이벌 읽기": "Reading rivals", "암시장과 유물": "Black market & relics",
    "처음이면 Sal의 수첩부터. 손해 볼 일 없어.": "First time? Start with Sal's notebook. Nothing to lose.",
    "게임 배우기": "Learn to play", "Sal의 수첩 먼저": "Sal's notebook first",
    "%s 계속": "%s to go on", "%s 닫기": "%s to close", "%s 내기": "%s to play it", "%s 카드 고르기": "%s to pick the card", "십자키로 고르고 %s": "D-pad to choose, then %s",
})


# ---- v44: momentum (기세), true links, the chain ribbon
T.update({
    "같은 방식으로 이어서 성공해도 기세가 올라요. 기세를 챙길 때 정산금 +50%.": "Repeating the same kind of success also raises Momentum. Cashing in pays +50%.",
    "내 경찰이 허탕이어도 그 판돈의 25%를 챙겨요 (최대 $20,000). 단속 성공으로 쳐서 기세도 올라요.": "Your empty raids still take 25% of the pot (max $20,000) and count as a raid success for Momentum.",
    "내 도박꾼이 단속에 걸려도 판돈의 25%를 싣고 빠져나와요 (최대 $15,000). 기세도 지켜요.": "When your gambler is busted, the truck gets away with 25% of the pot (max $15,000) and your Momentum holds.",
    "내가 낀 협상이 합의로 끝나면 +$10,000. 피의 맹세가 있으면 합의도 맹세로 쌓여요.": "Every deal you are part of pays +$10,000. With Blood Pact, deals stack the pact too.",
    "결투에서 이길 때마다 결투 점수 +1 (최대 +3). 합의하면 사라져요. 검은 장부가 있으면 결투에서 질 때만 사라져요.": "Each duel win: +1 duel score (max +3). A deal wipes it; with Black Ledger only a lost duel does.",
    "기세": "Momentum", "기세 %d": "Momentum %d", "최고 기세 %d": "Best Momentum %d", "%d부터 챙김": "cash in from %d", "챙기면 %s": "worth %s", "기세 정산": "Momentum cashed",
    "합의할 때도 맹세가 쌓여요": "Deals stack the pact too", "허탕만 이어져도 기세가 올라요": "Even empty raids in a row raise Momentum",
    "단속에 걸려도 지킨 기세를 50% 더 받아요": "The truck saves Momentum that pays +50%", "단속이 맞아도 비어도 돈이 돼요": "Raids pay whether they hit or miss",
    "1위를 덮치면 한 번에 둘 다 터져요": "Raid the leader and both pay at once", "큰 판에서 +2로 이기고 50%를 더 받아요": "+2 on the big pots that pay 50% more",
    "이길수록 다음 결투가 유리해져 배당이 이어져요": "Each win makes the next jackpot likelier", "상대가 건 결투를 +2로 받아 50%를 더 받아요": "Duels called on you come with +2 and pay 50% more",
    "뒤질 때 보호세 +30%": "Behind: protection money +30%", "뒤질 때 합의 보상 +30%": "Behind: ledger cash +30%", "뒤질 때 단속 보상 +30%": "Behind: raid bonus +30%",
    "뒤질 때 결투 배당 +30%": "Behind: duel jackpot +30%", "1위를 잡으면 현상금 +30%": "Take the leader: bounty +30%",
    "행선지를 알고 빈 술집을 골라요": "Know where they go, pick the empty venue", "행선지를 알고 덮쳐요": "Know where they go, then raid it",
    "내 유물과 연결": "LINKED", " (외 %d)": " (+%d more)", "독차지": "Solo",
    "%s 챙겼어요. 다음 성공부터 새로 쌓여요.": "%s cashed in. The next success starts a new run.",
    "직전과 다른 방식으로 성공하면 +1, 실패하면 -2. 2부터 돈으로 챙길 수 있어요.": "Succeed in a different way than last time: +1. Fail: -2. From 2 you can cash it in.",
    "%s 중 하나를 해내면 기세 %d · %s": "Pull off one of %s: Momentum %d · %s",
    "최고예요. 더 들고 있어도 커지지 않아요.": "That's the top. Holding it longer adds nothing.",
    "실패하면 기세 %d (%s) · 그냥 나가면 그대로 이어져요": "A failed round leaves Momentum %d (%s) · just leave to carry it on",
    "챙기기 +%s": "Cash in +%s", "%s · 기세 %d 정산 +%s": "%s · cashed in Momentum %d +%s",
    "직전과 다른 방식으로 성공할 때마다 기세가 +1 올라요. 실패하면 -2. 암시장에서 돈으로 챙기거나 더 키울 수 있어요.": "Each success of a different kind than your last raises Momentum by 1. A failed round takes 2. Cash it in at the Black Market, or carry it on.",
    "%s · 기세 +1": "%s · Momentum +1", "%s · 기세는 이미 최고": "%s · Momentum already at the top", "%s 또 한 번 · 기세 그대로": "%s again · Momentum holds",
    "%s · 트럭이 기세를 지켰어요": "%s · the truck saved your Momentum", "%s · 기세 %d": "%s · Momentum %d",
    "1위를 꺾음": "Leader taken", "복수 성공": "Payback", "결투 동점": "Duel tie",
    "라이벌마다 성격과 버릇이 달라요.": "Every rival has a temper and habits of their own.",
    "기세: 직전과 다른 방식(독차지·합의·결투 승리·단속 성공)으로 성공하면 +1, 실패하면 -2. 암시장에서 2부터 돈으로 챙겨요: $4,000 · $10,000 · $18,000 · $30,000.": "Momentum: a success of a different kind than your last (solo, deal, duel won, raid) is +1, a failed round -2. Cash it in at the Black Market from level 2: $4,000 · $10,000 · $18,000 · $30,000.",
    "콤보는 보여주는 기록이에요. 돈 계산은 바뀌지 않아요. 신디케이트 런에서는 콤보 대신 기세를 쌓아요 (암시장 장).": "The combo is a record, not a bonus: money is unchanged. A Syndicate Run has Momentum instead (see the Black Market chapter).",
    "가진 유물은 게임이 끝나면 값의 50%로 정산돼요. 한도: 결투 보너스 합계 +3, 이자·배당·추격금 합계 라운드당 $5,000.": "Relics pay back 50% of their price at the end. Limits: duel bonuses +3 in all; interest, dividend and catch-up cash $5,000 a round in all.",
})

T.update({
    "동점 시 %s 승리 · 매수한 판사": "Tie goes to %s · Bribed Judge", "%s, %d 이상이면 승리": "%s wins on %d or higher",
    "주사위와 상관없이 %s 승리": "%s wins whatever the die says", "주사위 %d→%d %s": "Die %d→%d %s", "최대 +%d": "max +%d",
    "%d위 → %d위": "#%d → #%d", "오늘 밤 가장 큰 수입": "Your biggest take tonight", "내 추가": "My extra",
})
