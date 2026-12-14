#!/usr/bin/env bats

# Regression tests for list-a-orgs.sh (issue #25).
#
# The script used ((accessible_orgs++)) under `set -e`: post-incrementing a
# counter that is still 0 makes the arithmetic command exit 1, so the script
# died silently right after the "Organization Access Summary" header, on the
# first org, with exit code 1 and no list output. It also only understood the
# {"orgs": {id: {...}}} response shape, so a bare-array response (as printed
# by `hzn exchange org list`) silently parsed as 0 orgs.
#
# These tests stub `curl` in PATH, so no Exchange is needed.

bats_require_minimum_version 1.5.0

load '../test_helper'

setup() {
    setup_test_dir
    setup_mock_env

    SCRIPT="${PROJECT_ROOT}/list-a-orgs.sh"
    STUB_BIN="${TEST_TEMP_DIR}/bin"
    mkdir -p "$STUB_BIN"

    # Stub curl: last argument is the URL. Emulate the `-w "\n%{http_code}"`
    # trailer the script expects: body, then a line with the status code.
    cat > "${STUB_BIN}/curl" <<'STUB'
#!/bin/bash
url=""
for last; do url="$last"; done
case "$url" in
    */orgs)
        cat "$STUB_ORGS_JSON"
        printf "\n200\n"
        ;;
    */orgs/*)
        printf '{"stub":true}\n200\n'
        ;;
    *)
        printf '{}\n404\n'
        ;;
esac
STUB
    chmod +x "${STUB_BIN}/curl"

    cat > "${TEST_TEMP_DIR}/vm3.env" <<'ENV'
HZN_EXCHANGE_URL=http://exchange.example.com:3090/v1
HZN_ORG_ID=root
HZN_EXCHANGE_USER_AUTH=root/root:secret
ENV
}

teardown() {
    cleanup_test_dir
    cleanup_mock_env
}

run_with_fixture() {
    local fixture="$1"
    STUB_ORGS_JSON="${FIXTURES_DIR}/${fixture}" PATH="${STUB_BIN}:$PATH" \
        run "$SCRIPT" "${TEST_TEMP_DIR}/vm3.env"
}

@test "list-a-orgs.sh lists orgs from object-shaped /orgs response (issue #25)" {
    run_with_fixture "orgs-object-response.json"
    [ "$status" -eq 0 ]
    [[ "$output" =~ "Total organizations found: 3" ]]
    [[ "$output" =~ "Accessible organizations: 3" ]]
    [[ "$output" =~ "Listed 3 organization(s)" ]]
    [[ "$output" =~ "larson" ]]
    [[ "$output" =~ "examples" ]]
}

@test "list-a-orgs.sh lists orgs from array-shaped /orgs response (issue #25)" {
    run_with_fixture "orgs-array-response.json"
    [ "$status" -eq 0 ]
    [[ "$output" =~ "Total organizations found: 3" ]]
    [[ "$output" =~ "Listed 3 organization(s)" ]]
    [[ "$output" =~ "larson" ]]
}

@test "list-a-orgs.sh --json passes the raw response through (issue #25)" {
    STUB_ORGS_JSON="${FIXTURES_DIR}/orgs-object-response.json" PATH="${STUB_BIN}:$PATH" \
        run "$SCRIPT" --json "${TEST_TEMP_DIR}/vm3.env"
    [ "$status" -eq 0 ]
    [[ "$output" =~ "\"larson\"" ]]
}
