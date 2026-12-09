#!/bin/bash
# Notebook end-to-end test against a local API (wrangler dev on 127.0.0.1:8788).
# Usage: scripts/e2e_local.sh   (env: DEV=<simulator id>, API=<jabhouy-api path>)
# Signs up a throwaway user in local D1, uninstalls the dev app, runs the write phase,
# stops/starts the API for the offline step, then reinstalls and checks the notes come back.
set -u
S=$(mktemp -d); APP=$(cd "$(dirname "$0")/.." && pwd); API=${API:-$APP/../jabhouy-api}; echo "[host] logs in $S"
DEV=${DEV:?set DEV to a booted iOS simulator id (xcrun simctl list devices booted)}; BUNDLE=com.pl.shop_management.dev
U=e2e$RANDOM; P=password1234
start_api(){ (cd $API && nohup vp exec wrangler dev --ip 127.0.0.1 --port 8788 >> $S/wrangler.log 2>&1 &); until curl -s -o /dev/null localhost:8788/privacy; do sleep 1; done; echo "[host] API up"; }
stop_api(){ kill $(lsof -ti tcp:8788 -sTCP:LISTEN) 2>/dev/null; while curl -s -o /dev/null localhost:8788/privacy; do sleep 1; done; echo "[host] API down"; }
curl -s localhost:8788/privacy -o /dev/null || start_api
curl -s -o /dev/null -w "[host] sign up %{http_code}\n" -H 'content-type: application/json' -H 'origin: http://localhost:8788' \
  -d "{\"name\":\"E2E\",\"email\":\"$U@example.com\",\"username\":\"$U\",\"password\":\"$P\"}" localhost:8788/auth/sign-up/email
run(){ cd $APP && timeout 600 fvm flutter test integration_test/notebook_e2e_local_test.dart -d $DEV --flavor development \
  --dart-define-from-file=config/features/local.json --dart-define=E2E_PHASE=$1 --dart-define=E2E_USER=$U --dart-define=E2E_PASS=$P 2>&1; }
xcrun simctl uninstall $DEV $BUNDLE 2>/dev/null
run write | tee $S/write_full.log | while IFS= read -r l; do
  case "$l" in
    *E2E_STOP_SERVER*) echo "$l"; stop_api;;
    *E2E_START_SERVER*) echo "$l"; start_api;;
    *E2E_*|*"All tests passed"*|*"Some tests failed"*|*Expected*|*Actual*|*"Timed out"*|*"[E]"*) echo "$l";;
  esac
done
echo "[host] D1 after sign-out:"
(cd $API && vp exec wrangler d1 execute DB --local --json --command "SELECT body, kind, deleted_at IS NOT NULL AS deleted FROM notebook_entry WHERE body LIKE 'E2E%' AND user_id=(SELECT id FROM user WHERE username='$U') ORDER BY written_at" 2>/dev/null | python3 -c 'import sys,json;[print("  ",r) for r in json.load(sys.stdin)[0]["results"]]')
echo "[host] uninstall (reinstall test)"; xcrun simctl uninstall $DEV $BUNDLE
run reinstall | grep -E "E2E_|All tests passed|Some tests failed|Expected|Actual|Timed out|\[E\]"
