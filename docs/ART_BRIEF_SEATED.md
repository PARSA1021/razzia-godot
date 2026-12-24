# 앉아 있는 라이벌 일러스트 — 아트 브리프 (v37)

메인 화면(`ui/menu/back_room.gd`)은 이 그림이 들어오면 **코드 변경 없이** 초상 창 대신 앉은 인물을 그린다.
지금 게임에 있는 캐릭터 그림은 원형 흉상(384px, 배경 포함)뿐이고, 배경 제거(rembg u2net_human_seg / isnet)를 시도했지만
모자 · 머리카락 · 그림 배경이 깨져 쓸 수 없었다. 그래서 새 그림이 필요하다.

## 파일 규칙
- `assets/characters_seated/<Name>.png` — Vito, Lola, Mack, Dutch (Sal · Rosie · Nico · Ace는 다음 단계)
- 투명 배경 PNG, 세로 약 1024px, 허리 위(테이블 아래는 그리지 않음 — 테이블 레일이 몸을 가린다)
- 3/4 각도로 플레이어 쪽(화면 아래) 테이블을 향해 앉은 자세, 팔꿈치나 손이 테이블 가장자리 높이
- `assets/characters_seated/<Name>.json` — 손에 든 카드의 네 모서리(그림 크기 대비 0~1 비율, 시계 방향: 왼위 · 오위 · 오아래 · 왼아래)
  ```json
  { "cards": [ [[0.62,0.55],[0.70,0.53],[0.72,0.66],[0.64,0.68]], [[0.66,0.54],[0.74,0.53],[0.75,0.66],[0.67,0.67]] ] }
  ```
  게임이 이 자리에 **진짜 카드 뒷면**(`card_back.jpg`)을 원근대로 깔고 황동 테두리를 그린다. 그래서 그림 속 카드는 비워 둔다.

## 공통 화풍 · 조명
- 지금 흉상과 같은 얼굴 · 머리 · 의상 · 색(팔레트 `ui/tokens.gd`: 호두나무, 황동, 와인, 에메랄드 펠트, 상아)
- 빛은 하나: 위쪽 앞에서 내려오는 따뜻한 호박색 펜던트 램프(약 2700K). 얼굴 윗면과 어깨에 하이라이트, 아래쪽은 깊은 그림자
- 뒤쪽 가장자리에 아주 약한 차가운 림 라이트(무대 조명 반사) 정도만 허용
- 글자 · 로고 · 숫자 금지(카드 · 칩에도). 손가락은 다섯 개, 카드 쥔 손은 엄지가 카드 앞면에 오게
- 카드는 빈 크림색 직사각형(모서리 둥글게 3%), 두께가 살짝 보이게

## 인물별 자세 (게임 속 성격 · `docs/VOICE_GUIDE.md`)
| 이름 | 자세 | 카드 | 소품 |
|---|---|---|---|
| Vito (대부) | 의자에 등을 기대고 다리를 꼰 여유. 한 손에 시가, 연기는 그리지 않음(게임이 그림) | 테이블 위에 엎어 둠 — 손에 들지 않음(json `cards: []`) | 왼손 반지 |
| Lola (여우) | 몸을 앞으로 숙이고 턱 가까이 카드 세 장을 부채꼴로 들어 살짝 엿봄, 시선은 플레이어 | 3장, 얼굴 오른쪽 아래 | 진주 목걸이 |
| Mack (장부꾼) | 똑바로 앉아 두 손을 테이블 가장자리에, 카드 묶음을 가지런히 맞추는 중 | 2장 겹친 묶음, 가슴 높이 | 소매 고정 밴드 |
| Dutch (교수) | 안경 너머로 내려다보며 왼손에 카드 두 장을 몸 가까이 좁게 펼침 | 2장, 몸 왼쪽 | 조끼 시곗줄 |

## 생성 프롬프트 예시 (이미지 도구를 쓸 때)
> waist-up portrait of [character description from existing bust], seated at a 1927 speakeasy card table, three-quarter view facing down-left toward the viewer's side of the table, warm single amber pendant light from above-front, deep shadows, painterly graphic-novel style matching the reference image, transparent background, holding [N] blank cream playing cards with no markings, anatomically correct hands with five fingers, no text, no logos, no table drawn

참조 이미지로 `assets/characters_full/<Name>.png`를 함께 넣고, 결과는 반드시 손 · 카드 · 얼굴 일치를 사람이 확인한다.

## 넣은 뒤 확인
1. `python3 tools/check_paths.py`
2. `xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tools/menu_shot.gd -- w=1920 h=1080 out=/tmp/menu.png` 로 1920×1080, 1280×800, 720×1280 확인
3. 카드 사각형이 손가락 뒤로 들어가 보이면 json 모서리를 조정
