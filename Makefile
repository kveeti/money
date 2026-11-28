export PORT ?= 13000
VITE_PORT ?= 13001
IDP_PORT ?= 13002
HTTPS_PORT ?= 13443
PGDATA := $(CURDIR)/.dev/postgres

export DB_URL ?= postgres://postgres@localhost/postgres?host=$(PGDATA)
export HOST = 127.0.0.1
export BACKEND_URL = http://localhost:$(PORT)
export DEV_VITE_URL = http://127.0.0.1:$(VITE_PORT)
export DEVIDP_ADDR = 127.0.0.1:$(IDP_PORT)
export DEVIDP_ISSUER = http://localhost:$(IDP_PORT)
export OIDC_ISSUER = $(DEVIDP_ISSUER)
export OIDC_CLIENT_ID = dev
export OIDC_CLIENT_SECRET = dev
export SESSION_ENCRYPTION_KEY = AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=
export DISABLE_RATE_SYNC ?= 1

.PHONY: docker-build backdev devidp frontdev dev dbstart dbstop db build-frontend build check fmt e2e e2e-production httpsproxy httpsdev gencsv
MAKEFLAGS += -j

docker-build:
	@set -eu; \
	arch="$$(docker info --format '{{.Architecture}}')"; \
	case "$$arch" in \
		aarch64|arm64) system=aarch64-linux; platform=linux/arm64 ;; \
		x86_64|amd64) system=x86_64-linux; platform=linux/amd64 ;; \
		*) echo "Unsupported Docker architecture: $$arch" >&2; exit 1 ;; \
	esac; \
	out="$$(mktemp -d)"; \
	trap 'rm -rf "$$out"' EXIT; \
	docker run --rm --platform "$$platform" \
		-v "$$PWD:/src:ro" -v "$$out:/out" -w /src nixos/nix:latest \
		sh -c "nix --extra-experimental-features 'nix-command flakes' build .#packages.$$system.dockerImage --out-link /tmp/money-image && cp /tmp/money-image /out/money.tar.gz"; \
	docker load < "$$out/money.tar.gz"; \
	docker tag money:latest veetik/money:latest

backdev: dbstart
	@cd backend && go run .

devidp:
	@cd backend && go run ./cmd/devidp

frontdev:
	@cd frontend && pnpm run dev --host 127.0.0.1 --port $(VITE_PORT) --strictPort

dev: devidp backdev frontdev

dbstart:
	@mkdir -p "$(PGDATA)"
	@test -f "$(PGDATA)/PG_VERSION" || initdb -D "$(PGDATA)" -U postgres --auth=trust --no-locale --encoding=UTF8
	@pg_ctl -D "$(PGDATA)" status >/dev/null 2>&1 || \
		pg_ctl -D "$(PGDATA)" -l "$(PGDATA)/postgres.log" -o "-h '' -k '$(PGDATA)'" -w start

dbstop:
	@pg_ctl -D "$(PGDATA)" stop

db:
	@psql "$(DB_URL)"

httpsproxy:
	@cd backend && go run ./tools/httpsproxy \
		-listen "127.0.0.1:$(HTTPS_PORT)" \
		-target "http://127.0.0.1:$(PORT)" \
		-cert ../.dev/https-cert.pem -key ../.dev/https-key.pem

httpsdev: export BACKEND_URL = https://localhost:$(HTTPS_PORT)
httpsdev: httpsproxy devidp backdev frontdev

build-frontend:
	@cd frontend && pnpm run build

# Builds the frontend into backend/webdist, then the backend binary with it embedded.
build: build-frontend
	@cd backend && go build -o ../dist/money .

check: dbstart
	@cd backend && unformatted="$$(gofmt -l .)"; if [ -n "$$unformatted" ]; then echo "$$unformatted"; exit 1; fi
	@cd backend && go vet ./...
	@cd backend && TEST_DB_URL="$(DB_URL)" go test ./...
	@cd frontend && pnpm run fmt:check && pnpm run lint && pnpm run typecheck

fmt:
	@cd backend && gofmt -w .
	@cd frontend && pnpm run fmt

e2e:
	@scripts/e2e.sh $(ARGS)

e2e-production:
	@E2E_PRODUCTION=1 scripts/e2e.sh $(ARGS)

# Generate a Nordea-format test CSV for load-testing the importer (written beside the Makefile).
# Override params: make gencsv N=200000 O=big.csv DUP=0.1
N ?= 200000
O ?= transactions.csv
DUP ?= 0.05
gencsv:
	@cd backend && go run ./tools/gencsv -n $(N) -o $(abspath $(O)) -dup $(DUP)
