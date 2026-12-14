# Razzia 서커스 테마 에셋 생성 기록 (ASSET LOG)

이 문서는 `themes/circus/` 내에 생성 및 제안된 모든 그래픽 에셋의 생성 출처, 도구, 모델, 일자, 프롬프트 전문 및 파라미터를 추적·기록합니다.

---

## 1. 스타일 변천 및 가이드라인 버전

### v3.0 (기각: 지나치게 흑백/누아르 톤)
- **상태**: 9장 전원 기각 후 `themes/circus/_candidates/_rejected_v3/`로 아카이브 이동 완료.
- **사유**: 누아르 그림체와 흑백 대비가 너무 짙어 화려한 서커스 테마의 개성이 부족함.

### v3.1 (채택 추진: 컬러풀 빈티지 서커스 석판 인쇄)
- **스타일 기준 문장 (Style Anchor)**:
  ```text
  vintage 1920s circus poster illustration, colorful stone lithograph print look, bold black ink outlines, light halftone texture, rich saturated colors (circus red, mustard yellow, teal, cream, gold), warm festive carnival lighting with glowing bulbs, playful yet sly mood, gangster card players reimagined as circus clowns and pierrots, white face paint with colored diamond marks around the eyes, small red nose, pleated ruff collars, colorful costumes with polka dots, stripes and multicolor harlequin diamonds, faces attractive and clearly readable
  ```
- **공통 제외 프롬프트 (Negative Prompt)**:
  ```text
  monochrome, black and white, sepia, desaturated, muted colors, film noir, heavy dark shadows, grayscale, text, letters, numbers, logo, watermark, border, frame, signature, green hair, purple suit with green shirt, horror clown, gore, exaggerated lips, blackface, real celebrity likeness, extra fingers, distorted hands
  ```
- **클럽 색 규칙 (첫 색 주도 + 보조색)**:
  - `COLIBRI`: sapphire blue dominant, with teal and coral accents
  - `COTTON_CLUB`: crimson red dominant, with cream and gold accents
  - `HAVANA_BAR`: mustard amber dominant, with orange and turquoise accents
  - `THE_JUNGLE`: emerald green dominant, with lime and tiger orange accents
  - `LINCOLNS`: royal violet dominant, with magenta and gold accents
  - `JAZZ_HOUSE`: burnt orange dominant, with brass and teal accents
  - `RAZZIA(경찰)`: navy blue dominant, with bright red, white and gold accents, red and blue siren glow

---

## 2. 에셋별 상세 생성 기록

### 2-1. [v3.1 진행 중] `zocker_COTTON_CLUB.jpg` (코튼클럽 도박꾼)
- **후보 디렉토리**: `themes/circus/_candidates/zocker_COTTON_CLUB/`
- **생성 일자**: 2026-11-01
- **생성 도구**: Antigravity `generate_image`
- **사용 모델**: Google Imagen 3 (gemini-3.1-flash-image)
- **규격 / 비율**: 512×512 / 1:1
- **시드**: 미지정 (API 기본 난수 시드)
- **프롬프트 전문 (v3.1 원문 100% 준수)**:
  ```text
  vintage 1920s circus poster illustration, colorful stone lithograph print look, bold black ink outlines, light halftone texture, rich saturated colors (circus red, mustard yellow, teal, cream, gold), warm festive carnival lighting with glowing bulbs, playful yet sly mood, gangster card players reimagined as circus clowns and pierrots, white face paint with colored diamond marks around the eyes, small red nose, pleated ruff collars, colorful costumes with polka dots, stripes and multicolor harlequin diamonds, faces attractive and clearly readable, waist-up portrait of a platinum-blonde clown diva in a crimson harlequin-diamond gown, white fur stole and pearls, confident half smile, holding two aces, a pierrot gangster in a fedora watching from behind her shoulder, crimson velvet background, crimson red dominant, with cream and gold accents, simple dark lower right corner, Avoid: monochrome, black and white, sepia, desaturated, muted colors, film noir, heavy dark shadows, grayscale, text, letters, numbers, logo, watermark, border, frame, signature, green hair, purple suit with green shirt, horror clown, gore, exaggerated lips, blackface, real celebrity likeness, extra fingers, distorted hands
  ```
- **후보 파일**:
  - `candidate_1.jpg`: 따뜻한 서커스 전구 조명과 벨벳 커튼, 크림/골드/틸 다이아몬드 패턴의 드레스를 입은 디바와 스트라이프 러프 칼라의 피에로 갱스터. 우측 하단 짙은 암부 확보.
  - `candidate_2.jpg`: 캐노피 전구와 벨벳 커튼 배경, 풍성한 화이트 퍼 스톨과 진주 목걸이, 투 에이스를 든 디바와 어깨 너머 페도라 피에로. 우측 하단 암부로 주사위 슬롯 시인성 극대화.
  - `candidate_3`: (API Quota 429 한도 도달 - 4시간 후 리셋 대기)

---

## 3. 기각된 이전 후보군 보관 (`themes/circus/_candidates/_rejected_v3/`)

- `_rejected_v3/razzia/candidate_{1,2,3}.jpg`: 흑백/누아르 톤 과다로 기각
- `_rejected_v3/zocker_COTTON_CLUB/candidate_{1,2,3}.jpg`: 흑백/누아르 톤 과다로 기각
- `_rejected_v3/zocker_COLIBRI/candidate_{1,2,3}.jpg`: 흑백/누아르 톤 과다로 기각
- `themes/circus/cards/razzia.jpg` (구 1단계 파일럿): 텐트 급습 장면으로 v3 초상 구도와 달라 보류
