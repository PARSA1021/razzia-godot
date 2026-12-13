# 최적화 Phase 1 (v17): 리소스 조사와 안전한 정리

v16(3b32327)을 기준으로 시작했습니다. 브랜치는 `cur`이고, 시작할 때 미커밋 변경은 없었습니다.

표기 규칙은 다음과 같습니다.
- **[사실]** 파일과 코드에서 직접 확인한 것
- **[측정]** 이 저장소에서 실제로 돌려 얻은 수치
- **[미검증]** 아직 확인하지 못한 것

## 1. 조사 방법
- **런타임 참조:** 게임 코드(`ui/ engine/ ai/ controller/ platform/ i18n/`), 씬, 리소스, `project.godot`에서 다음 세 가지를 찾았습니다.
  - `res://` 전체 경로
  - 동적으로 조립하는 경로(`ui/theme_assets.gd`, `tools/check_paths.py`의 DYNAMIC 목록)
  - `class_name` 사용
- **개발 전용 참조:** `tests/`와 `tools/`의 참조는 따로 셌습니다.
- **효과음:** `ui/audio.gd` 표에 있는 이름마다 게임 코드에서 실제로 재생하는지 확인했습니다. `coin2~4`는 `VARIANTS`로 무작위 선택됩니다.
- **중복:** 모든 리소스의 SHA-1을 비교했습니다. 초상화는 얼굴(256)과 상반신(384)을 같은 크기로 줄여 비교했습니다.
- **빌드 크기:** 실제 PCK를 내보내 측정했습니다(`--export-pack`). 파일별 크기는 `tools/pck_report.py`로 PCK 목차를 읽어 구했습니다.

## 2. 분류 결과

### KEEP: 게임이 사용 (전부 참조 확인)
| 종류 | 개수 | 원본 크기 |
|---|---:|---:|
| 술집·카드 일러스트 (jpg 768×1024) | 13 | 4.2 MB |
| 캐릭터 얼굴 256 / 상반신 384 (png, 알파 사용) | 7 + 7 | 2.5 MB |
| 아이콘 (svg) | 57 | 0.5 MB |
| 음악 5 + 효과음 48 | 53 | 5.4 MB |
| 글꼴 (v16에서 정리 완료) | 7 | 5.4 MB |

- 내용이 같은 파일은 0건입니다.
- 얼굴과 상반신 초상화는 구도가 다른 별도 그림이라 둘 다 필요합니다.
- 효과음 이름 표에서 재생되지 않는 이름도 0건입니다.

### SAFE TO REMOVE: 삭제함
| 파일 | 크기 | 근거 |
|---|---:|---|
| `ui/cards/Card.tscn`, `HandCard.tscn`, `LocationCard.tscn`, `EventCard.tscn` | 4.6 KB | 게임·테스트·도구 어디서도 인스턴스화하지 않음. 실제 카드는 `ui/card_view.gd`가 그림 |
| `ui/cards/hand_card.gd`, `location_card.gd` | 6.3 KB | 위 씬에서만 쓰임 |
| `ui/modal_screen.gd` | 3.2 KB | 예전 모달 베이스. 지금은 `ModalFrame`이 그 역할을 하고 참조는 0 |

- `ui/cards/card.gd`(BaseCard)와 `event_card.gd`는 남겼습니다. `card_view.gd`가 경찰 카드 테두리 그리기 함수를 가져다 쓰기 때문입니다.
- 삭제한 파일은 합계 14.1 KB입니다.

### POSSIBLE UNUSED: 저장소에 유지, 빌드에서 제외
| 파일 | 이유 |
|---|---|
| `themes/circus/cards/razzia.jpg` (108 KB) | 서커스 테마는 이미 제거됐고(설정 메뉴에서 빠진 것을 `qa_relic_and_menu_test`가 확인), `ThemeAssets`는 이제 `res://assets`만 봅니다. 하지만 개발용 캡처 도구 2개(`tools/capture_theme_demo.gd`, `capture_felt_candidates.gd`)가 아직 이 테마를 가리킵니다. |

### DEVELOPMENT ONLY: 빌드에서 제외
| 폴더 | 이전 빌드에 들어가던 크기 |
|---|---:|
| `tests/` (골든 기록 JSON 포함) | 2.98 MB |
| `tools/` | 0.05 MB |
| `themes/` | 0.11 MB |

- `docs/`, `tools/font_src/`, `themes/circus/_candidates/`는 이미 `.gdignore` 때문에 빌드에 들어가지 않았습니다.
- `*.md`, `*.py`, `*.sh`도 제외 규칙에 넣었습니다.

## 3. 출시 빌드 분리
- [사실] 지금까지 저장소에 `export_presets.cfg`가 없었습니다. 그래서 에디터 기본값으로 내보내면 테스트 스크립트와 골든 데이터까지 같이 들어갔습니다.
- [사실] 새 `export_presets.cfg`에는 Windows Desktop, Linux, Steam Deck(Linux, `steamdeck` 기능 태그) 프리셋을 넣었습니다.
  - 모두 위 제외 규칙을 씁니다.
  - 스크립트는 압축된 토큰 형식(`script_export_mode=2`)으로 내보냅니다.
- [사실] 게임 코드는 `res://tests`, `tools`, `themes`, `docs`를 런타임에 읽지 않습니다. 이것은 grep으로 확인했습니다.

## 4. 빌드 크기 [측정]
| | PCK | 파일 수 |
|---|---:|---:|
| v16 (프리셋 없음, 에디터 기본) | 28.70 MB | 676 |
| v17 Linux / Windows / Steam Deck | 25.20 MB | 456 |

- PCK가 3.50 MB(12%) 줄었습니다.
- 실행 파일 템플릿은 이 환경에 없어서 PCK만 측정했습니다. 엔진 바이너리는 어느 경우든 같은 크기가 더해집니다.

v17 PCK 안의 구성은 다음과 같습니다.
| 항목 | 크기 |
|---|---:|
| 텍스처 (.ctex) | 14.88 MB |
| 음악·효과음 | 5.12 MB |
| 글꼴 | 3.33 MB |
| 스크립트·씬 | 약 0.9 MB |

## 5. Phase 2로 넘기는 것: 측정은 했고, 아직 바꾸지 않음
- **텍스처:** 일러스트 13장과 초상화 14장이 모두 무손실로 가져오기(import) 설정돼 있습니다(`compress/mode=0`).
  - 원본은 350 KB 안팎의 JPG인데, 빌드에서는 장당 약 1.1 MB가 됩니다.
  - [측정] 같은 13장을 WebP 품질 90으로 저장하면 3.4 MB입니다. 지금 빌드에서는 약 12 MB입니다.
  - 일러스트 품질에 민감한 부분이라, 화면 비교 캡처를 보고 Phase 2에서 결정합니다.
- **효과음 WAV 13개:** 무압축 PCM(0.58 MB)입니다. 짧은 효과음이라 메모리 상주가 맞고, 바꿀 이유가 약합니다.
- **표시 크기 대비 해상도:** 카드는 768×1024로 들여오지만, 화면에서는 그보다 훨씬 작게 그려집니다. VRAM 사용량과 축소할 때의 화질은 Phase 2에서 측정합니다.

## 6. 기기별 현재 상태 (2-2)
| 환경 | 이번에 확인한 것 | 상태 |
|---|---|---|
| Linux PC (이 작업 환경) | 헤드리스 테스트와 xvfb 소프트웨어 렌더링 캡처 | 확인 |
| Windows PC | — | [미검증] 실제 기기 없음 |
| Steam Deck | `SteamDeckManager`의 감지·품질 프리셋 코드만 읽음 | [미검증] 실기기 없음 |
| Xbox / PlayStation 패드 | `InputModeManager`의 코드와 기존 게임패드 시뮬레이션 테스트(합성 입력) | [미검증] 실제 패드 없음 |
| 저사양 PC | — | [미검증] |

[사실] 이미 있는 기반은 다음과 같습니다. 새로 만들지 않고 Phase 2–4에서 확장합니다.
- `SteamDeckManager`: 품질 HIGH / BALANCED / BATTERY / LOW
  - FPS 상한: 무제한 / 60 / 40 / 30
  - 저전력 모드, VSync 제어
- `InputModeManager`: 마지막 입력 장치 감지(스틱 데드존, 마우스 12px 기준), 패드 연결 신호, 버튼 안내 문자열
- `ModalStack`

## 7. 검증
- [측정] 스크립트 144개 파싱 성공, `check_paths` 문제 0건
- [측정] 삭제 후 전체 테스트 72개 모두 통과 (13분 31초)
