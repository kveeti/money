#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
run_dir="$(mktemp -d)"
pids=()

cleanup() {
  status=$?
  if ((${#pids[@]})); then
    kill "${pids[@]}" 2>/dev/null || true
    wait "${pids[@]}" 2>/dev/null || true
  fi
  if ((status != 0)); then
    for log in "$run_dir"/*.log; do
      [[ -f "$log" ]] || continue
      echo "--- $(basename "$log")" >&2
      tail -n 50 "$log" >&2
    done
  fi
  pg_ctl -D "$run_dir/postgres" -m fast -w stop >/dev/null 2>&1 || true
  rm -rf "$run_dir"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

wait_for() {
  for _ in {1..300}; do
    if curl --silent --fail --output /dev/null "$1"; then
      return
    fi
    sleep 0.1
  done
  echo "Timed out waiting for $1" >&2
  exit 1
}

read -r app_port vite_port idp_port < <(node -e '
  const net = require("node:net");
  const servers = [1, 2, 3].map(() => net.createServer().listen(0, "127.0.0.1"));
  Promise.all(servers.map((server) => new Promise((resolve) => server.on("listening", resolve)))).then(() => {
    console.log(servers.map((server) => server.address().port).join(" "));
    servers.forEach((server) => server.close());
  });
')

app_url="http://127.0.0.1:$app_port"
vite_url="http://127.0.0.1:$vite_port"
idp_url="http://127.0.0.1:$idp_port"
is_production="${E2E_PRODUCTION:-}"

if [[ "$is_production" == 1 ]]; then
  (cd "$root/frontend" && pnpm run build)
fi
(
  cd "$root/backend"
  go build -o "$run_dir/money" .
  go build -o "$run_dir/devidp" ./cmd/devidp
)

initdb -D "$run_dir/postgres" -U postgres --auth=trust --no-locale --encoding=UTF8 >/dev/null
pg_ctl -D "$run_dir/postgres" -l "$run_dir/postgres.log" -o "-h '' -k '$run_dir'" -w start >/dev/null
openssl genrsa -out "$run_dir/enablebanking.pem" 2048 >/dev/null 2>&1

DEVIDP_ADDR="127.0.0.1:$idp_port" DEVIDP_ISSUER="$idp_url" "$run_dir/devidp" >"$run_dir/idp.log" 2>&1 &
pids+=($!)
wait_for "$idp_url/.well-known/openid-configuration"

dev_vite_url=
if [[ "$is_production" != 1 ]]; then
  dev_vite_url="$vite_url"
  (cd "$root/frontend" && exec node_modules/.bin/vite --host 127.0.0.1 --port "$vite_port" --strictPort) >"$run_dir/vite.log" 2>&1 &
  pids+=($!)
  wait_for "$vite_url"
fi

HOST=127.0.0.1 \
PORT="$app_port" \
BACKEND_URL="$app_url" \
FRONT_URL= \
DEV_VITE_URL="$dev_vite_url" \
DB_URL="postgres://postgres@localhost/postgres?host=$run_dir" \
SESSION_ENCRYPTION_KEY=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA= \
IMPORT_STORE=postgres \
DISABLE_RATE_SYNC=1 \
DEMO_MODE=1 \
OIDC_ISSUER="$idp_url" \
OIDC_CLIENT_ID=money \
OIDC_CLIENT_SECRET=money \
OIDC_REDIRECT_URL= \
ENABLEBANKING_APP_ID=e2e \
ENABLEBANKING_PRIVATE_KEY="$run_dir/enablebanking.pem" \
ENABLEBANKING_ALLOWED_OIDC_SUBJECTS=e2e-bank-auth,e2e-bank-connections \
IS_PROD=0 \
"$run_dir/money" >"$run_dir/backend.log" 2>&1 &
pids+=($!)
wait_for "$app_url/api/health"

config=playwright.config.ts
if [[ "$is_production" == 1 ]]; then
  config=playwright.production.config.ts
fi

cd "$root/frontend"
E2E_URL="$app_url" E2E_VITE_URL="$vite_url" pnpm exec playwright test --config "$config" "$@"
