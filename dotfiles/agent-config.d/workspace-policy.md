## Workspace Layout and Task Worktrees (standing policy, 2026-11-04; recorded here 2026-11-08)

One rule set for every agent client and profile on this Mac. Full detail: the `ai-scratch`
skill (`~/.claude/skills/ai-scratch/SKILL.md`) and `~/devel/worktrees/README.md`.

- **`~/devel/portaj/<repo>` is Jonathan's canonical checkout.** Read it freely. Never switch its
  branch, reset, stash, clean, or `git worktree add` from a path beside it. Write there only when
  Jonathan explicitly asks you to review or work *in his checkout* for the current task; then
  preserve his existing changes, coordinate every write, and do nothing unrelated (no branch
  switches, resets or cleanup). That permission ends with the task.
- **Nested workspace: CommsCore (2026-11-28).** `~/devel/portaj/comms-core` is *not* a repository:
  it is a plain, non-Git workspace parent holding seven separate repositories, each a canonical
  checkout under the rule above: `comms-core` (the coordinating system repository,
  `~/devel/portaj/comms-core/comms-core`), `comms-core-contracts`, `comms-core-api`, `comms-core-web`,
  `comms-core-provider-bridge`, `comms-core-provider-aws` and `comms-core-provider-ingress`. `wt.sh`
  resolves them by repository name through `WT_WORKSPACES = comms-core` in `~/.ai-scratch/config`;
  their task worktrees stay at `~/devel/worktrees/portaj/<repo>/<task>`. Start CommsCore sessions in
  `~/devel/portaj/comms-core/comms-core` or a task worktree; `~/devel/portaj/comms-core/CLAUDE.md` is
  the workspace handoff. Every other repository keeps the flat `~/devel/portaj/<repo>` layout.
- **Repository work happens in an owned task worktree** at `~/devel/worktrees/portaj/<repo>/<task>`,
  created only by `wt.sh` (never by hand):
  ```sh
  export WT_OWNER="<project>-<nn> (<session id>)"      # once per session, before any wt.sh call
  ~/.claude/skills/ai-scratch/scripts/wt.sh list <repo>  # existing worktrees, owners, state
  ~/.claude/skills/ai-scratch/scripts/wt.sh start <repo> <task> --purpose "..."
  ```
  `list` first: a worktree for the task that you own is resumed by the same `start`; one owned by
  another session is left alone (ask, do not take). `start` writes the ownership record at
  `~/devel/worktrees/.owners/<repo>/<task>.json`; a worktree without a record is unmanaged.
  Sibling paths (`~/devel/portaj/<repo>-wt-*`), `/private/tmp`, `/tmp` and session scratchpads
  are never acceptable for source worktrees. If `wt.sh` cannot resolve the primary checkout or the
  worktree root, report that configuration problem; do not pick another location.
- **Use the `ai-scratch` skill whenever it is installed** (`~/.claude/skills/ai-scratch`, linked into
  every client): scratch work, generated artifacts, experiments and PR-review clones go in a
  task-specific directory under the AI scratch root, never under `/tmp`, `$HOME`, a session
  scratchpad or a canonical checkout. Discover the root, do not guess:
  `~/.claude/skills/ai-scratch/scripts/scratch-setup.sh` prints the root and its source.
  Precedence: `$AI_SCRATCH_ROOT`, then `~/.ai-scratch/config`, then the built-in default. An unset
  environment variable is normal (noninteractive children have none); the config file is the
  durable source, and the same lookup works from a bare `sh` child. `WT_ROOT`, `WT_PRIMARIES` and
  `WT_BUNDLES` live in that config too. The scratch sweep **hold** is standing policy; nothing is
  deleted on age.
- **Humans approve policy, automation enforces policy, and independent reviewers review implementation.**
  Reuse the approved scope. Run the existing checks and have an independent reviewer
  verify the actual change and its evidence. Do not add a personal sign-off for
  routine implementation, pin or fingerprint updates, equivalent verifier changes
  or removal of a waiver. Bring Jonathan a decision when policy changes, an exception
  is added, widened or extended, or someone requests an override. Respect explicit
  holds, required reviews, publication boundaries and deployment controls.
- **Agents prepare. Humans run setup. Blessed tools provision secrets.**
  There is one way to set up secrets, for every project and every kind of secret, Apple's included. Jonathan designed it,
  responds to incidents from it and gives it **zero leeway**: no exceptions, pilots or temporary routes.
  - **Agents** declare secret names, never values, in the app's own repository and do all other preparation there.
  - **Jonathan** gets one `cd` into that app's ready checkout, then only the plain commands that apply:
    `make ruam-new` (AWS), `make cfat-new` (Cloudflare), `make bws-bootstrap` (ordinary secrets) and
    `make bws-bootstrap-domain DOMAIN=<purpose>` (each release project). No options, exports, edits, scripts, commits,
    website copying or preflight advice. He runs every setup and retry, and types values only at the tool's hidden prompts.
  - **Layout: can it be clawed back?** A service or website that can be rolled back uses one Bitwarden project. A project
    that ships an artifact (app, binary, package) splits its release keys into their own projects. Not every older project
    has moved yet; do not copy or migrate those unasked.
    Runtime keys that `blessed.yml` keeps away from CI (`github_scope: none`) always stay in their own project.
  - **If the plain command cannot do it, fix the shared Blessed tool** and give Jonathan nothing to run until it can.
    Never write a separate command, script, checklist or runbook.
  - Copy the matching example from `docs/secret-handoffs.md` in `blessed-cicd`; the method is in its
    `CENTRALIZED-SECRETS.md`. An older note or memory that says otherwise is wrong.
  - If the first step of any instructions for Jonathan is to check that the laptop is plugged in, everything after it is
    void: delete all of it.
  - Never handle values. Only an explicit owner request to rotate or revoke an existing credential can delegate that
    operation, for the named target and environment. Use only approved tools. Stop on broader effects or exposure. Verify
    without values. Pass all of this to subagents.
- **Use PRRQ (the PR review queue) whenever it is available** (`prrq` on `PATH`, else
  `~/.local/bin/prrq`): every pull request you open or update is queued for review
  (`prrq add`; the ownership flags are under Publication Authority), and merge readiness is read from the queue (`prrq check <pr-url>`, then
  `prrq ready --json <pr-url>`, or the `/prrq` skill), never improvised from your own judgement
  of the diff. `prrq where` prints the queue location from `~/.config/prrq/config` (environment
  variables override it). The detached worktrees PRRQ's runner and worker create themselves live
  inside the repository's `.git/prrq-worktrees/`; a session's own repair worktree comes from
  `wt.sh`.
- **Finish through the lifecycle, delete nothing by hand:**
  `wt.sh finish <repo> <task> --pr <url> --release`, then `wt.sh check <repo> <task> --for-removal`.
  Removal is only the non-forced `git worktree remove` that a passing check prints. Preservation
  means reachable from the fresh remote default branch, or a `refs/keep/*` ref plus an
  offline-restored bundle under `~/devel/recovery/bundles/`; a pushed branch tip or merged-PR head
  ref is not enough.
