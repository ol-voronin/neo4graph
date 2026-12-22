#!/usr/bin/env bash
# Checks that must pass before a PR. No secrets, no database, no network beyond installing deps on a fresh clone.
# Runs: Python syntax (src/, local/), the synthetic DB-free oblast pipeline test, bash -n on scripts,
#       node --check on web/api and web scripts, JSON validation of tracked data files.
# Left for CI / real runs only: anything that needs DATABASE_URL or API keys (collectors, labeling, nowcast live,
#       web/api against Postgres, graph snapshot), and the scheduled workflows themselves. There is no PR-check CI.
set -u
cd "$(dirname "$0")/.." || exit 1

FAILED=()
run() { # run <name> <cmd...>
  local name="$1"; shift
  echo "== $name"
  if ! "$@"; then FAILED+=("$name"); fi
}

# Python: use the repo's .venv when the system python lacks the test deps; create it only when missing.
PY=python3
need='import numpy, pandas, sklearn'
if ! $PY -c "$need" 2>/dev/null; then
  if [ ! -x .venv/bin/python ] || ! .venv/bin/python -c "$need" 2>/dev/null; then
    echo "== installing Python deps into .venv"
    python3 -m venv .venv && .venv/bin/pip install -q -r requirements.txt || FAILED+=("pip install")
  fi
  PY=.venv/bin/python
fi

run "py_compile src/ local/" $PY -m py_compile src/*.py local/*.py
run "test_oblast_pipeline" env PYTHONWARNINGS=ignore::FutureWarning $PY src/test_oblast_pipeline.py

bash_syntax() { local f rc=0; for f in scripts/*.sh; do bash -n "$f" || rc=1; done; return $rc; }
run "bash -n scripts/" bash_syntax

node_syntax() { local f rc=0; for f in web/api/*.js web/middleware.js web/scripts/*.mjs; do node --check "$f" || rc=1; done; return $rc; }
run "node --check web/" node_syntax

json_valid() {
  $PY - channels.json geo/*.json models/*.json web/package.json web/vercel.json web/ua-oblasts.json <<'PYEOF'
import json, sys
bad = 0
for p in sys.argv[1:]:
    try:
        json.load(open(p, encoding="utf-8"))
    except Exception as e:
        print(f"{p}: {e}"); bad = 1
sys.exit(bad)
PYEOF
}
run "JSON data files" json_valid

echo
if [ ${#FAILED[@]} -gt 0 ]; then
  echo "FAILED:"; printf '  - %s\n' "${FAILED[@]}"; exit 1
fi
echo "All checks passed"
