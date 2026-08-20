# engine

Go로 작성된 매매 엔진. 시세 수신, 주문 처리, 리스크 체크/kill-switch, KIS API 연동을 담당한다.

## 모듈

`github.com/AP-mhpark/AP-trading-bot/engine`

## 패키지 구조

| 패키지 | 역할 |
|---|---|
| `config` | env/config 로딩 및 검증 |
| `kis` | KIS REST/WebSocket 클라이언트 |
| `marketdata` | 시세 수신 정규화 및 내부 배포(fan-out) |
| `order` | 주문 생성/취소/정정, 주문 상태 머신 |
| `risk` | 사전 리스크 체크, kill-switch 상태 머신 |
| `position` | 체결 기반 포지션 집계 |
| `account` | 잔고/계좌 스냅샷 관리 |
| `strategy` | 매매 신호 생성 |
| `storage` | PostgreSQL 리포지토리 |
| `api` | 대시보드에 노출하는 REST + WebSocket 서버 |
| `eventbus` | 내부 모듈 간 pub/sub |
| `logging` | 구조화 로깅 + 민감정보 마스킹 |

각 패키지는 아직 스캐폴딩 단계로, 실제 로직은 순차적으로 구현 중이다. 자세한 설계는 `docs/design/001-architecture.md` 참고.

## 빌드 / 실행

```bash
go build ./...
go vet ./...
go run . --env=local   # --env 플래그는 config 구현 시 확정 (deploy/ 스크립트 참고)
```

## 테스트

```bash
go test ./...
```
