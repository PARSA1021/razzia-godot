# Razzia 서커스 테마 에셋 생성 기록 (ASSET LOG)

이 문서는 `themes/circus/` 내에 생성 및 제안된 모든 그래픽 에셋의 생성 출처, 도구, 모델, 일자, 프롬프트 전문 및 파라미터를 추적·기록합니다.

---

## 1. 개요 및 공통 사양

- **스타일 기준 문장 (Style Anchor)**:
  ```text
  1920s prohibition-era noir comic art reimagined as a traveling circus underworld, bold confident black ink outlines, visible halftone dot shading, aged cream paper grain, limited muted palette with one strong accent color, dramatic single-source lighting with deep shadows, elegant art-deco details, characters wear white clown face paint with thin black diamond marks above and below the eyes, a small round red nose and a pleated white ruff collar, faces remain attractive and clearly readable, mood: glamorous, sly and dangerous rather than scary
  ```
- **공통 제외 프롬프트 (Negative Prompt)**:
  ```text
  text, letters, words on signs, numbers, logo, watermark, card frame, border, signature, green hair, purple suit with green shirt, glasgow smile, horror clown, gore, blood, exaggerated lips, blackface, extra fingers, fused hands, blurry face, modern clothing
  ```
- **도구 및 모델**: Google Antigravity `generate_image` (Google Imagen 3 API)
- **카드 규격**: 512×512, 종횡비 1:1, RGB JPEG, 우측 하단 128×128 주사위 칸 여백 확보

---

## 2. 에셋별 상세 생성 기록

### 2-1. [기존 1단계 파일럿] `razzia.jpg` (텐트 급습 버전)
- **파일명**: `themes/circus/cards/razzia.jpg` (구버전)
- **생성 일자**: 2026-11-01
- **생성 도구**: Antigravity `generate_image`
- **사용 모델**: Google Imagen 3
- **규격 / 비율**: 512×512 / 1:1
- **시드**: 미지정 (API 기본 난수 시드)
- **프롬프트 전문**:
  ```text
  1920s vintage lithograph of circus police raid, dramatic noir lighting, circus tent, stylized mobster clowns arrested, bold ink outlines, vintage comic grain, muted colors, accent red, empty lower-right corner, 1:1 square
  ```
- **상태 및 비고**: 1단계 파이프라인 검증용 파일럿. 텐트 급습 전경 구도로, v3 가이드라인의 "경찰 광대 초상" 구도와 달라 2단계에서 재합성 후보 3장으로 대체 예정.

---

### 2-2. [2단계 후보] `razzia.jpg` (경찰 광대 초상)
- **후보 디렉토리**: `themes/circus/_candidates/razzia/`
- **생성 일자**: 2026-11-01
- **생성 도구**: Antigravity `generate_image`
- **사용 모델**: Google Imagen 3
- **규격 / 비율**: 512×512 / 1:1
- **시드**: 미지정 (API 기본 난수 시드)
- **프롬프트 전문 (v3 원문 100% 준수)**:
  ```text
  1920s prohibition-era noir comic art reimagined as a traveling circus underworld, bold confident black ink outlines, visible halftone dot shading, aged cream paper grain, limited muted palette with one strong accent color, dramatic single-source lighting with deep shadows, elegant art-deco details, characters wear white clown face paint with thin black diamond marks above and below the eyes, a small round red nose and a pleated white ruff collar, faces remain attractive and clearly readable, mood: glamorous, sly and dangerous rather than scary, waist-up portrait of a stern clown police officer, navy peaked cap with a gold star badge, navy uniform with brass buttons, blue-and-white pleated ruff collar, small red nose, a brass whistle on a chain, holding a red-and-white striped baton, leaning on a police car at night, red and blue siren glow from both sides, accent color navy blue, simple dark lower right corner, Avoid: text, letters, words on signs, numbers, logo, watermark, card frame, border, signature, green hair, purple suit with green shirt, glasgow smile, horror clown, gore, blood, exaggerated lips, blackface, extra fingers, fused hands, blurry face, modern clothing
  ```
- **후보 파일**:
  - `candidate_1.jpg`: 정면 응시, 보닛에 비스듬히 기댄 포즈, 양방향 경광등 반사
  - `candidate_2.jpg`: 은근한 미소의 경찰 광대, 경광등 서치라이트 강조, 우측 하단 짙은 그림자
  - `candidate_3.jpg`: 밤의 아르데코 빌딩 배경, 배턴을 양손으로 쥔 단단한 구도

---

### 2-3. [2단계 후보] `zocker_COTTON_CLUB.jpg` (코튼클럽 도박꾼)
- **후보 디렉토리**: `themes/circus/_candidates/zocker_COTTON_CLUB/`
- **생성 일자**: 2026-11-01
- **생성 도구**: Antigravity `generate_image`
- **사용 모델**: Google Imagen 3
- **규격 / 비율**: 512×512 / 1:1
- **시드**: 미지정 (API 기본 난수 시드)
- **프롬프트 전문 (v3 원문 100% 준수)**:
  ```text
  1920s prohibition-era noir comic art reimagined as a traveling circus underworld, bold confident black ink outlines, visible halftone dot shading, aged cream paper grain, limited muted palette with one strong accent color, dramatic single-source lighting with deep shadows, elegant art-deco details, characters wear white clown face paint with thin black diamond marks above and below the eyes, a small round red nose and a pleated white ruff collar, faces remain attractive and clearly readable, mood: glamorous, sly and dangerous rather than scary, waist-up portrait of a platinum-blonde clown diva in a crimson harlequin-diamond gown, white fur stole and pearls, confident half smile, holding two aces, a pierrot gangster in a fedora watching from behind her shoulder, crimson velvet background, accent color crimson red, simple dark lower right corner, Avoid: text, letters, words on signs, numbers, logo, watermark, card frame, border, signature, green hair, purple suit with green shirt, glasgow smile, horror clown, gore, blood, exaggerated lips, blackface, extra fingers, fused hands, blurry face, modern clothing
  ```
- **후보 파일**:
  - `candidate_1.jpg`: 서커스 포스터와 룰렛 배경, 양손에 2장의 에이스를 든 디바
  - `candidate_2.jpg`: 벨벳 커튼과 상단 조명, 퍼 스톨을 두른 디바와 어깨 너머 갱스터 피에로
  - `candidate_3.jpg`: 대담한 시선, 다이아몬드 패턴 드레스와 진주 목걸이, 선명한 투 에이스

---

### 2-4. [2단계 후보] `zocker_COLIBRI.jpg` (콜리브리 도박꾼)
- **후보 디렉토리**: `themes/circus/_candidates/zocker_COLIBRI/`
- **생성 일자**: 2026-11-01
- **생성 도구**: Antigravity `generate_image`
- **사용 모델**: Google Imagen 3
- **규격 / 비율**: 512×512 / 1:1
- **시드**: 미지정 (API 기본 난수 시드)
- **프롬프트 전문 (v3 원문 100% 준수)**:
  ```text
  1920s prohibition-era noir comic art reimagined as a traveling circus underworld, bold confident black ink outlines, visible halftone dot shading, aged cream paper grain, limited muted palette with one strong accent color, dramatic single-source lighting with deep shadows, elegant art-deco details, characters wear white clown face paint with thin black diamond marks above and below the eyes, a small round red nose and a pleated white ruff collar, faces remain attractive and clearly readable, mood: glamorous, sly and dangerous rather than scary, waist-up portrait of a scheming pierrot in a navy three-piece suit and navy fedora, chin resting on one gloved hand, a single playing card held between two fingers, sly sideways glance, blurred sapphire-lit jazz lounge behind, accent color sapphire blue, simple dark lower right corner, Avoid: text, letters, words on signs, numbers, logo, watermark, card frame, border, signature, green hair, purple suit with green shirt, glasgow smile, horror clown, gore, blood, exaggerated lips, blackface, extra fingers, fused hands, blurry face, modern clothing
  ```
- **후보 파일**:
  - `candidate_1.jpg`: 사파이어 블루 조명의 재즈 라운지, 손에 카드를 쥐고 턱을 괸 꾀 많은 피에로
  - `candidate_2.jpg`: 바 카운터와 아르데코 샹들리에 조명, 클로버 2 카드를 쥔 피에로
  - `candidate_3.jpg`: 스트라이프 네이비 수트, 담배 연기와 테이블 촛불이 은은한 재즈 라운지
