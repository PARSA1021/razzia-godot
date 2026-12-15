# 스팀 상점 그림 · 트레일러 · 결과 카드 (v30)

모두 게임 안에 있는 그림과 실제 플레이 화면으로 만듭니다. 다시 만들 때 아래 명령만 실행하면 됩니다.

## 1. 캡슐 이미지

```
xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tools/capsule_art.gd -- out=/tmp/capsules
```

(창이 뜨는 PC에서는 `xvfb-run -a` 없이.) `only=header_capsule,small_capsule` 처럼 일부만 만들 수도 있습니다.

| 파일 | 크기 | Steamworks 칸 |
|---|---|---|
| header_capsule.png | 920×430 | Header Capsule |
| small_capsule.png | 462×174 | Small Capsule |
| main_capsule.png | 1232×706 | Main Capsule |
| vertical_capsule.png | 748×896 | Vertical Capsule |
| library_capsule.png | 600×900 | Library Capsule |
| library_hero.png | 3840×1240 | Library Hero (로고 없이 — 스팀이 로고를 따로 얹음) |
| library_logo.png | 1280×720, 투명 | Library Logo |
| trailer_title.png / trailer_end.png | 1920×1080 | 트레일러 오프닝 · 엔딩 |

스팀 규칙: 캡슐에는 게임 이름(로고) 말고 글자를 넣지 않습니다 — 평점, "할인", "신작" 같은 문구 금지. 스몰 캡슐은 작게 보여도 이름이 읽혀야 해서 카드 그림 없이 로고만 크게.

## 2. 30초 트레일러 (v31)

```
GODOT=/path/to/Godot_v4.3 bash tools/make_trailer.sh /tmp/zocari_trailer
```

**촬영** — `tools/trailer_shoot.gd`(감독 모드)가 내 자리를 실제 화면으로 플레이합니다: 커서가 움직여 카드에 올라가고(호버), 고르고, PLAY · 제안 전달 · 주사위 · 구매 확인을 누릅니다. 봇 모드에서는 빠지는 연출(차례 안내, 협상·결투 창, 암시장, 컷신)이 모두 찍힙니다. 2560×1440이라 1080p 안에서 1.33배까지는 화질 손실 없이 확대할 수 있습니다. 같은 테이크·시드는 같은 영상(프레임 고정).

| 테이크 | 내용 | 길이 |
|---|---|---|
| story | 튜토리얼 무대 테이블: 1R 단독 차지, 2R 제안 → 거절 → 주사위 결투 승리, 3R 내 단속 + 잭팟 | 72초 |
| relic | 신디케이트 런: 시작 유물 고르기, 헤드라인, 암시장 구매 확인, 콤보 ×5 | 138초 |
| classic | 8인 테이블 | 40초 |

**편집** — `tools/trailer/edl.py`(컷 목록, 프레임 단위) → `tools/trailer/compose.py`(렌더 · 믹스).

| 시간 | 장면 | 자막 |
|---|---|---|
| 0.0 | 콜드 오픈: "단속!" 도장 클로즈업 (흔들림 · 플래시 · 저음 붐) | — |
| 1.5 | 타이틀 | 시카고, 1927. |
| 2.7 | 술집 여섯 곳을 훑는 팬 | 여섯 개의 술집. 오늘 밤의 판돈. |
| 4.7 | 카드 고르기 → PLAY | 카드는 한 장. |
| 6.5 | 단독 차지 | 혼자면 — 전부 내 것. |
| 8.4 | 협상 창 | 겹치면 — 협상. |
| 10.2 | 주사위 결투 (약한 슬로모션, 승리 순간 플래시) | 결렬되면 — 결투. |
| 12.8 | 암전 · 사이렌 · 라이저 | 그런데… |
| 13.5 | 단속 전체 (음악 드롭) | 경찰 한 장이 판을 뒤집는다. |
| 16.3 | 몽타주 8컷, 117.5 BPM 두 박마다 컷: 잭팟 · 라이벌 · 유물 · 암시장 · 헤드라인 · 콤보 ×5 · 8인 · 순위 | 라이벌 7명 / 유물 18종 / 매 라운드, 새 소식 / 최대 8인 테이블 |
| 24.5 | 로고 애니메이션 (ZOCARI가 박자에 착지) · 위시리스트 | — |

- 그림: 카메라 푸시인·팬, 충격 순간 흔들림과 흰 플래시, 프레임 블렌딩 슬로모션, 대비 · 비네트 그레이딩, 어두운 판 위의 키네틱 자막(한국어 + 영어).
- 소리: 각 테이크의 실제 효과음 + `tension_loop`(도입) → `final_round_loop`(단속에서 드롭, 몽타주 컷이 박자에 맞음) + 직접 합성한 효과음(`tools/trailer/sfx_synth.py`: 저음 붐, 라이저, 휙 소리, 스웰). 컴프레서 → −14 LUFS, 피크 −1 dB 근처(스팀·유튜브 기준).
- 고치기: 자막·컷 길이는 `edl.py`만 바꾸고 `compose.py`를 다시 실행(바뀐 컷만 지우면 나머지는 재사용). 각 컷 가운데 장면 미리보기: `compose.py WORK out.mp4 --stills`.

## 3. 결과 카드 (게임 안)

게임이 끝난 화면 → "결과 카드 저장". 1200×675 PNG가 사진 폴더 안 `Zocari`(없으면 게임 데이터 폴더 `shares`)에 `zocari_날짜_시각.png`로 저장되고, 그 폴더가 열립니다. 미리보기: `tools/share_card_shots.gd`.
