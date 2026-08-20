# 001. 초기 아키텍처 설계

## 1. 개요

### 목적
한국투자증권(KIS) Open API를 이용한 주식 자동매매 엔진과, 매매 현황을 실시간으로 확인할 수 있는 대시보드를 구축한다.

### 범위
- 매매 엔진(Go): 시세 수신, 리스크 체크, 주문 실행, 포지션/잔고 관리, kill-switch
- 대시보드(Next.js/React): 포지션/주문/체결/손익/시스템 상태 조회
- 데이터 저장: PostgreSQL (주문/체결/이벤트 감사 추적)
- 배포: 로컬 PC 상시 구동

### 목표 / 비목표
- 목표: 모의투자를 기본값으로 안전하게 자동매매 로직을 검증하고, 실거래 전환 시에도 리스크 한도와 kill-switch로 보호되는 구조를 만든다.
- 비목표(이번 단계 아님): 클라우드 배포, 다중 사용자/다중 계좌 지원, 고빈도매매 수준의 지연시간 최적화.

## 2. 시스템 아키텍처 개요

```
                     ┌─────────────────────────┐
                     │   한국투자증권 KIS API    │
                     │   (REST + WebSocket)     │
                     └───────────┬─────────────┘
                                 │
                     ┌───────────▼─────────────┐
                     │      engine (Go)         │
                     │  marketdata / order /    │
                     │  risk(kill-switch) /      │
                     │  position / account /     │
                     │  storage / api(REST+WS)   │
                     └───────┬───────────┬───────┘
                             │           │
                     ┌───────▼───┐   ┌───▼─────────┐
                     │ PostgreSQL │   │ dashboard    │
                     │ (감사로그) │   │ (Next.js)    │
                     └────────────┘   └──────────────┘

                  전체가 로컬 PC 한 대에서 상시 구동
```

## 3. 매매 엔진 모듈 구성 (계획)

실제 코드는 별도 코드 작업 단계에서 작성하며, 아래는 설계상 예정된 모듈 역할이다.

| 모듈 | 역할 |
|---|---|
| `config` | env/config 로딩 및 검증 (리스크 한도, kill-switch 임계값 등 — 하드코딩 금지 원칙 반영) |
| `kis` | KIS REST/WebSocket 클라이언트: 인증, 토큰 재발급, 시세/체결통보 구독 |
| `marketdata` | 시세 수신 정규화 및 내부 배포(fan-out) |
| `order` | 주문 생성/취소/정정, 주문 상태 머신 |
| `risk` | 사전 리스크 체크, kill-switch 상태 머신 |
| `position` | 체결 기반 포지션 집계 |
| `account` | 잔고/계좌 스냅샷 관리 |
| `strategy` | 매매 신호 생성 (초기엔 자리만 확보, 로직은 추후 결정) |
| `storage` | PostgreSQL 리포지토리 (주문/체결/이벤트/포지션) |
| `api` | 대시보드에 노출하는 REST + WebSocket 서버 |
| `eventbus` | 내부 모듈 간 pub/sub (goroutine/channel 기반) |
| `logging` | 구조화 로깅 + 민감정보 마스킹 |

## 4. KIS API 연동 설계

- **REST 토큰**: 발급된 access token은 재기동 시에도 재사용하고, 만료 임박 시에만 재발급한다 (KIS는 과도한 재발급 요청을 제한).
- **WebSocket approval key**: REST 토큰과 별도로 발급/관리하는 흐름을 명시적으로 구현한다.
- **재연결/백오프**: WS 연결이 끊기면 지수 백오프로 재시도하고, 재연결 시 기존 구독 채널을 다시 구독한다. 재연결 전후로 중복 메시지가 올 수 있어 이벤트 ID/시각 기반 중복 제거를 고려한다.
- **모의투자 vs 실거래**: 계좌 종류에 따라 엔드포인트/응답 형식이 다를 수 있으므로 구현 시점에 실제 응답을 검증한다. 기본값은 항상 모의투자(`KIS_MODE=paper`)이며, 실거래 전환은 명시적 설정 변경이 필요하다 (CLAUDE.md 실거래 안전장치 규칙).
- **체결통보 암호화**: 일부 실시간 push 메시지는 세션별로 암호화되어 오므로 일반 JSON 파싱과 별도의 복호화 처리가 필요하다.

## 5. 리스크 관리 / Kill Switch 설계

- 모든 주문 실행 전 `risk` 모듈이 잔고/포지션 한도를 체크한다.
- kill-switch 트리거 조건(예시, 구현 시 확정): 연속 손실 횟수 초과, API 오류/응답 지연 반복, 리스크 한도 위반.
- 트리거 시 신규 주문을 즉시 차단하고 `system_events`/`kill_switch_log`에 기록한다.
- 수동 리셋은 대시보드의 확인(confirmation) 절차를 거쳐야 하며, 리셋 이력도 로그로 남긴다.
- 모든 한도 값은 config에서 로딩하며 코드에 하드코딩하지 않는다.

## 6. 데이터 저장소 설계 (PostgreSQL)

| 테이블 | 핵심 컬럼 |
|---|---|
| `orders` | id, broker_order_id, symbol, side, order_type, quantity, price, status, mode(paper/real), created_at, submitted_at, canceled_at, reject_reason |
| `executions` | id, order_id(FK), broker_execution_id, symbol, quantity, price, fee, executed_at |
| `positions_snapshot` | id, symbol, quantity, avg_price, market_value, unrealized_pnl, realized_pnl, mode, snapshot_at |
| `account_balance_history` | id, cash_balance, total_equity, mode, snapshot_at |
| `system_events` | id, event_type(kill_switch_triggered/reset, api_error, ws_disconnect/reconnect, token_refresh, risk_limit_breach), severity, message, metadata(jsonb), created_at |
| `kill_switch_log` | id, trigger_reason, triggered_at, reset_at, reset_by(auto/manual), notes *(system_events로 통합할지는 구현 시 결정)* |
| `config_snapshot` | id, limit_type, limit_value, effective_from, effective_to *(한도 변경 이력 감사용)* |
| `daily_pnl_summary` | date, mode, realized_pnl, unrealized_pnl, fees, trade_count *(대시보드 차트용 롤업)* |

마이그레이션은 `engine/migrations/`에 SQL 파일로 순서대로 관리한다 (구현 단계에서 생성).

## 7. 엔진 ↔ 대시보드 통신 계약

**REST**
- `GET /api/v1/health` — 엔진 상태, 모드(paper/real), 장중 여부
- `GET /api/v1/system/status` — kill-switch 상태, 트리거 사유
- `POST /api/v1/system/kill-switch/reset` — 수동 리셋 (인증 필요)
- `GET /api/v1/positions` — 현재 포지션
- `GET /api/v1/orders`, `GET /api/v1/orders/{id}` — 주문 목록/상세
- `GET /api/v1/executions` — 최근 체결
- `GET /api/v1/account/balance`, `GET /api/v1/account/pnl` — 잔고/손익
- `GET /api/v1/config/limits` — 현재 리스크 한도 (조회 전용)
- `GET /api/v1/events` — 시스템 이벤트 로그

**WebSocket**
- 단일 `/ws` 엔드포인트, `{"action":"subscribe","channels":[...]}`으로 구독
- 채널: `positions`, `orders`, `executions`, `pnl`, `system_status`
- 메시지 포맷: `{ channel, type, timestamp, data }`

**인증**: 로컬 단일 사용자 환경이지만, kill-switch 리셋 등 민감한 엔드포인트는 `.env`의 공유 시크릿 토큰(`ENGINE_API_TOKEN`)으로 보호한다.

## 8. 대시보드 화면 구성 (예정)

- 개요: 손익 요약 + kill-switch 상태 배너
- 포지션: 현재 보유 종목/평가손익
- 주문: 주문 내역/필터
- 시스템: 엔진 상태, kill-switch 이력, 리셋 버튼

실시간성이 필요한 값(포지션/주문/체결/pnl/시스템 상태)은 WebSocket으로, 과거 조회/필터링은 REST로 가져온다.

## 9. 환경 및 배포

- local / staging(모의투자) / production(실거래) 3단계로 환경을 분리한다 (`KIS_MODE`, DB 연결 등 env로 구분).
- **로컬 PC 상시 구동의 함의**:
  - PC가 꺼지거나 절전 상태가 되면 매매가 즉시 중단된다 — 이는 설계상 허용된 제약으로 명시한다.
  - 기동 시 KIS 실제 잔고/포지션과 Postgres 상태를 비교하는 **재조정(reconciliation)** 과정을 거치고, 완료 전까지 신규 주문을 차단한다.
  - 대시보드는 외부에 노출하지 않고 localhost 또는 LAN 내부에만 바인딩한다.

## 10. 로깅 / 모니터링

- 모든 주문/체결/취소/kill-switch 이벤트는 감사 추적 가능하도록 로그를 남긴다.
- API 키, 계좌번호, 잔고 등 민감정보는 로그에 마스킹 처리 후 남긴다.

## 11. 테스트 전략

- 매매/주문 관련 신규 로직은 유닛 테스트를 필수로 작성한다.
- 실거래에 영향을 주는 로직은 모의투자 시나리오 테스트를 통과해야 병합한다.
- kill-switch 트리거/리셋 시나리오는 우선순위 높은 테스트 케이스로 다룬다.

## 12. 미해결 질문 및 리스크

- KIS REST 토큰 재발급 정책(허용 빈도) 확인 필요 — 구현 시 재사용 전략 확정
- WS approval key 갱신 주기 및 실패 시 처리 방식
- 모의투자 vs 실거래 API 응답 차이는 구현 시점에 실제로 검증
- 재시도로 인한 이중 주문 방지 — idempotency/client-order-id 전략 확정 필요
- KRX 휴장일 캘린더 관리 방식 (정적 파일 vs 별도 API)
- 로컬 PC 시계 동기화(NTP) 가정 — 감사 로그 타임스탬프 신뢰성에 영향
- kill-switch 수동 리셋 시 권한/확인 절차 상세화 필요
- KIS API 키 회전(rotation) 절차 — 운영 중 무중단 교체 방법
- Postgres 백업 전략 — 단일 로컬 머신이라 디스크 장애 시 감사 이력 전체 손실 가능, 최소 주기적 pg_dump 검토
- `kill_switch_log`를 `system_events`에 통합할지 별도 테이블로 둘지 구현 시 결정

## 13. 향후 확장 고려사항 (선택)

- 다중 전략/다중 계좌 지원
- Slack/Telegram 등 알림 연동
- 클라우드 이전 가능성 (현재는 로컬 PC 전제로 설계하되, 훗날 이전 시 재검토)
