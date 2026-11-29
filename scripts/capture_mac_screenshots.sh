#!/bin/sh
# 맥 스토어 스크린샷 원본을 언어마다 찍는다 → docs/screenshots/raw/mac/<언어>/0N-….png
# 제목을 얹은 제출본(2880×1800)은 MAC=1 python3 scripts/make_marketing_screenshots.py 가 만든다.
#
# 사용법:
#   xcodebuild -scheme Dalbit -destination 'platform=macOS' -configuration Debug -derivedDataPath build/mac build
#   sh scripts/capture_mac_screenshots.sh build/mac/Build/Products/Debug/Dalbit.app [언어 ...]
#   - Debug 빌드여야 한다. `-macShot menu | main | studio` 로 장면을 앱을 켜자마자 연다(→ MacShotScene).
#       menu   메뉴 막대 판을 보통 창에 → 01-menu.png (제목 막대는 잘라 낸다)
#       main   큰 창                   → 02-main.png
#       studio 큰 창 + 새 소리 만들기   → 03-studio.png
#   - 소리는 켜지 않는다. 레티나 화면에서 찍는다. 터미널에 '화면 기록' 권한이 있어야 한다.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$1"; shift
LANGS="$*"
[ -n "$LANGS" ] || LANGS="ko en ja en-GB zh-Hans zh-Hant ru es de fr it pt-BR th vi cs da el fi id nb nl pl sv tr"
WAIT="${WAIT:-8}"

locale_of() {
  case "$1" in
    ko) echo ko_KR ;; en) echo en_US ;; en-GB) echo en_GB ;; zh-Hans) echo zh_CN ;; zh-Hant) echo zh_TW ;;
    ja) echo ja_JP ;; ru) echo ru_RU ;; es) echo es_ES ;; de) echo de_DE ;; fr) echo fr_FR ;; it) echo it_IT ;;
    pt-BR) echo pt_BR ;; th) echo th_TH ;; vi) echo vi_VN ;; cs) echo cs_CZ ;; da) echo da_DK ;;
    el) echo el_GR ;; fi) echo fi_FI ;; id) echo id_ID ;; nb) echo nb_NO ;; nl) echo nl_NL ;; pl) echo pl_PL ;;
    sv) echo sv_SE ;; tr) echo tr_TR ;; *) echo "$1" ;;
  esac
}

shot() { # 언어 장면 출력파일
  pkill -x Dalbit 2>/dev/null || true; sleep 1
  open -n "$APP" --args -macShot "$2" -AppleLanguages "($1)" -AppleLocale "$(locale_of "$1")"
  sleep "$WAIT"
  # 큰 창은 새 소리 만들기 시트가 창 안에 다 들어오게 키운다 (메뉴 막대 판은 크기가 정해져 있다)
  if [ "$2" != menu ]; then
    osascript -e "tell application \"System Events\" to tell (first process whose unix id is $(pgrep -nx Dalbit)) to set size of window 1 to {1040, 800}" >/dev/null 2>&1 || true
    sleep 2
  fi
  id=$(python3 - "$(pgrep -nx Dalbit)" <<'PY'
import sys, Quartz
pid = int(sys.argv[1])
ids = [w['kCGWindowNumber'] for w in Quartz.CGWindowListCopyWindowInfo(Quartz.kCGWindowListOptionOnScreenOnly, Quartz.kCGNullWindowID)
       if w.get('kCGWindowOwnerPID') == pid and w.get('kCGWindowLayer', 0) == 0]
print(ids[0] if ids else "")
PY
)
  screencapture -x -o -l "$id" "$3"
  echo "  $3"
}

for lang in $LANGS; do
  echo "── $lang"
  OUT="$ROOT/docs/screenshots/raw/mac/$lang"; mkdir -p "$OUT"
  shot "$lang" menu "$OUT/01-menu.png"
  # 제목 막대(32pt)와 그 밑 선을 잘라 메뉴 막대 판만 남긴다
  python3 -c "import sys; from PIL import Image; p=sys.argv[1]; im=Image.open(p); im.crop((0,66,im.width,im.height)).save(p)" "$OUT/01-menu.png"
  shot "$lang" main "$OUT/02-main.png"
  shot "$lang" studio "$OUT/03-studio.png"
done
pkill -x Dalbit 2>/dev/null || true
