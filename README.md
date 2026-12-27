# dotfiles

My configuration files and bootstrap scripts for setting up a new macOS or Fedora machine.

## Supported Platforms

- **macOS** (Apple Silicon and Intel)
- **Fedora Linux** (and other recent `dnf`-based distributions)

## Quick Start

**1. Bootstrap SSH on a fresh machine:**
```bash
# Interactive (confirms detected values before proceeding):
curl -fsSL https://raw.githubusercontent.com/JonathanPorta/dotfiles/master/hello-world.sh | bash

# Headless (skips confirmation, uses defaults):
curl -fsSL https://raw.githubusercontent.com/JonathanPorta/dotfiles/master/hello-world.sh | HEADLESS=true bash
```

**2. Add the generated key to GitHub:**
```bash
cat ~/.ssh/id_ed25519.pub
# Copy output → GitHub → Settings → SSH and GPG keys → New SSH key
```

**3. Install dotfiles and dev tools:**
```bash
# Interactive:
curl -fsSL https://raw.githubusercontent.com/JonathanPorta/dotfiles/master/init.sh | bash

# Headless:
curl -fsSL https://raw.githubusercontent.com/JonathanPorta/dotfiles/master/init.sh | HEADLESS=true bash
```

**4. Restart your shell (so the freshly symlinked config and updated `$PATH` load), then finish setup:**
```bash
zsh -lc "$HOME/devel/$USER/dotfiles/run.sh"
```

## Configuration

All bootstrap scripts detect the local username, home directory, and GitHub username automatically. Before running, they display the detected values and ask for confirmation:

```
Setting up this machine using:
  Local Username: portaj
  Github Username: JonathanPorta
  Home Directory: /Users/portaj
  SSH Directory: /Users/portaj/.ssh

Do these values look correct? [Y/n]:
```

Override any value by setting environment variables:

```bash
GH_USERNAME=myghuser ./hello-world.sh
USER=deploy HOME=/srv/deploy ./init.sh
```

For unattended/CI usage, skip the confirmation prompt entirely:

```bash
HEADLESS=true ./init.sh
# or
./init.sh --headless
```

---

## Scripts

### `hello-world.sh` — Bootstrap SSH

| | |
|---|---|
| **Purpose** | First-run setup for a brand-new machine. Generates an ed25519 SSH key pair, syncs your GitHub public keys into `authorized_keys`, and enables `sshd`. |
| **Idempotency** | **Safe to re-run.** Skips key generation if `~/.ssh/id_ed25519` already exists. Overwrites `authorized_keys` with the latest keys from GitHub on every run (intentional — keeps keys in sync). |
| **Destructive?** | Truncates `~/.ssh/authorized_keys` each run. |

```bash
./hello-world.sh            # interactive
./hello-world.sh --headless # unattended
./hello-world.sh --help     # usage info
```

---

### `init.sh` — Clone Repo & Symlink Dotfiles

| | |
|---|---|
| **Purpose** | Clones this repo (via HTTPS), symlinks shell configs (`.zshrc`, `.zshenv`, `.zprofile`, `.gitignore_global`, `.chruby`, `.tmux.conf`, `.helpers`) into `$HOME`, directory-symlinks `dotfiles/cmux/` (the cmux notification-sound pool) into `~/.sounds/cmux/` and renders `~/.config/cmux/settings.json` from the JSONC template (which delegates per-notification sound playback to the `cmux-random-sound` helper, a symlink to the shared `agent-random-sound` engine), installs `jq` and `zsh` if missing, and syncs GitHub `authorized_keys`. |
| **Idempotency** | **Mostly safe to re-run.** If the repo already exists it does a `git fetch` instead of cloning. Existing dotfiles in `$HOME` are renamed to `*.old<timestamp>` before re-linking, so nothing is silently lost. |
| **Destructive?** | Moves existing `.zshrc`, `.zshenv`, `.zprofile`, `.gitignore_global`, `.chruby`, and any `.tmux.conf` that isn't already linked here to timestamped backups. Truncates `authorized_keys`. **Overwrites `~/.config/cmux/settings.json`** from the tracked template — edit `dotfiles/cmux-settings.json`, not the rendered file. |

```bash
./init.sh            # interactive
./init.sh --headless # unattended
./init.sh --help     # usage info
```

After `init.sh` completes, restart your shell and run `run.sh` (see below).

---

### `run.sh` — Install Dev Tools

| | |
|---|---|
| **Purpose** | Installs applications and dev tools: oh-my-zsh + plugins, vim, gpg, git-lfs, gh CLI, ruby, python, node, and more via Homebrew (macOS) or dnf (Fedora, dnf4 or dnf5). Warns when the Fedora release is past end of life. Re-runs symlinks first, then installs Claude and Codex agent-config fragments (using a `uv`-managed Python when the system one is older than 3.11). gh extensions require a public GitHub login: `gh auth login --hostname github.com`. |
| **Idempotency** | **Safe to re-run.** The shared installer checks the Homebrew/RPM database and skips installed packages before invoking installation. oh-my-zsh, its plugins, nvm, and existing Python tools are skipped when already present. Agent config is validated and only rewritten when the merged result changes. |
| **Destructive?** | Re-runs `symlink.sh` (same backup behavior as `init.sh`). Agent config preserves unrelated keys and creates one `*.pre-agent-config` recovery copy before its first change. |

```bash
zsh -lc "$HOME/devel/$USER/dotfiles/run.sh"
```

> **Note:** `run.sh` expects to run under `zsh` with a login shell so that the full environment (Homebrew PATH, etc.) is available.

### Work laptops and Python environments

Public package operations in `init.sh` and the installers use `github.com`, even
when `GH_HOST` or system/global Git URL rewrites select enterprise GitHub. A
temporary Git configuration preserves proxy and certificate settings and rewrites
for other hosts. The snapshot is read outside any repository, so credentials
enabled by repository-conditional includes are not copied into global settings
for package downloads. Host-qualified settings retain their host restrictions.
Work-repository settings and saved logins are not changed. When
`GH_HOST` selects an enterprise host, the installer ignores its `GH_TOKEN` and
`GITHUB_TOKEN` and uses the saved public GitHub login for extensions.

Python setup ignores inherited virtualenv/Conda paths in its own process. It
reuses a Python 3.11+ interpreter when available, otherwise installs Python 3.12
with uv. It reports the selected interpreter and installs `virtualenv`, `pipenv`,
and `poetry` as isolated uv tools; no `pip --user` or externally-managed override
is needed. Installed Homebrew packages, including `python-build` and `gh`, are
skipped rather than reinstalled or upgraded.

### Homebrew tap trust warnings

Homebrew requires explicit trust for third-party taps. `hashicorp/tap` is
[HashiCorp's official tap](https://github.com/hashicorp/homebrew-tap), but it is
not an official Homebrew tap, so an existing checkout may still be untrusted.
The same rule applies to internal taps such as `torbit/tb-cert`.

To approve a specific formula, use (for example)
`brew trust --formula hashicorp/tap/terraform`. If you intend to approve the
entire tap, use `brew trust --tap hashicorp/tap` or
`brew trust --tap torbit/tb-cert`. Whole-tap trust covers current and future
formulae, casks, and commands. The installer does not grant trust automatically.
See [Homebrew's tap trust documentation](https://docs.brew.sh/Tap-Trust).

---

## tmux

`dotfiles/.tmux.conf` is linked to `~/.tmux.conf`. It turns on `set-clipboard` and binds **prefix + `Y`** to copy the current pane's entire scrollback to the system clipboard. That works over SSH too, as long as your terminal allows OSC 52 clipboard access (in iTerm2: **Settings → General → Selection → "Applications in terminal may access clipboard"**). Needs tmux 3.2 or newer.

---

## Agent configuration

### Claude profiles

The Zsh configuration provides three commands using the installed Claude CLI:

| Command | Profile | Configuration directory |
|---|---|---|
| `claude` | Personal | Default (`~/.claude`, with `CLAUDE_CONFIG_DIR` unset) |
| `claude-az` | Azimuth | `~/.claude-az` |
| `claude-w` | Work | `~/.claude-w` |

The alternate profiles start with their own settings, login, and session history.
Claude creates their directories during first-run setup. After pulling changes,
open a new shell or run `source ~/.zshrc`, then run `claude-w` and sign in.
Project-level `.claude` configuration still applies when profiles use the same
project. Both `init.sh` and `run.sh` install these commands through the existing
`.zshrc` symlink setup.

### Settings every Claude profile shares

`dotfiles/agent-config.d/claude/*.json` renders only `~/.claude/settings.json`; the
Azimuth and Work profiles keep their own hand-maintained `settings.json`. Fragments in
`dotfiles/agent-config.d/claude-profiles/` are merged into **all three** profiles
instead. Arrays there add entries and never replace a profile's existing ones, so a
rule you added by hand survives every `run.sh`.

`claude-profiles/45-publication.json` carries the standing publication grant from
2026-11-09: permission rules that allow `prrq` and the read/edit `gh pr` verbs, deny
rules for force pushes and pushes to `main`/`master`, and auto-mode classifier text
(`autoMode.allow` / `autoMode.hard_deny`, each starting with `$defaults`) that lets the
classifier permit feature-branch pushes, PR creation and rule-following merges while
still hard-blocking the default branch. The human-readable version of the same grant,
`dotfiles/agent-config.d/publication-authority.md`, is part of the managed instruction
block rendered into every client (Claude profiles, Codex, Gemini), so a fresh session
in any repository knows the rule without being told.

### Session names in cmux

Inside a cmux workspace, `claude` and `claude-az` name the session after the
workspace: `pmcp-00`, then `pmcp-01` for a second session running at the same
time. The name is the workspace title as shown in the cmux sidebar, with `/`
turned into `-` (`PR Console-00`, `CI-CD-00`); a workspace that cmux titled
itself uses its folder name. Each launch takes the lowest number that no live
session in any Claude profile holds, so a number is reused once its session
exits.

The functions live in `dotfiles/claude-names.zsh`. They run once, at launch: one
`cmux workspace list` call and a read of the profiles' `sessions/*.json` files.
There is no hook, background process, or model request, and nothing enforces
the name afterward. Two sessions started at the same instant can get the same
number.

These launches keep Claude's default name:

- the `Scratch` workspace, which holds unrelated one-off work
- shells outside cmux, or when the workspace cannot be found
- an explicit `-n`/`--name`, a resume (`-r`, `-c`, `--from-pr`, `--session-id`),
  print mode (`-p`), and subcommands such as `claude mcp`
- sessions that cmux restores or starts itself, which bypass the shell
- `claude-w`, which is unchanged

Set `CLAUDE_NAMES_DRY_RUN=1` to print the command instead of running it.

### Resuming a session from either profile

The command you type picks the **account**. The resume lookup searches **both**
histories, so `claude-az` can pick up a conversation that started under
`claude`, and the other way round, without switching accounts.

| Command | Account it launches | Searches for `<uuid>.jsonl` in |
|---|---|---|
| `claude` | Personal | `~/.claude/projects`, then `~/.claude-az/projects` |
| `claude-az` | Azimuth | `~/.claude-az/projects`, then `~/.claude/projects` |

```console
$ claude-az --resume 049f5b6d-c615-450f-8a83-eb7ffdc65599
[resume] Looking for 049f5b6d-c615-450f-8a83-eb7ffdc65599 in Claude-AZ...
[resume] Not found. Looking in Claude...
[resume] Found in Claude: /Users/portaj/.claude/projects/-Users-portaj-devel-portaj-mainskeeper/049f5b6d-c615-450f-8a83-eb7ffdc65599.jsonl
[resume] Launching Claude-AZ (Azimuth account).
```

- `--resume UUID`, `--resume=UUID` and `-r UUID` are recognised. Every other
  argument keeps its position and boundaries.
- **Found in the invoked profile:** the UUID passes through unchanged, so the
  resume continues the same session, as it always did.
- **Found only in the other profile:** the UUID is replaced by the transcript's
  absolute path. Claude Code loads a `.jsonl` resume value as a file and
  continues it as a new session in the invoked profile. The other profile's
  transcript is read, never copied, linked or written.
- **In both profiles:** the invoked profile wins.
- **Not found** prints `[resume] Session <uuid> not found in Claude-AZ or Claude.`
  and exits 1 without launching. **Several copies within one profile** list the
  candidates and exit 2. **A profile, or any project folder in it, that cannot be read** is reported as a
  lookup failure, also exit 2, and never as "not found".
- Unchanged: a bare `--resume` (the picker), a session name, an explicit
  transcript path, `--continue`, subcommands, normal launches, and the profile
  environment (`claude` still clears `CLAUDE_CONFIG_DIR`).
- The `[resume]` messages go to stderr only, so `-p` and JSON output on stdout
  stay clean.

Tests: `bash tests/test-claude-resume.sh` (temporary profiles, a stub `claude`;
no real session is started).

### Work profile privacy

`claude-w` sets privacy environment variables before Claude starts and loads
`dotfiles/agent-config.d/claude-work/90-privacy.json` with `--settings` on every
launch. The existing `$HOME/dotfiles` symlink makes this file available after
normal setup; it does not need a second installer or a copied settings file.
These command-line settings override ordinary project and user settings;
organization-managed settings still take precedence. Use the `claude-w` command
to load this policy; setting `CLAUDE_CONFIG_DIR` alone does not load the overlay.

| Control | Work-profile behavior |
|---|---|
| `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1` | Disables optional telemetry, error reports, feedback submissions, update checks, and other nonessential traffic. |
| `CLAUDE_CODE_DISABLE_FEEDBACK_SURVEY=1` | Explicitly disables session quality surveys, including an inherited OpenTelemetry survey opt-in. |
| `CLAUDE_CODE_DISABLE_OFFICIAL_MARKETPLACE_AUTOINSTALL=1` | Prevents automatic official marketplace registration on first launch. It does not remove existing plugins or marketplaces. |
| `skipWebFetchPreflight: true` | Stops sending hostnames to Anthropic's safety blocklist service. This removes that blocklist check; ordinary tool permissions still apply. |
| Feedback drafts, mobile push, and automatic Remote Control | Disabled. |
| Prompt suggestions and session recaps | Disabled to avoid their optional background model requests. |

The broad traffic switch also disables feature-flag fetching, making Remote
Control, advisor access, account skill/plugin sync, and some other features
unavailable. See Anthropic's [data usage](https://code.claude.com/docs/en/data-usage)
and [environment variable](https://code.claude.com/docs/en/env-vars) references.
The installed CLI binary is shared by all three profiles; normal personal
sessions can still update it.

For a Free, Pro, or Max account, sign into the account used by `claude-w` at
[Claude privacy settings](https://claude.ai/settings/data-privacy-controls) and
turn **Help Improve our AI models** off. This account-level control cannot be
set by these dotfiles. Commercial accounts have different training defaults;
confirm the organization's policy and any model-improvement opt-ins.

This is not zero data retention. Prompts, model context, and tool results still
go to the configured model provider, and server retention follows the account's
terms. It also does not constrain arbitrary network activity by installed
plugins, MCP servers, hooks, or commands. See the
[model-improvement controls](https://privacy.claude.com/en/articles/12109829-how-do-i-change-my-model-improvement-privacy-settings)
and [retention policies](https://code.claude.com/docs/en/data-usage#data-retention).

### Managed settings

`init.sh` and `run.sh` invoke `installation/agent-config.sh`. The wrapper selects
an available Python 3.11+ interpreter (required for the standard-library TOML
parser); if none is available, this optional step prints a deferral notice and
returns successfully so the rest of the machine bootstrap continues. Re-run the
wrapper after installing a compatible Python. The installer discovers fragments
in lexical order, giving this repo a small Linux-style `config.d` layer even
though the agent CLIs do not natively load config directories:

```text
dotfiles/agent-config.d/
├── claude/
│   ├── 40-preferences.json
│   ├── 50-status-line.json
│   ├── 60-voice.json
│   ├── hooks/
│   │   └── herdr-agent-state.sh
│   └── statusline-command.sh
├── claude-work/
│   └── 90-privacy.json
└── codex/
    ├── 50-status-line.toml
    └── 60-notifications.toml
```

- Claude JSON fragments are deep-merged into `~/.claude/settings.json`; keys
  not named by a fragment are retained. `40-preferences.json` tracks Jonathan's
  personal model, effort, permissions, plugin/skill choices, notification,
  interface, and session preferences. These personal defaults apply to the
  primary profile; the other profiles keep their own settings. The existing
  voice and status-line fragments retain the corresponding exported settings.
  The renderer is symlinked to
  `~/.claude/statusline-command.sh`. Its queue segment asks
  `prrq summary --json --contract 2` and names each phase that has pull requests
  (`⚪ review`, `🟡 repair`, `🟢 gate`, `🔴 human`, `🟣 merge`), then `claimable`
  and `unknown` counts. A `prrq` without contract 2 gets the earlier rollup from
  `prrq summary --json`
  ([`prrq#45`](https://github.com/JonathanPorta/prrq/pull/45)); when `prrq` is
  missing or has neither, the optional queue segment is omitted without affecting
  the rest of the line.
  Context-pressure breadcrumbs use the stable
  `~/.local/state/claude-statusline/claude-ctx-<project-hash>.breadcrumb` reader
  contract inside a mode-`0700` directory; each breadcrumb is mode `0600`.
- The supplied Herdr integration (version 7) is copied to
  `~/.claude/hooks/herdr-agent-state.sh` only when that file is missing.
  Existing installations, including subsequent Herdr updates, are preserved;
  the copy is not a symlink back into this repo. The installer registers the
  primary profile's SessionStart hook with a quoted `$HOME` path, migrates a
  previous plain Herdr command in place, and preserves other hooks, matchers,
  and timeouts. Re-running setup does not add a duplicate registration.
  Hook settings and the destination are checked before any config is written;
  invalid hook structure or a non-file destination aborts the run.
  The script is inactive outside Herdr. Inside Herdr it reports session ID,
  transcript path, and startup source through Herdr's local Unix socket; it
  does not read transcript contents or contact Anthropic. Subagent events are
  ignored. The Azimuth and work profiles keep their own hook configuration.
- Codex TOML fragments support a deliberately narrow allowlist:
  `tui.status_line`, `tui.notifications`, and `tui.notification_condition`.
  The installer updates only those keys inside the existing `[tui]` table while
  preserving the rest of `~/.codex/config.toml` byte for byte. It applies Codex
  fragments only when a `codex` executable is available on `PATH`; otherwise,
  Codex config is left entirely untouched. The notification policy alerts on
  `agent-turn-complete` while the terminal is unfocused, avoiding the
  `approval-requested` noise produced while Auto-review is handling a request.
  Codex's native footer covers model, reasoning effort, context, 5-hour and
  weekly usage, pull request number, branch changes, and project name.
- Codex does not currently allow custom status-line commands, so Claude's cost
  figures and `prrq` queue rollup cannot be added to the Codex footer through
  configuration. Unsupported data is omitted instead of being scraped from
  session logs.

Before any selected config is written, existing configs, fragments, and the
renderer replacement/backup path are preflighted, along with the personal
instruction files below. Invalid JSON/TOML, a symlinked config or instruction
file, malformed instruction markers, or an unsafe renderer backup conflict
aborts the run before writes. The first changed version is copied to
`*.pre-agent-config`; subsequent identical runs perform no writes.

### Personal assistant instructions

`dotfiles/agent-config.d/personal-instructions.md` holds Jonathan Porta's personal
preferences, including his preferred form of address: **Supreme Commander**.
The instruction names Jonathan specifically; it does not assign the title to
other people. It is installed into user-level files so it follows his local
sessions across projects without changing the shared `.ai-rules` contract.

| Profile | Instruction file |
|---|---|
| Claude | `~/.claude/CLAUDE.md` |
| Claude Azimuth (`claude-az`) | `~/.claude-az/CLAUDE.md` |
| Codex, when installed | `~/.codex/AGENTS.md` |

The installer appends or updates one marked section, preserving all text outside
it, existing line endings, and file permissions. It backs up an existing file
once to `*.pre-agent-config` and refuses symlinks, non-file targets, invalid UTF-8,
or malformed/duplicate markers before applying any config changes. When Codex
has a nonempty `~/.codex/AGENTS.override.md`, that active file receives the section
instead of the base `AGENTS.md`.

Both primary runners install these preferences automatically:

- `init.sh` calls `installation/agent-config.sh` during bootstrap.
- `run.sh` calls the same installer after installing developer tools.

After pulling an update, use the normal configuration/setup command:

```bash
zsh -lc "$HOME/devel/$USER/dotfiles/run.sh"
```

Then start new Claude/Codex sessions. There is no separate agent-config step
required. `bash installation/agent-config.sh` is also available when you want
to refresh only the agent configuration.

The installer covers the three Claude profiles above plus Codex and Gemini. A
profile at some other `CLAUDE_CONFIG_DIR` or `CODEX_HOME` path needs the preference
installed in its own user instruction files; web chats and remote agents do not read
these local files.

Run the preservation and idempotency test with:

```bash
bash tests/test-agent-config.sh
```

---

## Helpers (`~/.helpers`)

The `dotfiles/helpers/` directory is symlinked to `~/.helpers` and added to `$PATH`, making these executable helper scripts available as commands from any directory.

| Script | Description |
|---|---|
| `newrepo` | Creates a new local+GitHub repo with ai-rules subtree pre-installed. Interactive prompts for name, location, and visibility. |
| `generate_gitconfig.sh` | Generates `~/.gitconfig` from a template (sourced automatically by `.profile` on shell startup). |
| `generate_cmux_settings.sh` | Renders `~/.config/cmux/settings.json` from `dotfiles/cmux-settings.json`, substituting `__HOME__` with `$HOME`. Invoked from `installation/symlink.sh`. **Note:** edits made via cmux's settings UI are overwritten on the next `init.sh` / `run.sh` run — edit the template, not the rendered file. |
| `agent-random-sound` | Random-sound **engine**: picks a random audio file from a per-app sound pool and plays it in the background (`afplay` on macOS; `ffplay`/`paplay`/`mpv` on Linux). It's invoked through app-named symlinks — `cmux-random-sound` (cmux's `notifications.command` hook) and `herdr-random-sound` (see [Herdr support](#herdr-support)) — and the **invoked name** selects the sound dir (`~/.sounds/<app>/`, falling back to `~/.sounds/cmux/` for non-cmux apps), the volume file (`~/.config/<app>/random-sound-volume`), and the env-var prefix (`<APP>_RANDOM_SOUND_*`, e.g. `CMUX_RANDOM_SOUND_VOLUME`; a generic `AGENT_RANDOM_SOUND_*` is honored as a fallback). Volume precedence: env var > volume file > `0.4` default (loudness-normalized clips don't jumpscare). Set `<APP>_RANDOM_SOUND_DEBUG=1` to print the picked file to stderr. Skips playback while any macOS Focus / Do Not Disturb mode is active (probed via a shared user-created Shortcut — see the "Do Not Disturb / Focus" section below); set `<APP>_RANDOM_SOUND_IGNORE_DND=1` to override. Exits silently if the directory is missing/empty or no player is available. |
| `cmux-random-sound`, `herdr-random-sound`, `claude-random-sound`, `codex-random-sound`, `gemini-random-sound` | Symlinks to `agent-random-sound` (above). The name they're called by is what selects per-app behavior (sound dir, volume file, `<APP>_RANDOM_SOUND_*` env prefix), so the cmux config keeps calling `cmux-random-sound` unchanged. The `claude`/`codex`/`gemini` ones are for wiring sounds straight into those agent CLIs' own hooks — see [Agent CLI hooks](#agent-cli-hooks-claude-code-codex-gemini). |
| `util.sh` | Shell utility functions like `externaldns` and `curlr` (sourced automatically by `.profile`). |

### Adding more cmux notification sounds

The cmux notification sound is randomized per-notification — one file is picked at random from `~/.sounds/cmux/` each time (the helper recurses into subdirectories, so nested layouts are fine). To add a new sound:

1. Drop a `.wav`, `.mp3`, `.aiff`, `.aif`, or `.m4a` file into `~/.sounds/cmux/` (or into `dotfiles/cmux/` if you want it tracked in the public repo — the install symlinks the whole directory).
2. **For personal/sensitive recordings you don't want in the public repo** (e.g. voice notes from family / friends), drop them into `dotfiles/cmux/local/` instead. That subdirectory is gitignored, so files there never land on GitHub but still get scanned by the helper. Naming alone does not protect against voice-cloning attacks — never publish samples of someone's actual voice to a public repo.
3. No reload needed for new sound files — the helper re-scans the directory on every notification, so the next ding picks them up automatically. Reload cmux config (`cmd+shift+,`) only if you've also edited `dotfiles/cmux-settings.json`.

All sounds in `dotfiles/cmux/` are loudness-normalized to **-16 LUFS** (EBU R128) so no single clip is dramatically louder than the others. Playback volume defaults to `0.4` (40% of system volume) — quiet enough not to be a jumpscare, loud enough to notice. To override the default, the helper checks two sources in order:

1. **`$CMUX_RANDOM_SOUND_VOLUME`** environment variable. Easy from a shell — but **only effective if cmux inherits a shell environment.** If cmux is launched as a normal macOS GUI app (Dock, Spotlight, Finder), it will not source `.zshrc` and the env var won't be visible to the helper. If you launch cmux from a terminal, this works.
2. **`~/.config/cmux/random-sound-volume`** — a tiny single-line file with the float value. Works regardless of how cmux was launched. Recommended path for GUI users. *Intentionally user-managed and not seeded by `installation/symlink.sh` — create it yourself when you want it.*

```bash
# Option 1: env var (shell-launched cmux)
export CMUX_RANDOM_SOUND_VOLUME=1.0   # full system volume
export CMUX_RANDOM_SOUND_VOLUME=0.2   # quieter than the default

# Option 2: config file (works with GUI-launched cmux too)
mkdir -p ~/.config/cmux && echo 0.6 > ~/.config/cmux/random-sound-volume
```

Useful range `0.0`–`1.0`; values above `1.0` amplify but may clip. To verify which sound is being picked, set `CMUX_RANDOM_SOUND_DEBUG=1` and run the helper directly — the picked file path is printed to stderr.

### Herdr support

The same random-sound engine works with [Herdr](https://herdr.dev) — the terminal agent multiplexer — through the `herdr-random-sound` symlink. Two things differ from cmux:

- **Herdr has no `notifications.command` hook.** cmux runs an arbitrary command per notification; Herdr instead plays *fixed* files via its `[ui.sound]` config (`done_path` / `request_path`), which can't randomize. To get randomized sounds you invoke `herdr-random-sound` from a hook that fires on the moments you'd want a ding — agent **done** and **needs-input / blocked**.
- **Sound pool.** `herdr-random-sound` reads `~/.sounds/herdr/` and falls back to the shared `~/.sounds/cmux/` pool if you haven't created a herdr-specific one, so it works out of the box. Drop files into `~/.sounds/herdr/` to give Herdr its own set. Volume, DND, and env overrides all follow the `HERDR_RANDOM_SOUND_*` prefix (see the helpers table).

**Wiring (best-effort — verify against your installed Herdr build):**

1. **Silence Herdr's built-in sound** so you don't get a double ding. In Herdr's config (TOML):
   ```toml
   [ui.sound]
   enabled = false
   ```
2. **Fire the helper on the notify-worthy events.** Herdr installs state-report hooks into your agent via `herdr integration`; for Claude Code those ride on its native `Stop` (done) and `Notification` (needs input) hooks. Add a hook that calls the helper — e.g. in Claude Code's `settings.json`:
   ```json
   {
     "hooks": {
       "Stop":         [{ "hooks": [{ "type": "command", "command": "$HOME/.helpers/herdr-random-sound" }] }],
       "Notification": [{ "hooks": [{ "type": "command", "command": "$HOME/.helpers/herdr-random-sound" }] }]
     }
   }
   ```
   If you'd rather hang it off a Herdr-managed hook directly, keep that hook's existing socket `report_agent` call intact and add the helper alongside it — and note Herdr may overwrite shell-style hooks on a `herdr integration` reinstall, so a hook you own separately is the safer place.

> This wiring is an initial pass. The exact hook event names / config path should be confirmed on a live Herdr install — the engine and symlink are solid; the glue is what we'll iterate on.

### Agent CLI hooks (Claude Code, Codex, Gemini)

You don't need a terminal multiplexer in the loop at all — the major agent CLIs each have a native **lifecycle hooks** system that can run a shell command when the agent finishes a turn or needs your input. Point those hooks at the matching `*-random-sound` symlink and you get the same randomized, DND-aware, loudness-normalized sounds straight from the CLI.

Each tool reads its own pool (`~/.sounds/claude/`, `~/.sounds/codex/`, `~/.sounds/gemini/`) and **falls back to the shared `~/.sounds/cmux/` pool** if you haven't made a tool-specific one, so all of these work immediately. Per-tool volume/DND/env follow the `CLAUDE_`/`CODEX_`/`GEMINI_` `_RANDOM_SOUND_*` prefixes (see the helpers table). In every snippet below, `$HOME` expands because the command runs through a shell.

> **Latency note:** the macOS Focus/DND probe adds ~0.6–0.9s per invocation (the sound itself is backgrounded). For a hook the CLI waits on at the end of *every* turn, that's noticeable. If you don't need DND-silencing for a given tool, set its `<TOOL>_RANDOM_SOUND_IGNORE_DND=1` to skip the probe and return instantly.

#### Claude Code — `~/.claude/settings.json`

`Stop` fires when Claude finishes a turn; `Notification` fires when it needs input (`idle_prompt`) or permission (`permission_prompt`). `Stop` takes no `matcher`; use `""` on `Notification` to fire on all notification types.

```json
{
  "hooks": {
    "Stop": [
      { "hooks": [{ "type": "command", "command": "$HOME/.helpers/claude-random-sound" }] }
    ],
    "Notification": [
      { "matcher": "", "hooks": [{ "type": "command", "command": "$HOME/.helpers/claude-random-sound" }] }
    ]
  }
}
```

#### Codex — `~/.codex/config.toml`

`Stop` fires right before Codex ends its turn; `PermissionRequest` fires when it needs approval. (Hooks require a reasonably recent Codex — the system stabilized in 2026.)

```toml
[[hooks.Stop]]
[[hooks.Stop.hooks]]
type = "command"
command = '"$HOME/.helpers/codex-random-sound"'

[[hooks.PermissionRequest]]
[[hooks.PermissionRequest.hooks]]
type = "command"
command = '"$HOME/.helpers/codex-random-sound"'
```

After adding these, run `/hooks` inside Codex and **trust** the new `codex-random-sound` hooks — Codex will not run non-managed command hooks until you do, so the config above stays silent until it's trusted (and changing a hook definition later requires re-trusting it).

On an older Codex without hooks, the legacy top-level `notify` key covers turn-completion only (no permission event). It must appear **before** any `[table]` header in the file:

```toml
notify = ["/bin/bash", "-c", "exec \"$HOME/.helpers/codex-random-sound\""]
```

#### Gemini CLI — `~/.gemini/settings.json`

`AfterAgent` fires when the agent loop ends (turn done); `Notification` fires on tool-permission prompts. **Gemini parses the hook's stdout as JSON**, so the command must print nothing on stdout — the `>/dev/null 2>&1; exit 0` guard below guarantees that (the helper is already stdout-silent, but the guard is belt-and-suspenders). Requires Gemini CLI v0.26+.

```json
{
  "hooks": {
    "AfterAgent": [
      { "hooks": [{ "type": "command", "command": "\"$HOME/.helpers/gemini-random-sound\" >/dev/null 2>&1; exit 0" }] }
    ],
    "Notification": [
      { "hooks": [{ "type": "command", "command": "\"$HOME/.helpers/gemini-random-sound\" >/dev/null 2>&1; exit 0" }] }
    ]
  }
}
```

> Event names and config paths above were verified against each tool's docs (mid-2026), but versions move fast — confirm against your installed build. The engine and symlinks are tested; the per-CLI glue is the part to sanity-check live. To test any of them directly: `<TOOL>_RANDOM_SOUND_DEBUG=1 ~/.helpers/<tool>-random-sound` should print and play a pick.

### Do Not Disturb / Focus

The helper exits silently while any macOS Focus / Do Not Disturb mode is engaged, so cmux stops ringing the moment you toggle on DND from Control Center.

It's checked live on every notification, and **any** Focus counts — not just Do Not Disturb:

| Focus active | cmux sound |
| --- | --- |
| Do Not Disturb | 🔇 silent |
| Work | 🔇 silent |
| Sleep | 🔇 silent |
| Reduce Interruptions | 🔇 silent |
| Nap | 🔇 silent |
| Driving | 🔇 silent |
| _(none)_ | 🔊 plays |

If *any* Focus is on, cmux stays quiet; with no Focus engaged, it plays. Toggle a Focus on/off and the very next notification reflects it — no reload needed.

**One-time setup** (the helper relies on a user-created Shortcut because macOS Tahoe retired every other shell-accessible Focus signal — `notifyutil` keys are dead, and `~/Library/DoNotDisturb/DB/Assertions.json` is now Full-Disk-Access-gated):

1. Open the **Shortcuts** app.
2. **File → New Shortcut**.
3. Name it exactly `cmux-focus-check` (the helper looks for that name).
4. In the action search panel, find **"Get Current Focus"** and drag it in. That's the whole shortcut — its output (the focus name, or empty when no focus) becomes the shortcut's return value.
5. Save (⌘S). No need to add it to the Dock or menu bar.

Verify it works (turn DND on first, then off, and re-run between):

```bash
tmp=$(mktemp -t focus.XXXXXX)
shortcuts run cmux-focus-check --output-path "$tmp" --output-type public.plain-text
cat "$tmp"; echo
rm -f "$tmp"
```

You should see the focus name (e.g. `Do Not Disturb`) when one is active, empty when none is.

> The **first** time the shortcut runs, macOS may show a one-time permission prompt to let it read your Focus state — approve it. It won't ask again. (If it's ever declined or unanswered, the helper just fails open and plays the sound, so cmux is never silenced by a missing grant.)

The standard cmux notification banner is unaffected — only this helper's random-sound playback is suppressed. macOS itself decides whether the OS-rendered banner appears based on cmux's per-app Focus filter settings.

To bypass the check (debugging, or you want sound during DND for a specific cmux you've otherwise allowed through), set `CMUX_RANDOM_SOUND_IGNORE_DND=1`. If `shortcuts` is missing or the `cmux-focus-check` shortcut doesn't exist on the machine, the helper fails open and plays the sound — a broken probe never silences cmux. Cost is ~0.6–0.9s of CLI overhead per notification (Apple's Shortcuts runtime is not fast); the sound itself is backgrounded so cmux's notification handling never blocks. If that latency becomes painful across more machines, the longer-term plan is the [`notifyctl` sketch PRD](tasks/prd-notifyctl.md) — a single FDA-grantable Go binary that reads the DND state directly.

Re-normalize after dropping new files into `dotfiles/cmux/` so they match the existing loudness:

```bash
brew install ffmpeg
pipx install ffmpeg-normalize  # one-time

ffmpeg-normalize dotfiles/cmux/*.wav \
  -nt ebu -t -16 -tp -1.5 -lrt 11 \
  -of /tmp/cmux-normalized -ar 44100 -c:a pcm_s16le -ext wav -f
ffmpeg-normalize dotfiles/cmux/*.mp3 \
  -nt ebu -t -16 -tp -1.5 -lrt 11 \
  -of /tmp/cmux-normalized -ar 44100 -c:a libmp3lame -b:a 128k -ext mp3 -f

cp /tmp/cmux-normalized/* dotfiles/cmux/
```

```bash
newrepo                 # run from anywhere
newrepo --help          # usage info
newrepo my-app ~/src    # non-interactive
```

## Prerequisites

- `curl` (pre-installed on macOS and most Linux)
- `git` (pre-installed on macOS via Xcode Command Line Tools; `dnf install git` on Fedora)
- `sudo` access
- **macOS:** [Homebrew](https://brew.sh/) and Xcode Command Line Tools (`xcode-select --install`)
- **Linux:** `dnf` package manager (Fedora)
- `jq` and `zsh` are auto-installed if missing (via `brew` or `dnf`)

## TODO
- [ ] Add ~/.aws and similar credentials — tie in with the .secrets format.
- [ ] Migrate the DND/Focus probe to the `notifyctl` binary once the sketch PRD lands.

## Third-Party Notices

### dotfiles/cmux/ — notification sound pool

All audio files under `dotfiles/cmux/` are licensed via [Envato Elements](https://elements.envato.com/license-terms), licensed to Jonathan Porta for use in this dotfiles configuration. The Envato Elements license is **non-transferable** — if you fork this repo, you'll need your own license (or replace the files with your own sounds) to use these assets.

| File | Title | Author / Source |
|---|---|---|
| `dingding.wav` | Media Help | sonic-boom — [https://elements.envato.com/media-help-NKYMQHD](https://elements.envato.com/media-help-NKYMQHD) (licensed 2026-04-26; previously committed as `dotfiles/cmux-notification.wav`) |
| `british-detective-can-i-ask-you-something.wav` | British Detective Stock Lines Vocal Female Can I Ask You Something | Envato Elements (supplied via [issue #26](https://github.com/JonathanPorta/dotfiles/issues/26)) |
| `british-male-what-do-you-think.wav` | Vox Male What Do You Think Uk | Envato Elements (supplied via [issue #26](https://github.com/JonathanPorta/dotfiles/issues/26)) |
| `english-warrior-can-you-help-me.wav` | English Warrior Dialogue Vocal Can You Help Me Male 30s Voice | Envato Elements (supplied via [issue #26](https://github.com/JonathanPorta/dotfiles/issues/26)) |
| `wizard-i-am-ready-and-waiting.wav` | Wizard Dialogue I Am Ready And Waiting | Envato Elements (supplied via [issue #26](https://github.com/JonathanPorta/dotfiles/issues/26)) |
| `man-asking-for-help-{1..4}.wav`, `.mp3` | Man Asking For Help (4 variants × wav + mp3) | Envato Elements (supplied via [issue #26](https://github.com/JonathanPorta/dotfiles/issues/26)) |
