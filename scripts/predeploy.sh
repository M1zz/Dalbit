#!/bin/sh
# 배포 전 게이트 — 여기서 실패하면 DeployBar 가 아카이브를 만들지 않는다.
#
# 사용법:
#   sh scripts/predeploy.sh
#
# 다국어(.xcstrings) 검사는 DeployBar 에 내장돼 있으므로 여기서 다시 하지 않는다.
# 이 스크립트는 "이 앱만의" 검사 — 테스트, 금지 패턴 검사 등 — 를 담는다.
#
# ⚠️ CODE_SIGNING_ALLOWED=NO 로 테스트를 빠르게 만들지 말 것.
#    entitlements 가 빠지면 CloudKit 등 실제 배포 경로에서만 터지는 문제를 놓친다.
set -e
ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$ROOT"

SCHEME="Dalbit"
PROJECT_FLAG="-project"
PROJECT="Dalbit.xcodeproj"

# 시뮬레이터는 **가장 최신 iOS 런타임의 iPhone** 으로 고른다.
# `grep iPhone | head -1` 로 고르면 구버전 런타임 기기가 먼저 잡혀
# "Unable to find a destination matching..." (exit 70) 로 죽는다.
# iPhone Duo 는 뒤로 가기 버튼이 옆에 있어 일반 아이폰 기준의 화면 테스트가 헛짚는다 — 뺀다.
DEST_ID="$(xcrun simctl list devices available --json | python3 -c '
import json, re, sys
best = None
for runtime, devices in json.load(sys.stdin)["devices"].items():
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if not m:
        continue
    version = (int(m.group(1)), int(m.group(2)))
    for d in devices:
        if d.get("isAvailable") and "iPhone" in d.get("name", "") and "Duo" not in d["name"]:
            if best is None or version > best[0]:
                best = (version, d["udid"])
print(best[1] if best else "")
')"
if [ -z "$DEST_ID" ]; then
  echo "❌ 사용 가능한 iPhone 시뮬레이터가 없습니다"
  xcrun simctl list devices available | head -30
  exit 1
fi
DEST="platform=iOS Simulator,id=$DEST_ID"

# 시뮬레이터가 다 켜질 때까지 기다린다. 켜지는 중에 UI 시험이 앱을 띄우면
# "Application … does not have a process ID" 로 첫 시험이 138초를 기다리다 실패한다(2026-11-21).
xcrun simctl bootstatus "$DEST_ID" -b > /dev/null

echo "🧪 전체 테스트 실행 ($SCHEME)"
# 실패한 시험만 한 번 더 돌린다 — 시뮬레이터가 앱을 못 띄우는 일시적인 실패로 배포가 막히지 않게.
# 진짜 버그는 두 번 다 실패하므로 그대로 걸린다.
xcodebuild test \
  "$PROJECT_FLAG" "$PROJECT" \
  -scheme "$SCHEME" \
  -destination "$DEST" \
  -retry-tests-on-failure -test-iterations 2 \
  -quiet

echo ""
echo "✅ 게이트 통과 — 배포 가능"
