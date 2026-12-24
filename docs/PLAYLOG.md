# 로컬 플레이 기록 (v16)

## 무엇을, 왜
이 기록은 실제 사람 플레이를 모으기 위한 것입니다. Phase 1–3의 수치는 모두 AI끼리 돌린 시뮬레이션이라, 사람이 실제로 어떻게 플레이하는지는 아무것도 말해 주지 않습니다.

모으고 싶은 것은 다음과 같습니다.
- 판 길이
- 협상 수락률
- 결투 빈도
- 유물·공작 사용
- 첫 유물 판 단계

## 개인정보
- 기록은 **기기 안에만** 남습니다 (`user://playlog.json`). 네트워크 전송 코드는 없습니다.
- 다음 항목은 저장하지 **않습니다**.
  - 플레이어·라이벌 이름
  - 시드
  - 날짜 (월 단위만 저장)
  - 기기 정보
  - 입력한 텍스트
- 최대 300판까지 보관하고, 오래된 것부터 지웁니다. 300판이 다 차도 약 130 KB입니다.
- 기록 화면 아래 "플레이 기록 N판 · 지우기" 버튼을 두 번 누르면 즉시 삭제됩니다.
- 자동 저장을 끈 경우와 튜토리얼에서는 기록하지 않습니다.

## 한 판의 항목 (`ui/playlog.gd` `entry_for`)
- **설정:** mode, players, difficulty, adaptive, heat, intro (유물 판 단계), daily
- **진행:** rounds, secs, resumed (이어하기였는지)
- **결과:** won, rank
- **내 협상:**
  - proposals: 내가 한 제안
  - offersToMe: 받은 제안
  - accepted: 수락
  - duelCalls: 결투 선언
- **결투:** duels, duelWins
- **라운드:** raids, shutOut, soloWins
- **라이벌의 반응:**
  - rivalAccepts: 라이벌이 내 제안을 수락
  - rivalDuels: 라이벌이 결투로 맞섬
- **유물:** relicsBought, relicsSold, rerolls, bossCounters, relics (산 유물 id), contraband (공작 id별 사용 횟수)

## 보는 법
기기에서 `playlog.json`을 복사한 뒤 아래 명령을 실행합니다.
```
python3 tools/playlog_report.py playlog.json
```
모드·인원별로 다음을 표로 보여 줍니다.
- 판 수, 승률
- 새로 시작한 판의 중앙 플레이 시간
- 내 수락률, 라이벌이 내 제안을 받아들인 비율

그 아래에 유물·공작 사용 집계가 이어집니다.

## 한계
- 표본이 한 사람(한 기기)뿐입니다. 여러 사람의 기록은 각자 파일을 보내 줘야 모을 수 있습니다.
- 이어하기 판의 secs는 마지막 세션 시간만 담습니다. 그래서 시간 통계에서는 이 판들을 뺍니다.
