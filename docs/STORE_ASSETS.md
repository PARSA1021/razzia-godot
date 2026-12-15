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

## 2. 30초 트레일러

```
GODOT=/path/to/Godot_v4.3 bash tools/make_trailer.sh /tmp/zocari_trailer
```

- 촬영: 5인 클래식, 시드 11, 효과음만(음악 끔). 약 6분(영상 기록은 실시간보다 느림). 촬영본 `work/play.avi`가 있으면 다시 찍지 않음.
- 구성(30.0초): 오프닝 3초 → 첫 카드 5.6초 "시카고, 1927. 여섯 개의 술집." → 경찰 단속 5.5초 → 협상 창 3.9초 "나눠 가질까, 결투할까?" → 콤보 6.5초 "라이벌 7명 · 유물 18종 · 최대 8인 테이블" → 엔딩 5.5초 "스팀 위시리스트에 추가하세요".
- 자막 문구는 `tools/trailer_captions.py`, 자르는 시점은 `make_trailer.sh`의 `SEGS`. 촬영 로그(`work/play.log`)의 `EV f=…` 줄이 각 사건의 프레임 번호(÷30 = 초).
- 배경음: `menu_theme.ogg` 앞 30초(끝 2.5초 페이드아웃) + 게임 효과음.
- 스팀은 트레일러 첫 몇 초가 자동재생 미리보기로 쓰이므로, 업로드 때 오프닝을 줄여 게임 화면이 더 빨리 나오게 하는 버전도 고려.

## 3. 결과 카드 (게임 안)

게임이 끝난 화면 → "결과 카드 저장". 1200×675 PNG가 사진 폴더 안 `Zocari`(없으면 게임 데이터 폴더 `shares`)에 `zocari_날짜_시각.png`로 저장되고, 그 폴더가 열립니다. 미리보기: `tools/share_card_shots.gd`.
