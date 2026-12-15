# Zocari 데모 버전 (v29)

스팀 넥스트 페스트용 무료 데모. 정식 버전과 **같은 프로젝트**에서 스위치 하나로 만든다(`ui/demo.gd`).

## 데모에 들어 있는 것

| 항목 | 데모 | 정식 버전 |
| --- | --- | --- |
| 튜토리얼 (Sal, 3라운드) | 전부 | 전부 |
| 클래식 | 3~5인, 한 판 끝까지 | 3~8인 |
| AI 상대 | Vito · Lola · Mack · Dutch | 7명 |
| 신디케이트 런 | 5라운드: 1막(1~4라운드) + 보스의 밤(마지막 라운드), 열기 승천 없음 | 3막 전체, 열기 10단계 |
| 유물 | 8종: lucky_coin, protection_racket, informant, loaded_dice, bribed_judge, dirty_cop, high_roller, bootleg_truck | 18종 |
| 오늘의 시드 | 없음 (메뉴에서 숨김) | 있음 |
| 업적 · 카드 뒷면 · 라이벌 전적 | 보이고 쌓임 (Rosie · Sal · Nico는 "정식 버전에서 만나요") | 전부 |
| 저장 | `user://demo_*` (정식 버전과 섞이지 않음) | `user://*` |

게임을 끝내고 메뉴로 돌아오면 "데모는 여기까지예요" 카드: 순위, 정식 버전에 있는 것, 스팀 위시리스트 버튼.

## 스위치

- 내보낸 빌드: 내보내기 설정의 사용자 지정 기능(custom feature) `demo` → `OS.has_feature("demo")`
- 테스트: `godot --path . -- --demo` 또는 환경 변수 `ZOCARI_DEMO=1`
- 코드: `Demo.on()`, 게임 설정은 `main._start_new`에서 `Demo.apply(cfg)` 한 곳만 거친다.
- 엔진 설정 두 개(데모에서만 씀, 게임 상태에 저장되어 이어하기 · 한 판 더에도 유지)
  - `relicPool`: 상점 · AI 구매 · `buy_relic`이 이 목록만 봄 (`RelicManager.relic_pool`)
  - `moneyDeckLimit`: 섞은 머니카드 덱의 앞 N장만 사용 → 라운드 수가 정해짐 (7장 × 5라운드, 3인은 5장 × 5)

## 빌드 만들기 (내 PC, Godot 4.3 에디터)

1. 프로젝트 → 내보내기
2. `Windows Desktop (Demo)`, `Linux (Demo)`, `Steam Deck (Linux) (Demo)` 중 하나 선택 → 프로젝트 내보내기
3. 결과: `export/demo/<플랫폼>/ZocariDemo.*`
4. 내보내기 템플릿(Godot 4.3 stable)이 없으면 에디터가 내려받기를 안내한다.

명령줄로는:

```
godot --headless --path . --export-release "Windows Desktop (Demo)" export/demo/windows/ZocariDemo.exe
```

## 위시리스트 버튼

스팀 앱이 생기면 `ui/demo.gd`의 `STORE_URL`에 상점 주소를 넣는다.

```
const STORE_URL := "https://store.steampowered.com/app/<APP_ID>/"
```

비어 있으면 버튼 대신 "곧 스팀 상점에서 만나요"가 나온다.

## 확인한 것

- `tests/demo_test.gd` (42개): 스위치 꺼짐이면 설정 그대로, 켜짐이면 5인 제한 · 출연진 · 저장 파일 분리, 3·4·5인 신디케이트 런이 정확히 5라운드에 1막 → 보스의 밤으로 끝나고 유물이 8종 안에서만 나오는지, 상점과 구매 제한.
- 내보낸 데이터(.pck): 데모 설정으로 내보내면 `OS.has_feature("demo") = true`, 저장 경로 `user://demo_records.json`. 정식 설정으로 내보내면 둘 다 꺼짐.
- 데모 스위치를 켠 상태로 UI 한 판 전체 플레이(`qa_playthrough`)와 데모 끝 카드.
- 화면: `tools/demo_shots.gd` (메뉴 배지, 테이블 세팅 잠김, 데모 끝 카드).
