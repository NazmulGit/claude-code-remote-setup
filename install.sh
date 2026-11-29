#!/usr/bin/env bash
# Claude Code remote setup - PASSWORD-PROTECTED loader (macOS / Linux / Windows Git Bash).
#
#   curl -fsSL https://raw.githubusercontent.com/NazmulGit/claude-code-remote-setup/main/install.sh | bash
#
# The real setup is encrypted (AES-256-CBC + HMAC-SHA256, key from PBKDF2-SHA256 600k) in
# payload/install.sh.enc. This loader asks for the password, decrypts in memory and runs it.
# Needs python3 + openssl (both standard on macOS/Linux; Git Bash ships openssl).
# Extra args are passed to the setup, e.g.  ... | bash -s -- --plugins none
set -euo pipefail
BASE="${CRS_PAYLOAD_BASE:-https://raw.githubusercontent.com/NazmulGit/claude-code-remote-setup/main/payload}"

case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*)
  echo "Windows detected - running the PowerShell loader"
  exec powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "irm '${BASE%/payload}/install.ps1' | iex"
;; esac

for t in python3 openssl curl; do command -v "$t" >/dev/null || { echo "missing $t - install it first"; exit 1; }; done
echo "Claude Code remote setup (password protected)"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT; chmod 700 "$WORK"
if [[ "$BASE" =~ ^https?:// ]]; then curl -fsSL "$BASE/install.sh.enc" -o "$WORK/p.enc"; else cp "$BASE/install.sh.enc" "$WORK/p.enc"; fi

decrypt() {  # $1 = password (via env) -> writes $WORK/setup.sh, returns 1 on wrong password
  CRS_PW="$1" CRS_IN="$WORK/p.enc" CRS_OUT="$WORK" python3 - <<'PY' || return 1
import base64, hashlib, hmac, os, sys
raw = base64.b64decode("".join(open(os.environ["CRS_IN"]).read().split()))
if raw[:4] != b"CRS1": sys.exit("payload damaged")
it = int.from_bytes(raw[4:8], "big"); salt, iv = raw[8:24], raw[24:40]
body, mac = raw[:-32], raw[-32:]
k = hashlib.pbkdf2_hmac("sha256", os.environ["CRS_PW"].encode(), salt, it, 64)
if not hmac.compare_digest(hmac.new(k[32:], body, hashlib.sha256).digest(), mac): sys.exit(1)
o = os.environ["CRS_OUT"]
open(os.path.join(o, "ct"), "wb").write(raw[40:-32])
open(os.path.join(o, "k"), "w").write(k[:32].hex()); open(os.path.join(o, "iv"), "w").write(iv.hex())
PY
  openssl enc -d -aes-256-cbc -K "$(cat "$WORK/k")" -iv "$(cat "$WORK/iv")" -in "$WORK/ct" -out "$WORK/setup.sh"
  rm -f "$WORK/k" "$WORK/iv" "$WORK/ct"
}

ok=0
for try in 1 2 3; do
  if [ -n "${CRS_PASSWORD:-}" ]; then PW="$CRS_PASSWORD"; unset CRS_PASSWORD
  else read -r -s -p "Setup password: " PW </dev/tty; echo; fi
  printf '  checking...'
  if decrypt "$PW"; then echo " ok"; ok=1; break; else echo " wrong password."; fi
done
PW=""
[ "$ok" = 1 ] || { echo "Too many wrong passwords - stopped."; exit 1; }
bash "$WORK/setup.sh" "$@"
