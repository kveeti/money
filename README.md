Personal expense tracker
- React, Go, PostgreSQL
- Stores data using double-entry accounting
- Transaction categorization
- Stats over time with comparisons e.g. this month vs last month
  - Shown in chosen home currency
- Match specific types of transactions that don't lose money, ignored in stats
  - Currency exchange
  - Transfers between own accounts
- Split one transaction into multiple categories/persons, e.g.
  - Restaurant transaction of $60 that consists of your meal and another persons meal split into
    - Category: Restaurants $30 (your split)
    - Person: Alice $30 (other person's split)
- Tag transactions, e.g.
  - Expenses abroad or in a specific destination `paris-2026`
  - Specific project like renovation, bike, car etc. `canyon-endurance-2026`
- Automatic bank syncing using [Enable Banking](https://enablebanking.com/) with PSD2
- [More screenshots](#more-screenshots)

<table>
  <tr>
    <td><img src=".readme-assets/transactions-light.webp" alt="Transactions page in the light theme" width="460"></td>
    <td><img src=".readme-assets/transactions-dark.webp" alt="Transactions page in the dark theme" width="460"></td>
  </tr>
</table>

## Running locally

```bash
nix develop
pnpm --dir frontend install --frozen-lockfile
make dev
```

`make dev` starts the frontend, backend, dev idp and PostgreSQL. Frontend is used through the backend also in dev. Postgres is set up on first use at ./.dev/postgres. It keeps running until `make dbstop`

The app uses port 13000, Vite 13001, and mock login 13002 by default. To go custom, set them manually:

```bash
make dev PORT=13100 VITE_PORT=13101 IDP_PORT=13102
```

To use an existing database instead, set DB_URL:

```bash
make dev DB_URL=postgres://postgres:postgres@127.0.0.1:5555/postgres
```

`make db` opens `psql` using `DB_URL`.

Exchange-rate syncing defaults to off. Bank syncing needs `ENABLEBANKING_APP_ID`, `ENABLEBANKING_PRIVATE_KEY` (path to the key file), and `ENABLEBANKING_ALLOWED_OIDC_SUBJECTS` on the command line, for example `make httpsdev ENABLEBANKING_APP_ID=... ENABLEBANKING_PRIVATE_KEY=$HOME/enablebanking-priv.key ENABLEBANKING_ALLOWED_OIDC_SUBJECTS=alice`. Mock login has no password; do not expose these services publicly.

- `make check` runs formatting checks, tests, and lints
- `make fmt` formats the code
- `make e2e` runs browser tests
- `make e2e ARGS=e2e/app/inbox.test.ts` runs one file
- `make e2e-production` runs the smoke test against the built frontend

### Local HTTPS

For bank providers that need an HTTPS callback:

```bash
make httpsdev
```

Open https://localhost:13443. After the first run, trust `.dev/https-cert.pem` in your browser or system certificate store. Register `https://localhost:13443/api/v1/enablebanking/callback` as the callback URL in enablebanking. Set `HTTPS_PORT` to use another port.

## Configuration

Required:

| Variable | Purpose |
| --- | --- |
| `BACKEND_URL` | Public backend origin |
| `DB_URL` | PostgreSQL connection URL |
| `OIDC_ISSUER` | OIDC provider URL |
| `OIDC_CLIENT_ID` | OIDC client ID |
| `OIDC_CLIENT_SECRET` | OIDC client secret |
| `SESSION_ENCRYPTION_KEY` | Base64 of 32 random bytes, from `openssl rand -base64 32` |

Optional:

| Variable | Default | Purpose |
| --- | --- | --- |
| `IS_PROD` | `0` | Production mode |
| `HOST` | all addresses | Listen address |
| `PORT` | `8000` | Listen port |
| `FRONT_URL` | `BACKEND_URL` | Frontend origin, if the backend does not serve it |
| `OIDC_REDIRECT_URL` | `BACKEND_URL/api/v1/auth/callback` | OIDC callback URL |
| `DEV_VITE_URL` | unset | Vite dev server to proxy to |
| `IMPORT_STORE` | `postgres` | Import file storage: `postgres` or `disk` |
| `IMPORT_DIR` | unset | Import directory when `IMPORT_STORE=disk` |
| `DISABLE_RATE_SYNC` | `0` | Turns off exchange-rate syncing |
| `DEMO_MODE` | `0` | Allows 30-minute public demo accounts |
| `CLIENT_IP_HEADER` | unset | Proxy header with the client IP. Used for demo rate limits |
| `DEMO_RATE_LIMIT_PER_MINUTE` | `5` | Demo accounts allowed per client IP per minute |
| `DEMO_RATE_LIMIT_PER_HOUR` | `30` | Demo accounts allowed per client IP per hour |
| `ENABLEBANKING_APP_ID` | unset | Enable Banking app ID. Needs `ENABLEBANKING_PRIVATE_KEY`. Callback: `BACKEND_URL/api/v1/enablebanking/callback` |
| `ENABLEBANKING_PRIVATE_KEY` | unset | Path to the Enable Banking private key |
| `ENABLEBANKING_API_ORIGIN` | `https://api.enablebanking.com` | Enable Banking API origin |
| `ENABLEBANKING_ALLOWED_OIDC_SUBJECTS` | unset | Comma-separated OIDC `sub` claims allowed to use bank sync |

## More screenshots

<table>
  <tr><th align="left">Monthly stats</th></tr>
  <tr><td><img src=".readme-assets/stats.webp" alt="Monthly stats comparing income and expense categories with the previous month" width="460"></td></tr>
</table>

<table>
  <tr><th align="left">Inbox</th></tr>
  <tr><td><img src=".readme-assets/inbox.webp" alt="Inbox with uncategorized transactions and category actions" width="460"></td></tr>
</table>

<table>
  <tr><th align="left">Transaction filters</th></tr>
  <tr><td><img src=".readme-assets/filters.webp" alt="Transaction filters for amount, category, tags, date range, and account" width="460"></td></tr>
</table>

<table>
  <tr><th align="left">Transaction details</th></tr>
  <tr><td><img src=".readme-assets/transaction-details.webp" alt="Transaction details with account, memo, category, and tags" width="460"></td></tr>
</table>

<table>
  <tr><th align="left">Demo imports</th></tr>
  <tr><td><img src=".readme-assets/import-demo.webp" alt="Demo import page with CSV upload and sample CSV controls" width="460"></td></tr>
</table>

