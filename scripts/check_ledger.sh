#!/usr/bin/env bash
failures=0

check_structure() {
  local d
  for d in batches scripts tests/sample_batches; do
    [[ -d "$d" ]] || { echo "[FAIL] Missing directory: $d" >&2; failures=$((failures + 1)); }
  done
  [[ -f tests/expected_output.txt ]] || { echo "[FAIL] Missing tests/expected_output.txt" >&2; failures=$((failures + 1)); }
  echo "[Phase 1] Structure check done"
}

check_scripts() {
  local script first
  for script in scripts/*.sh; do
    first=$(head -n 1 "$script")
    if [[ "$first" != "#!/usr/bin/env bash" && "$first" != "#!/bin/bash" ]]; then
      echo "[FAIL] Bad shebang in $script" >&2; failures=$((failures + 1))
    fi
    if [[ ! -x "$script" ]]; then
      echo "[FAIL] Not executable: $script" >&2; failures=$((failures + 1))
    fi
    if ! bash -n "$script"; then
      echo "[FAIL] Syntax error in $script" >&2; failures=$((failures + 1))
    fi
  done
  echo "[Phase 2] Script hygiene check done"
}

check_secrets() {
  local hits
  hits=$(grep -rnE --exclude="check_ledger.sh" 'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/)
  if [[ -n "$hits" ]]; then
    echo "[FAIL] Possible secret leak:" >&2
    echo "$hits" >&2
    failures=$((failures + 1))
  fi
  echo "[Phase 3] Secret scan done"
}

check_batches() {
  local f tx_id category status amount extra
  for f in batches/*.csv; do
    if [[ ! -s "$f" ]]; then
      echo "[FAIL] Empty file: $f" >&2; failures=$((failures + 1)); continue
    fi
    while IFS=, read -r tx_id category status amount extra; do
      if [[ -z "$tx_id" || -z "$category" || -z "$status" || -z "$amount" || -n "$extra" ]]; then
        echo "[FAIL] Bad column count in $f: $tx_id" >&2; failures=$((failures + 1)); continue
      fi
      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        echo "[FAIL] Invalid status '$status' in $f ($tx_id)" >&2; failures=$((failures + 1))
      fi
      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        echo "[FAIL] Invalid amount '$amount' in $f ($tx_id)" >&2; failures=$((failures + 1))
      fi
    done < "$f"
  done
  echo "[Phase 4] CSV schema check done"
}

check_functional_test() {
  if ! diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    echo "[FAIL] Functional test output differs from expected" >&2
    failures=$((failures + 1))
  fi
  echo "[Phase 5] Functional test done"
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi
