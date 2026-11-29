# claude-code-remote-setup 🔒

One command that sets up **Claude Code on a new PC** and connects it to a private **Dario gateway** over
**Tailscale**. The setup is **password-protected**: the real scripts are stored encrypted in `payload/` and
only run after the correct password is entered.

## Run it

**Windows (PowerShell):**
```powershell
irm https://raw.githubusercontent.com/NazmulGit/claude-code-remote-setup/main/install.ps1 | iex
```

**macOS / Linux / Git Bash:**
```bash
curl -fsSL https://raw.githubusercontent.com/NazmulGit/claude-code-remote-setup/main/install.sh | bash
```

It asks for **Setup password** (typed hidden). You get 3 tries; a wrong password stops it, and nothing is installed.
When Tailscale opens a browser, sign in with the same Tailscale account as the hub PC.

## How the lock works

| Part | Public? | What it is |
|---|---|---|
| `install.ps1`, `install.sh` | yes | small loaders: download payload → ask password → decrypt in memory → run |
| `payload/*.enc` | yes, unreadable | the real setup, **AES-256-CBC + HMAC-SHA256** (encrypt-then-MAC), key from **PBKDF2-SHA256, 600,000 rounds**, random salt + IV each time |
| the password | **never** in the repo | kept by the owner |

Without the password the payload is random-looking bytes. Each guess costs 600k hash rounds, so brute force is
slow, but **use a long passphrase**: that's what actually makes it strong.

## Change the password (owner)

On the PC that holds the plain scripts (`src/`, git-ignored):

```powershell
D:\Code_Dev\Scripts\Claude-Remote-Setup\tools\set-password.ps1
```

It asks for the new password twice, re-encrypts both payloads, commits and pushes. The old password stops working
as soon as GitHub serves the new files (raw cache up to ~5 min). On a fresh clone, run `tools\unlock.ps1` first
(it needs the current password) to restore `src/`.

To edit the setup itself: change `src/install.ps1` / `src/install.sh`, then run `set-password.ps1` again
(same or new password).

## Options (env vars, set before the one-liner)

| Env var | Meaning |
|---|---|
| `CRS_SERVER` | hub Tailscale name / 100.x IP (default baked in) |
| `CRS_ROOT` | work drive/folder (default `D:\`) |
| `CRS_LAN_IP` | set up the `claude-lan` LAN fallback |
| `CRS_PLUGINS=none` | skip plugins |
| `CRS_BYPASS=0` | keep Claude's permission prompts on |

Example: `$env:CRS_PLUGINS="none"; irm .../install.ps1 | iex`

## Security notes
- Main route is **Tailscale** (encrypted, tailnet-only). LAN fallback needs a per-device key, asked at run time and stored only in that PC's `~/.claude`.
- The password protects the **setup script**. Network access is protected separately: Tailscale membership, plus the LAN key.
- If you think the password leaked, change it with `set-password.ps1`. Old copies of the encrypted files remain in git history, so a leaked password still opens those older versions. They contain no keys, only the setup steps.
