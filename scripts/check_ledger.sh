#!/usr/bin/env bash

failures=0

check_structure() {
  local dir
  for dir in batches scripts tests/sample_batches; do
    if [[ ! -d "$dir" ]]; then
      echo "[FAIL] Missing required directory: $dir" >&2
      (( failures++ ))
    fi
  done

  if [[ ! -f "tests/expected_output.txt" ]]; then
    echo "[FAIL] Missing required file: tests/expected_output.txt" >&2
    (( failures++ ))
  fi
}

check_scripts() {
  local script first_line
  for script in scripts/*.sh; do
    first_line="$(head -n 1 "$script")"
    if [[ "$first_line" != "#!/usr/bin/env bash" && "$first_line" != "#!/bin/bash" ]]; then
      echo "[FAIL] Invalid shebang in $script: $first_line" >&2
      (( failures++ ))
    fi

    if [[ ! -x "$script" ]]; then
      echo "[FAIL] Script is not executable: $script" >&2
      (( failures++ ))
    fi

    if ! bash -n "$script"; then
      echo "[FAIL] Syntax error in $script" >&2
      (( failures++ ))
    fi
  done
}

check_secrets() {
  local matches
  matches="$(grep -rnE --exclude="check_ledger.sh" 'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/ || true)"
  if [[ -n "$matches" ]]; then
    echo "[FAIL] Potential secret leaked:" >&2
    echo "$matches" >&2
    (( failures++ ))
  fi
}

check_batches() {
  local filepath line_num tx_id category status amount extra
  for filepath in batches/*.csv; do
    if [[ ! -s "$filepath" ]]; then
      echo "[FAIL] Batch file is empty: $filepath" >&2
      (( failures++ ))
      continue
    fi

    line_num=0
    while IFS=, read -r tx_id category status amount extra || [[ -n "$tx_id" ]]; do
      (( line_num++ ))
      if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
        echo "[FAIL] Invalid column count in $filepath:$line_num" >&2
        (( failures++ ))
        continue
      fi

      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        echo "[FAIL] Invalid status '$status' in $filepath:$line_num" >&2
        (( failures++ ))
      fi

      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        echo "[FAIL] Invalid amount '$amount' in $filepath:$line_num" >&2
        (( failures++ ))
      fi
    done < "$filepath"
  done
}

check_functional_test() {
  if ! diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    echo "[FAIL] Functional test diff failed against tests/expected_output.txt" >&2
    (( failures++ ))
  fi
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
