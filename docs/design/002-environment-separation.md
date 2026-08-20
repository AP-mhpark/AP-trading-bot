# 002. 환경 분리(local/staging/production) 설계

## 1. 배경 및 목적

CLAUDE.md의 "환경 분리" 규칙에 따라 local / staging(모의투자) / production(실거래) 3단계를 명확히 분리해야 한다. 그런데 개발 환경은 WSL2 단일 머신뿐이라 물리적으로 별도 머신을 둘 수 없다. 같은 머신에서 3개 환경을 운영해야 하므로, 여기서 "환경 분리"의 핵심은 **설정/DB/포트가 우발적으로 섞이지 않도록 만드는 것**이다.

특히 staging(모의투자)과 production(실거래)이 같은 DB나 포트를 공유하면, 설정 실수로 모의투자 테스트가 실거래 계좌에 영향을 줄 위험이 있다 — 이는 CLAUDE.md의 "실거래 안전장치" 원칙과 직결된다.

### 비목표
- 이번 단계에서 클라우드 배포는 다루지 않는다 (001-architecture.md의 비목표와 일관).
- dashboard 컨테이너화는 이번 단계 범위가 아니다 (아래 8장 참고).

## 2. 격리 범위와 원칙

- 컨테이너화 대상은 **Postgres만**이다. 상태를 가진 서비스이므로 격리 효과가 가장 크다.
- engine 바이너리와 dashboard는 네이티브로 실행하고, 환경별 `.env` 파일로 `DATABASE_URL`, `KIS_MODE`, 포트 등을 분리한다.
- 환경별로 다음이 서로 다르다: Postgres 컨테이너/볼륨/네트워크, 호스트 포트, `.env` 파일, 엔진 API 포트.
- production `.env`는 나머지 두 환경보다 접근/실행 절차를 한 단계 더 무겁게 만든다 (6장 참고).

## 3. 디렉토리 구조

```
deploy/
├── docker-compose.yml            # 공통 베이스 (postgres 서비스 템플릿)
├── docker-compose.local.yml      # local override (포트/볼륨명)
├── docker-compose.staging.yml    # staging override
├── docker-compose.production.yml # production override
├── run-local.sh
├── run-staging.sh
└── run-production.sh             # 실행 전 대화형 확인 프롬프트 포함
```

- `.env.local`, `.env.staging`, `.env.production`은 저장소 루트에 두되 `.gitignore`에 전부 추가한다 (기존엔 `.env`, `.env.local`만 포함되어 있어 확장 필요).
- `.env.example`은 기존처럼 값 없이 키 목록만 유지하되, 환경별로 달라지는 값(포트 등)에는 주석으로 안내를 추가한다.

## 4. 환경별 설정값 (예시, 실제 값은 구현 시 확정)

| 환경 | KIS_MODE | 엔진 API 포트 | 대시보드 포트 | Postgres 호스트 포트 | Postgres 컨테이너/볼륨명 |
|---|---|---|---|---|---|
| local | paper | 8080 | 3000 | 5433 | trading-bot-pg-local |
| staging | paper | 8081 | 3001 | 5434 | trading-bot-pg-staging |
| production | real | 8082 | 3002 | 5435 | trading-bot-pg-production |

포트를 겹치지 않게 나눠서 필요하면 여러 환경을 동시에 띄울 수도 있게 한다. 다만 평소 운영은 한 번에 하나의 환경만 띄우는 것을 기본으로 한다.

## 5. Docker Compose 구성 방식

- `docker-compose.yml`에 Postgres 서비스의 공통 이미지/헬스체크를 정의한다.
- 환경별 override 파일에서 `container_name`, `ports`, `volumes`, `env_file`만 재정의한다.
- 실행 예: `docker compose -f docker-compose.yml -f docker-compose.staging.yml up -d`

## 6. 실행 스크립트 & production 안전장치

- `run-local.sh` / `run-staging.sh`: 해당 `.env`를 로드하고 `docker compose ... up -d`로 Postgres를 띄운 뒤, 엔진 실행 방법을 안내한다 (실제 CLI 플래그는 구현 시 확정, 예: `go run ./engine --env=local`).
- `run-production.sh`: 위 과정 전에 **대화형 확인 프롬프트**("정말 실거래 환경을 시작합니까? [yes/N]")를 넣어, 실수로 스크립트를 잘못 실행하는 사고를 방지한다. 이는 CLAUDE.md의 "실거래 모드로 전환하는 코드 경로는 별도로 눈에 띄게 분리한다"는 원칙을 배포 스크립트 레벨에서도 반영하는 것이다.

## 7. 시크릿 관리 연계

- `.gitignore`에 `.env.local`, `.env.staging`, `.env.production` 패턴을 추가해야 한다.
- production `.env`는 실물 파일을 절대 커밋하지 않고, 로컬에만 존재하도록 runbook에 명시한다.

## 8. 향후 확장 / 미해결 질문

- dashboard 컨테이너화는 실제 배포 필요성이 생기면 재검토한다.
- 클라우드 이전 시 이 Docker Compose 구조가 그대로 각 환경별 컨테이너 오케스트레이션의 기반이 될 수 있다 (001-architecture.md 13장과 연결).
- Postgres 백업 전략은 001-architecture.md에서 이미 미해결 질문으로 남아있는데, 환경별 분리 이후엔 최소 production 볼륨만이라도 우선 백업 대상으로 삼는 것을 후속 논의로 남긴다.
- 엔진이 어떤 환경으로 기동할지 결정하는 방식(CLI 플래그 vs 환경변수 vs 별도 바이너리 빌드 태그)은 `engine/config` 모듈 구현 시점에 확정한다.
