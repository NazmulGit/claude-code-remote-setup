# claude-code-remote-setup 🔒

One command that sets up **Claude Code on a new PC** and connects it to a private **Dario gateway**.
**LAN is the normal route; Tailscale is optional** for working away from the LAN. A small local relay picks
whichever route works, so changing networks needs no re-setup. The setup is **password-protected**: the real
scripts are stored encrypted in `payload/` and only run after the correct password is entered.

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
Then it asks which folder Claude should start in, and whether to also set up Tailscale (default: no if the LAN
works). At the end it opens Claude Code in your folder and checks that it really answers.

## What it sets up
1. Folders, apps (Git, Node.js, Claude Code), Windows tweaks (long paths, Git Bash path, PATH)
2. **Network: LAN first.** Tailscale only if you say yes, if it's already running, or if the LAN isn't reachable
3. **Local relay** on `127.0.0.1:34600`: Claude always talks to it, and it forwards to the first working route
   (LAN, then Tailscale), re-checking every 15 s and right away when a connection fails. It starts at login.
4. Claude settings: Dario models, **full bypass** (`bypassPermissions`, no "dangerous mode" or auto-mode
   prompts), no login, theme or trust screens, a drive guard and session hooks, plugins
5. Launchers: `claude-work` (open in your folder), `claude-tailscale` (add Tailscale later), `dario-status`
   (which route is in use), `claude-direct` (your own claude.ai login)
6. A live check (`CONNECTED`), then Claude opens in a new window and answers `CLAUDE_READY`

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
| `CRS_WORKDIR` | folder Claude starts in (default `<root>\Code_Dev`; asked otherwise) |
| `CRS_TAILSCALE` | `ask` (default), `yes` or `no` |
| `CRS_LAUNCH=0` | don't open Claude at the end |
| `CRS_LAN_IP` / `CRS_TS_IP` | override the hub addresses (defaults baked in) |
| `CRS_PLUGINS=none` | skip plugins |
| `CRS_BYPASS=0` | keep Claude's permission prompts on |

Example: `$env:CRS_PLUGINS="none"; irm .../install.ps1 | iex`

## Security notes
- **LAN** access to the hub needs a LAN key. It's inside the encrypted payload and goes only into the relay's
  config on the new PC (locked to that user), never into Claude's settings. **Tailscale** access needs tailnet membership.
- The password protects the setup script **and the LAN key inside it**. If you think the password leaked:
  (1) disable that LAN key on the hub and make a new one, (2) run `set-password.ps1` with a new password.
  Old encrypted copies stay in git history, so step 1 is what actually locks a leaked copy out.
