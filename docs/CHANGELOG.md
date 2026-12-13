# 📜 CHANGELOG — 프로젝트 전체 변경 이력 및 릴리즈 노트

> **상위 포털:** [`docs/README.md`](README.md)  
> **상세 개발 이력 (Phases 1 ~ 29+):** [`docs/development/CHANGELOG.md`](development/CHANGELOG.md)

## [v19: 최적화 Phase 3 — 입력 시스템 통합] — 2026-12-13
- InputMap을 한 곳에서 정의: 새 액션 tab_prev/tab_next (Q/E, LB/RB), peek (Tab, 왼쪽 트리거). 화면마다 따로 하던 어깨 버튼·Q/E 검사를 없앰.
- 패드 종류 판별: 마지막으로 누른 패드의 USB 제조사 ID와 이름으로 Xbox / PlayStation / Steam Deck / 알 수 없음을 구분. 알 수 없는 패드와 Nintendo 패드는 글자 대신 버튼 위치로 안내.
- 버튼 안내 표를 하나로 통합(6개 장치 × 10개 액션). `InputPrompt`가 버튼을 직접 그림(키캡·원형·PS 기호·어깨·트리거·십자키·스틱·메뉴·보기). 장치를 바꿀 때 노드를 다시 만들지 않음.
- 수정: 게임 글꼴에 없던 PS ✕ 기호, Steam Deck의 L1/R1 표기, 동작하지 않던 "테이블 보기" 단축키, 도움말·협상에서 안 되던 키보드 Q/E, 패드 0번만 보던 주사위 빨리감기, 화면 배율에 따라 달라지던 마우스 전환 기준.
- 테스트 `tests/input_system_test.gd`, 확인용 시트 `tools/prompt_sheet.gd`, 보고서 `docs/OPTIMIZATION_P3_V19.md`.

## [v18: 최적화 Phase 2 — 성능 측정과 병목 수정] — 2026-12-13
- `tools/perf_probe.gd`: 실제 보드를 돌리며 화면 상태별 프레임 시간, 드로우콜, 메모리, 다시 그린 횟수를 기록.
- 한글 라벨이 트리에 들어갈 때마다 시스템 글꼴을 검색하던 문제 수정 (프로젝트 기본 글꼴 = Pretendard). 협상·정산판이 열릴 때의 멈춤: 33 ms 넘는 프레임 9~10 → 0, 정산판 최대 116~135 → 42 ms.
- 메뉴에서 일러스트를 스레드로 미리 불러오기: 게임 시작 멈춤 152~169 → 20~31 ms.
- 일러스트·초상화 28장을 손실 WebP 0.95로 가져오기: PCK 25.20 → 15.07 MB, 화면 PSNR 49 dB.
- 설정: 성능 "자동", 수직 동기화 켜기/끄기(끄면 주사율 상한), 40 fps는 고르게 나오는 화면에서만 제공.
- 오른쪽 스틱 스크롤이 높은 주사율에서 느려지던 문제 수정.
- 보고서 `docs/OPTIMIZATION_P2_V18.md`, 회귀 방지 테스트 `tests/perf_guard_test.gd`.

## [v17: 최적화 Phase 1 — 리소스 조사와 출시 빌드 분리] — 2026-12-13
- 전수 조사: 리소스 177개의 참조·중복·용량. 게임 에셋 중 미사용·중복 0건.
- 삭제: 쓰이지 않던 카드 씬 4개와 스크립트 2개(`ui/cards/`), 옛 `ui/modal_screen.gd`.
- `export_presets.cfg` 추가 (Windows / Linux / Steam Deck). `tests/ tools/ themes/ docs/`와 `*.md *.py *.sh`는 빌드에서 제외.
- PCK 28.70 MB → 25.20 MB (측정). 텍스처가 무손실로 들어가는 문제(14.9 MB)는 Phase 2에서 다룸.
- `tools/pck_report.py`로 내보낸 PCK 구성 확인. 보고서 `docs/OPTIMIZATION_P1_V17.md`.

## [v16: Phase 4 — 측정, 테스트, 글꼴] — 2026-12-12
- 익명 로컬 플레이 기록(`ui/playlog.gd`): 기기 안에만, 이름·시드 없음, 최대 300판, 기록 화면에서 지우기. 요약은 `tools/playlog_report.py`. 문서 `docs/PLAYLOG.md`.
- `FAST=1 tools/run_all_tests.sh`: 19개 테스트, 1분 33초. 전체 72개는 11분 25초(측정), 모두 통과.
- 실패하던 테스트 정리. 새로 찾은 v13 버그 수정: 영어 게임에서 협상 판단 문구가 한국어로 나옴.
- 글꼴 11.06 MB → 5.39 MB. 안 쓰던 3종 삭제, Pretendard 서브셋 + 나머지 한글 대체 글꼴, 마스터는 `tools/font_src/`로 옮김. 모든 한글 음절 표시를 테스트로 확인.
- 보고서 `docs/PHASE4_V16.md`.

## [v15: Phase 3 — 플레이 경험 개선] — 2026-12-12
- 유물 모드 단계적 공개: 1판째 유물만, 2판째 호외 추가, 3판째부터 보스. 경험자는 자동으로 건너뛰고, "모든 규칙으로 시작" 버튼도 있음(`noHeadlines`/`noBoss`).
- 라이벌 읽기 패널에 지난 판 행선지 아이콘 추가. 게임 방법은 화면에 맞춰 축소하고 세부 항목은 "자세히 보기"로 접음. 장 버튼 줄은 줄바꿈. 설정 창 빈 스크롤바 제거.
- 결과 그래프 이름표가 겹치던 문제와 결투 제목에 술집 이름이 빠지던 문제 수정. 화면 넘침 검사 기준을 "실제로 스크롤이 생길 때"로 변경.
- 4개 해상도에서 스크롤 0, 화면 밖 요소 0. 테스트 `tests/phase3_test.gd`. 보고서 `docs/PHASE3_V15.md`.

## [v14: Phase 2 — 6~8인 분석, 유물 모드 정리] — 2026-12-12
- 보고서: `docs/PHASE2_V14.md`. 6인 이상에서는 단순한 EASY AI가 표준 AI를 이김(8인 21.5%). 실력보다 AI 상대 모델의 한계로 판단. 테이블 세팅에서 3~5인을 "권장", 6~8인을 "파티"로 표시.
- 제거: 세트 공명 3종, 뒷골목 특가, 혼잡 위로금, AI 전용 캐릭터 현금 보너스 7종, 밀수 공작 "손패 교체". 밀수 공작은 라운드당 1회.
- 보스는 예고한 술집에 반드시 옴(반격 성공 7.9% → 23.0%). 열기 2·3·8단계를 규칙 변화로 교체(협상 고수, 진열 3칸, 라이벌 전원 고수).
- 응답자가 결투를 걸 때 군중 할인을 없앰(혼자 거절하면 1대1 결투이므로). 조작된 주사위 알림 숫자 버그 수정.
- 테스트 `tests/relic_mode_cleanup_test.gd`.

## [v13: Phase 1 — 협상 재설계] — 2026-12-12
- 원인: 제안자(EV×0.88)와 응답자(EV×0.95 이상)의 기준이 맞지 않아 협상할 여지가 없었음. 보고서: `docs/NEGOTIATION_V13.md`.
- `ai/nego_model.gd`: 응답자는 결투의 확실성 등가와 비교, 제안자는 공개 정보로 수락 확률을 추정해 기대값을 최대화. AI와 플레이어 화면이 같은 모델을 씀.
- 수락률(AI 대 AI, 4인): 39.7% → 58.5%. NORMAL만 있는 테이블은 64%. 제안 금액에 따라 수락률이 뚜렷하게 달라짐. 골든 52판은 그대로 일치.
- 제안 화면: 4단계 판단 문구(매우 불리한 제안 ~ 매력적인 제안), 반응 막대 = 모델 추정치, 가짜 흔들림 제거.
- 측정 도구 `tools/nego_sim.gd`, 테스트 `tests/nego_model_test.gd`.

## [v12: Relic System Overhaul — 전수 조사·재설계·시뮬레이션] — 2026-12-12
- 보고서: `docs/RELIC_DESIGN_V12.md`. 시뮬레이션: `tools/relic_sim.gd` (같은 시드 400판 짝비교).
- 설명과 코드 불일치 3건 수정: 부패한 경관(남의 허탕에도 발동), 부패 서장(검거 인원 계산), 황금 저울(호외까지 곱함).
- 경제 5종 스노볼(81.9% → 56.0%) 해소: 황금 저울은 1위가 아닐 때만 +30%, 문장은 라운드당 $3,000 상한, 스위스 계좌는 돈을 쓴 라운드에 이자 없음.
- 결투 보너스 상한 +3 (엔진, AI, 화면 확률이 같은 함수를 씀). 하이롤러 -1 / 더블 다운 -$10,000 리스크 추가.
- 위조 배지는 부패 서장에 통합(옛 세이브 자동 변환). 신규 유물: 뜨거운 손(연속), 포커페이스(심리전). 전설 등급과 진열 가중치 신설.
- 테스트: `tests/relic_v12_test.gd` (28). v11 문구 변경으로 깨져 있던 `duel_presentation_test` 문자열 2곳 수정.

## [v11: Dialogue overhaul — 말투 설계와 전체 대사 리라이팅] — 2026-12-12
- **말투 설계서:** `docs/VOICE_GUIDE.md` — 캐릭터 7명과 암거래상의 말투 등급·습관·금지 표현, 시스템 문구 규칙.
- **캐릭터 대사 전면 재작성 (502줄, 한·영):** 원본 `tools/i18n/voice_src.py` → `gen_voice.py`가 `ui/characters.gd`와 영어 표를 생성.
  이름 있는 캐릭터는 자기 대사만 쓴다(성향 공용 대사와 섞이던 문제 수정). 연승·연패 대사, 내 제안에 대한 캐릭터별 반응, 암시장 인사 5종 추가.
- **시스템 문구 해요체 통일 (약 120문장):** `tools/i18n/rekey_v11.py`. 이름 뒤 조사 붙이기("%s 가 %s 를", "이(가)") 제거.
- **검증:** `tests/voice_test.gd` (말투 일관성, 누락, 공유 대사, 길이, 연승, 영어).

## [Phase 31: Official Rebranding — Zocari: Take It or Leave It] — 2026-11-01
- **독립 브랜드 공식 확정:** 글로벌 상표권 분쟁 원천 차단을 위해 `Zocari: Take It or Leave It` (단축 브랜드: `Zocari`, 한글명: `조카리: 테이크 잇 오어 리브 잇`) 확정.
- **상표 및 IP 실사 완료:** KIPRIS, USPTO, EUIPO, WIPO, TMview, Steam 플랫폼 교차 전수 조사 완료 (`docs/BRAND_NAMING_AND_IP_CLEARANCE.md`).
- **엔진/프로젝트 설정 적용:**
  - `project.godot`: `config/name="Zocari: Take It or Leave It"` 적용.
  - `ui/menu_screen.gd`: 메인 메뉴 타이틀 `ZOCARI` 및 서브타이틀 `TAKE IT OR LEAVE IT` 골드 라벨 탑재.
  - `ui/card_view.gd`: 경찰 카드 표기 `RAID` 스탬프로 갱신 (엔진 내부 식별자 및 109종 골든 테스트 100% 호환 보존).
  - `ui/records.gd`: 도전과제 설명문 내 단속 표기 최신화.
- **문서 체계 동기화:** 루트 `README.md`, `docs/README.md`, 브랜드 실사 보고서 전면 갱신.

---

## [Phase 30: Steam Release Preparation Audit] — 2026-11-01
- **Steam 출시 종합 감사 완료:** Technical Director, Game Director, QA Lead, Steam Specialist 관점에서 프로젝트 전수 조사.
- **감사 및 출시 전략 문서 구축:**
  - `docs/STEAM_RELEASE_AUDIT.md`: 스팀 출시 종합 감사 보고서.
  - `docs/TECHNICAL_ARCHITECTURE.md`: 5계층 아키텍처 및 불변식, 데이터 흐름 명세.
  - `docs/STEAM_INTEGRATION.md`: GodotSteam GDExtension, 업적 13종, AutoCloud 연동 계획.
  - `docs/STEAM_DECK_COMPATIBILITY.md`: 1280×800 해상도, XInput 매핑, 배터리 세이버 렌더링 분석.
  - `docs/GAME_DESIGN_REVIEW.md`: AI 기댓값 알고리즘, 유물 8종, 암시장 경제성 분석.
  - `docs/QA_TEST_PLAN.md`: 109종 골든 테스트(PASS), 세이브 6,442개 체크(PASS) 및 결함 3건 정밀 진단.
  - `docs/LEGAL_AND_ASSET_AUDIT.md`: 상표권 리스크 회피 리브랜딩 권고 및 에셋 라이선스 실사.
  - `docs/STEAM_RELEASE_ROADMAP.md`: 5단계 출시 마일스톤 및 P0~P3 우선순위표 확립.
- **주요 결함 발견 및 격리:**
  - 설정창 신규 항목 4종 번역 누락 (`tests/i18n_slots_test.gd`).
  - 장부 버튼 텍스트 변경과 UI 플레이스루 테스트 매처 불일치로 인한 타임아웃 멈춤.
  - `tools/check_paths.py` 개발 도구 동적 포맷팅 문자열 미등록.

---

## [Phase 29+] — 종합 문서화 체계 구축 및 프로젝트 구조 정밀 정리
- **문서 체계 도메인화:** `docs/` 디렉터리를 6개 전문 도메인(`game-design/`, `story/`, `design/`, `technical/`, `development/`, `assets/`)으로 재편.
- **루트 README 개정:** 게임 정체성, 기술 스택, 실행 가이드 종합 포털 구축.
- **레거시 에셋 격리:** 미사용 폰트 정리 및 레거시 스크린샷 아카이브 격리.

---

## [Commit 0d895eb ~ ba2be02] — 결투 연출 축약 및 정산 화면 고도화
- **AI 결투 축약 연출:** 플레이어가 참여하지 않는 타 AI 간의 결투를 술집 카드 위에서 작고 빠르게 축약 렌더링.
- **결투 정산 기록:** 결투 승패 및 주사위 합산 결과를 정산 장부에 상세 기록.
- **플레이어 결투 긴장감 연출:** 방어자 선착지, 동점 시 도전자 승리 강조 안내, A 버튼 홀드 주사위 흔들기 및 화면 흔들림(Screen Shake) 토글 추가.
- **협상 고정 노이즈:** 슬라이더 반복 조작을 통한 기준선 역산 차단.

---

## [Phases 25 ~ 28] — 로그라이크 유물 모드 (Relic Mode) 및 아르데코 비주얼
- **로그라이크 모드 추가 (RULE-036):** 클래식 룰 위에 8종의 고유 유물 및 암시장 상점 레이어 구축.
- **스타터 드래프트:** 매치 시작 시 3종 유물 중 1개 무료 선택 지원.
- **암시장 상점 (Black Market):** 라운드 사이 유물 구매 및 $5,000 리롤 지원. 통화량 보존(INV-002) 달성.
- **카드 오버랩 개편:** 4~8인 플레이 시 작은 플레이어 원형 초상화 렌더링 및 주사위 모서리 보호.
- **서체 확정:** 타이틀 `Stint Ultra Expanded`, 머니 `Playfair Display`, 타자기 `Special Elite`.

---

## [Phases 20 ~ 24] — Steam Deck 및 크로스 플랫폼 최적화
- **SteamDeckManager 오토로드:** SteamOS 자동 감지 및 1280×800 꽉 찬 화면 지원.
- **전력 프로파일:** 60fps 기본 / 30fps 절전 렌더링(`OS.low_processor_usage_mode`) 및 정적 펠트 셰이더 교체 지원.
- **InputModeManager 오토로드:** 마우스, 터치, 게임패드(XInput), 키보드 실시간 자동 전환.

---

## [Phases 1 ~ 19] — 코어 엔진 복원 및 듀얼 레이아웃 구축
- **JS 프로토타입 포팅:** 검증된 JavaScript 엔진을 GDScript로 1:1 비트 일치 포팅.
- **Mulberry32 PRNG:** 32-bit 결정론적 난수 생성기 및 52개 시드 골든 리플레이 109종 불변식 검증.
- **듀얼 레이아웃:** 가로 와이드(1280×720) 및 세로 모바일(720×1280) 동시 지원.
- **오디오 시스템:** 누아르 재즈 3트랙 BGM 루프 및 104종 사운드 에셋 시스템 구축.
- **듀얼 세이브 시스템:** 원자적 쓰기(Atomic Write) 기반 클래식/유물 모드 2슬롯 분리 저장.
