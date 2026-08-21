#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

ENV_NAME="production"
ENV_FILE="../.env.production"

if [ ! -f "$ENV_FILE" ]; then
  echo "Error: $ENV_FILE 가 없습니다. .env.example을 참고해 생성하세요." >&2
  exit 1
fi

echo "!!! 실거래(production) 환경입니다 !!!"
read -r -p "정말 실거래 환경을 시작합니까? [yes/N] " CONFIRM
if [ "$CONFIRM" != "yes" ]; then
  echo "취소되었습니다."
  exit 1
fi

docker compose -p "trading-bot-${ENV_NAME}" --env-file "$ENV_FILE" -f docker-compose.yml -f "docker-compose.${ENV_NAME}.yml" up -d

echo ""
echo "Postgres(${ENV_NAME}) 기동 완료."
echo "엔진 실행 예: (cd ../engine && go run . --env=${ENV_NAME})"
