#!/usr/bin/env bash
# =============================================================================
# nim_feature_check.sh  —  Mybot NVIDIA NIM + search liveness checker
# -----------------------------------------------------------------------------
# Tests every networked piece of Mybot against the REAL endpoints using the
# keys/models in lib/config/api_config.dart, and prints PASS/FAIL per check.
#
# WHY: the chat, coder, vision and image-generation features all depend on the
# NVIDIA API; this tells you in one run whether the key, the entitlement, and
# each configured model ID actually work — and whether each search provider is
# reachable.
#
# USAGE (run from the mybot repo root, on a machine with open internet):
#     bash nim_feature_check.sh
#
# Keys are read from lib/config/api_config.dart. You can override with env vars:
#     NVIDIA_API_KEY=... TAVILY_API_KEY=... bash nim_feature_check.sh
#
# Requires: curl. Optional: python3 (nicer parsing). Never prints full secrets.
# Exit code: 0 if all critical checks pass, 1 otherwise.
# =============================================================================
set -u

CFG="lib/config/api_config.dart"
if [ ! -f "$CFG" ]; then
  echo "ERROR: run this from the mybot repo root (can't find $CFG)."
  exit 2
fi

# ---- helpers ---------------------------------------------------------------
# Pull the first single-quoted literal that follows `const String <name> =`,
# whether the value is on the same line or the next one.
val() {
  awk -v name="$1" -v q="'" '
    index($0, "const String " name " =")>0 { grab=1 }
    grab {
      i=index($0,q)
      if (i>0) { rest=substr($0,i+1); j=index(rest,q); if(j>0){ print substr(rest,1,j-1); exit } }
    }' "$CFG"
}

HAVE_PY=0; command -v python3 >/dev/null 2>&1 && HAVE_PY=1

# JSON field via python3 if present, else empty string.
pyjson() { # pyjson '<path.like.this>'  (reads JSON on stdin)
  [ "$HAVE_PY" -eq 1 ] || { echo ""; return; }
  python3 - "$1" <<'PY' 2>/dev/null
import sys, json
path = sys.argv[1].split('.')
try:
    d = json.load(sys.stdin)
    for p in path:
        if p == '': continue
        if p.lstrip('-').isdigit(): d = d[int(p)]
        else: d = d[p]
    print(str(d)[:200])
except Exception:
    print("")
PY
}

# ---- config ----------------------------------------------------------------
NV_KEY="${NVIDIA_API_KEY:-$(grep -oE 'nvapi-[A-Za-z0-9_-]+' "$CFG" | head -1)}"
TAV_KEY="${TAVILY_API_KEY:-$(grep -oE 'tvly-[A-Za-z0-9_-]+' "$CFG" | head -1)}"
CHAT_EP="$(val nvidiaApiEndpoint)"
IMG_EP="$(val nvidiaImagesEndpoint)"
MODEL="$(val nvidiaModel)"
CODER="$(val nvidiaCoderModel)"
VISION="$(val nvidiaVisionModel)"
IMGMODEL="$(val nvidiaImageModel)"
TAV_EP="$(val tavilyEndpoint)"
SEARX="$(val defaultSearxngInstance)"

echo "============================================================"
echo " Mybot NIM + feature check"
echo "============================================================"
echo " NVIDIA key : ${NV_KEY:0:10}...(${#NV_KEY} chars)"
echo " Tavily key : ${TAV_KEY:0:8}...(${#TAV_KEY} chars)"
echo " chat ep    : $CHAT_EP"
echo " image ep   : $IMG_EP"
echo " models     : default='$MODEL'"
echo "              coder  ='$CODER'"
echo "              vision ='$VISION'"
echo "              imagegen='$IMGMODEL'"
echo " python3    : $([ $HAVE_PY -eq 1 ] && echo yes || echo 'no (output less detailed)')"
echo "------------------------------------------------------------"

PASSES=0; FAILS=0; WARNS=0
declare -a RESULTS=()
BODY=""; CODE=""; ERR=""

req() { # req METHOD URL [extra curl args...]
  local method="$1"; shift
  local url="$1"; shift
  local body_file err_file; body_file="$(mktemp)"; err_file="$(mktemp)"
  CODE="$(curl -sS -o "$body_file" -w '%{http_code}' \
            --connect-timeout 10 --max-time 90 \
            -X "$method" "$url" "$@" 2>"$err_file")" || CODE="000"
  BODY="$(cat "$body_file")"; ERR="$(cat "$err_file")"
  rm -f "$body_file" "$err_file"
}

mark() { # mark LABEL STATUS DETAIL
  case "$2" in
    PASS) PASSES=$((PASSES+1));;
    FAIL) FAILS=$((FAILS+1));;
    WARN) WARNS=$((WARNS+1));;
  esac
  printf '  [%-4s] %s\n' "$2" "$3"
  RESULTS+=("$(printf '%-5s %-26s %s' "$2" "$1" "$3")")
}

# Interprets a dead connection (proxy/firewall/no-net) consistently.
net_blocked() {
  if [ "$CODE" = "000" ]; then
    echo "    -> no response (code 000). ${ERR:-network blocked / DNS / timeout}"
    echo "    -> if this says 'proxy' or '403 from proxy', run on a network with open internet."
    return 0
  fi
  return 1
}

# ---------------------------------------------------------------------------
echo
echo "1) NVIDIA  GET /v1/models  (does the key authenticate? what models exist?)"
MODELS_EP="${CHAT_EP%/chat/completions}/models"
req GET "$MODELS_EP" -H "Authorization: Bearer $NV_KEY"
if net_blocked; then
  mark "models-list" FAIL "GET /v1/models unreachable"
elif [ "$CODE" = "200" ]; then
  COUNT="$(printf '%s' "$BODY" | grep -o '"id"' | wc -l | tr -d ' ')"
  mark "models-list" PASS "200 OK — key authenticates; ~$COUNT models listed"
  # Does each configured model actually exist in the catalog?
  for pair in "default:$MODEL" "coder:$CODER" "vision:$VISION" "imagegen:$IMGMODEL"; do
    nm="${pair%%:*}"; id="${pair#*:}"
    if printf '%s' "$BODY" | grep -qF "\"$id\""; then
      mark "model-id:$nm" PASS "'$id' found in catalog"
    else
      mark "model-id:$nm" WARN "'$id' NOT found in /v1/models — likely wrong ID (chat will 404)"
    fi
  done
elif [ "$CODE" = "401" ]; then
  mark "models-list" FAIL "401 Unauthorized — the API key is invalid/revoked"
else
  mark "models-list" FAIL "HTTP $CODE — $(printf '%s' "$BODY" | head -c 160)"
fi

# ---------------------------------------------------------------------------
diagnose_completion() { # $1 = label
  if net_blocked; then mark "$1" FAIL "unreachable"; return; fi
  case "$CODE" in
    200)
      local txt; txt="$(printf '%s' "$BODY" | pyjson 'choices.0.message.content')"
      mark "$1" PASS "200 OK${txt:+ — reply: \"$txt\"}" ;;
    401) mark "$1" FAIL "401 — key invalid" ;;
    403) mark "$1" FAIL "403 Forbidden — key has NO inference entitlement (billing/credits/model access)" ;;
    404) mark "$1" FAIL "404 — model ID not found/not enabled for this account" ;;
    429) mark "$1" WARN "429 — rate limited (key works, retry later)" ;;
    *)   mark "$1" FAIL "HTTP $CODE — $(printf '%s' "$BODY" | head -c 160)" ;;
  esac
}

echo
echo "2) NVIDIA  POST /chat/completions  (default persona model)"
req POST "$CHAT_EP" -H "Authorization: Bearer $NV_KEY" -H "Content-Type: application/json" \
  --data "{\"model\":\"$MODEL\",\"messages\":[{\"role\":\"user\",\"content\":\"Reply with the single word OK.\"}],\"max_tokens\":16,\"temperature\":0,\"stream\":false}"
diagnose_completion "chat-default"

echo
echo "3) NVIDIA  POST /chat/completions  (Coder model)"
req POST "$CHAT_EP" -H "Authorization: Bearer $NV_KEY" -H "Content-Type: application/json" \
  --data "{\"model\":\"$CODER\",\"messages\":[{\"role\":\"user\",\"content\":\"Reply with the single word OK.\"}],\"max_tokens\":16,\"temperature\":0,\"stream\":false}"
diagnose_completion "chat-coder"

echo
echo "4) NVIDIA  POST /chat/completions  (vision model + 1x1 test image)"
PNG1X1="iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
req POST "$CHAT_EP" -H "Authorization: Bearer $NV_KEY" -H "Content-Type: application/json" \
  --data "{\"model\":\"$VISION\",\"messages\":[{\"role\":\"user\",\"content\":[{\"type\":\"text\",\"text\":\"What color is this?\"},{\"type\":\"image_url\",\"image_url\":{\"url\":\"data:image/png;base64,$PNG1X1\"}}]}],\"max_tokens\":16,\"stream\":false}"
diagnose_completion "vision"

echo
echo "5) NVIDIA  POST /v1/images/generations  (image generation)"
req POST "$IMG_EP" -H "Authorization: Bearer $NV_KEY" -H "Content-Type: application/json" \
  --data "{\"model\":\"$IMGMODEL\",\"prompt\":\"a simple red circle on white\",\"n\":1,\"size\":\"1024x1024\"}"
if net_blocked; then
  mark "image-gen" FAIL "unreachable"
elif [ "$CODE" = "200" ]; then
  if printf '%s' "$BODY" | grep -qE '"(url|b64_json)"'; then
    mark "image-gen" PASS "200 OK — returned an image payload"
  else
    mark "image-gen" WARN "200 but no url/b64_json field — response shape differs from app's parser"
  fi
elif [ "$CODE" = "403" ]; then
  mark "image-gen" FAIL "403 — no entitlement for image generation"
elif [ "$CODE" = "404" ]; then
  mark "image-gen" FAIL "404 — image model '$IMGMODEL' not found/enabled"
else
  mark "image-gen" FAIL "HTTP $CODE — $(printf '%s' "$BODY" | head -c 160)"
fi

# ---------------------------------------------------------------------------
echo
echo "6) Search: Tavily  POST /search"
if [ -z "$TAV_KEY" ]; then
  mark "search-tavily" WARN "no Tavily key configured (fallback disabled)"
else
  req POST "$TAV_EP" -H "Authorization: Bearer $TAV_KEY" -H "Content-Type: application/json" \
    --data "{\"query\":\"flutter stable release\",\"search_depth\":\"basic\",\"max_results\":2,\"include_answer\":false}"
  if net_blocked; then mark "search-tavily" FAIL "unreachable"
  elif [ "$CODE" = "200" ]; then
    n="$(printf '%s' "$BODY" | grep -o '"url"' | wc -l | tr -d ' ')"
    mark "search-tavily" PASS "200 OK — $n results"
  elif [ "$CODE" = "401" ] || [ "$CODE" = "403" ]; then
    mark "search-tavily" FAIL "HTTP $CODE — Tavily key invalid or out of credits"
  else
    mark "search-tavily" FAIL "HTTP $CODE — $(printf '%s' "$BODY" | head -c 160)"
  fi
fi

echo
echo "7) Search: DuckDuckGo Instant Answer  GET (key-less, limited)"
req GET "https://api.duckduckgo.com/?q=flutter&format=json&no_html=1&skip_disambig=1&t=mybot"
if net_blocked; then mark "search-ddg" FAIL "unreachable"
elif [ "$CODE" = "200" ]; then mark "search-ddg" PASS "200 OK (note: Instant Answer is sparse; HTML fallback is best-effort)"
else mark "search-ddg" FAIL "HTTP $CODE"
fi

echo
echo "8) Search: SearXNG  GET $SEARX/search?format=json"
req GET "$SEARX/search?q=flutter&format=json"
if net_blocked; then mark "search-searxng" FAIL "unreachable"
elif [ "$CODE" = "200" ]; then mark "search-searxng" PASS "200 OK — JSON enabled on this instance"
elif [ "$CODE" = "403" ]; then mark "search-searxng" WARN "403 — this public instance blocks JSON (expected for many; set another in Settings)"
else mark "search-searxng" WARN "HTTP $CODE — instance may not allow JSON output"
fi

# ---------------------------------------------------------------------------
echo
echo "============================================================"
echo " SUMMARY   (PASS=$PASSES  FAIL=$FAILS  WARN=$WARNS)"
echo "============================================================"
for line in "${RESULTS[@]}"; do echo "  $line"; done
echo "------------------------------------------------------------"
echo "Interpreting results:"
echo "  * models-list PASS but chat FAIL 403  -> key authenticates but has no"
echo "    inference entitlement. Fix billing/credits/model access at build.nvidia.com."
echo "  * model-id WARN                        -> the ID in api_config.dart isn't in"
echo "    your catalog; copy an exact id from the /v1/models output."
echo "  * chat FAIL 404                        -> same: wrong/disabled model id."
echo "  * Everything in the app's chat/vision/image features depends on checks 2-5."
echo
echo "Device-only features (NOT testable by this script — verify on a real device):"
echo "  voice STT/TTS, dialer (tel:), PDF export/share, camera/gallery, flowchart-in-browser."
echo "============================================================"

[ "$FAILS" -eq 0 ] && exit 0 || exit 1
