# deploy

환경별(local/staging/production) Docker Compose 설정과 실행 스크립트. 자세한 설계는 `docs/design/002-environment-separation.md` 참고.

## 구성

- `docker-compose.yml`: Postgres 공통 베이스 설정
- `docker-compose.{local,staging,production}.yml`: 환경별 포트/볼륨/컨테이너명 override
- `run-{local,staging,production}.sh`: 해당 환경 Postgres 기동 스크립트. `run-production.sh`는 실행 전 `yes` 확인 프롬프트를 거친다.

## 사용법

1. 저장소 루트에 `.env.local` / `.env.staging` / `.env.production`을 `.env.example` 기준으로 생성한다 (커밋 금지, `.gitignore`에 포함됨).
2. 원하는 환경 스크립트를 실행한다.

```bash
./run-local.sh
./run-staging.sh
./run-production.sh   # 확인 프롬프트에서 yes 입력 필요
```

환경별로 Docker Compose 프로젝트명을 `trading-bot-<env>`로 분리해 컨테이너/네트워크가 서로 겹치거나 덮어쓰지 않도록 한다 (모든 환경을 동시에 띄워도 안전).

## 정리

```bash
docker compose -p trading-bot-local --env-file ../.env.local -f docker-compose.yml -f docker-compose.local.yml down -v
```

(staging/production도 동일한 방식, `-p`와 파일명만 교체)
