# dashboard

Next.js/React 기반 매매 현황 대시보드. engine이 노출하는 REST/WebSocket API를 구독한다.

## 스택

TypeScript, Next.js(App Router), yarn(Berry, `node-modules` 링커 모드).

## 개발

```bash
yarn install
yarn dev      # http://localhost:3000
yarn build
yarn start
yarn lint
```

포트는 환경별로 `.env.local`/`.env.staging`/`.env.production`의 `DASHBOARD_PORT`를 따른다 (기본값 3000, `docs/design/002-environment-separation.md` 4장 참고). 실제 포트 적용은 향후 구현 시 반영.
