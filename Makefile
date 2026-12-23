# Optional convenience wrapper. Every target delegates to a script, so `make` is not required.
.PHONY: setup check verify static unit smoke contract e2e sync status next review up down

setup:    ; bash init.sh
check:    ; bash scripts/verify.sh check
verify:   ; bash scripts/verify.sh all
static:   ; bash scripts/verify.sh static
unit:     ; bash scripts/verify.sh unit
smoke:    ; bash scripts/verify.sh smoke
contract: ; bash scripts/verify.sh contract
e2e:      ; bash scripts/verify.sh e2e
sync:     ; bash scripts/verify.sh sync
status:   ; python scripts/feature.py status
next:     ; python scripts/feature.py next
review:   ; python scripts/review_diff.py
up:       ; docker compose -f infra/docker-compose.yml up -d --wait
down:     ; docker compose -f infra/docker-compose.yml down
