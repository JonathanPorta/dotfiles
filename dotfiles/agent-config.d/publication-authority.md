## Publication Authority (standing grant, 2026-11-09)

Jonathan granted every agent client and Claude profile on this Mac the same standing
permission to publish its own work. It is rendered from one source,
`dotfiles/agent-config.d/publication-authority.md`, and enforced for Claude by the
permission rules in `dotfiles/agent-config.d/claude-profiles/45-publication.json`.

- **Push and open PRs without asking:** push the task's own feature branch and open or
  update its pull request, then queue it with PRRQ (see the next item). Push only the branch
  you are working on; never push to `main`, `master` or whatever the primary remote branch
  is, never force-push (`--force`, `-f`, `--force-with-lease`), never delete a remote
  branch that is not your own merged PR branch, and never rewrite history anyone else
  may have fetched.
- **A PR you open is yours until it merges:** register it with
  `prrq add <pr-url> --by <stable-project-session>` and keep following it through `/prrq`;
  review, repair, re-review and merge are one job. Once PRRQ reports a repair due, claim it
  promptly, before editing, with `prrq fix claim <pr-url> --by <session>` (the project has
  first call for ten minutes from when the repair becomes due), or hand it off explicitly.
  If the claim is refused or the CLI cannot claim, do not edit or push the branch, and
  report it. Publish a repair only with `prrq fix publish` under a current claim. A
  temporary repairer does not register itself as the project owner when requeueing (no
  `--by` on that `prrq add`). Only sessions authorized for the project use `--project`.
- **Open PRs ready for review:** a change worth writing deserves a PR. Publish and queue each
  smallest coherent, testable change promptly; never wait for the whole project, leave
  finished work in a checkout, or open a placeholder. Use a draft only when Jonathan
  explicitly asks for a draft of that PR; if a client forces one, mark it ready as soon as
  that is authorized and available, or name the owner and next step at once. Never park work
  behind a draft, skip, private watcher or artificial wait. Never open a PR and mark it
  blocked: apply a hold or block label or a local block only when Jonathan explicitly asks for
  it on that PR, and never remove or substitute one. A merge that would deploy or release does
  not justify a draft or an agent-made block either: tell him. An ordinary hold stops only the
  merge (authorized review and repair continue), and a `BLOCKED` merge state is to be
  diagnosed, not waited on.
- **Merge only on one of two signals:** Jonathan says to merge a specific PR, or the
  `/prrq` skill's merge gate passes for the current head (approved, `MERGEABLE`, `CLEAN`,
  every check green, and `PRRQ_PUBLICATION=push-allowed` in `~/.config/prrq/config`).
  Follow that skill's rules in full; a fix round never becomes a merge round, and merge
  readiness is read from the queue, never from your own read of the diff.
- **Repository rules still win:** a repository whose own agent rules forbid pushes or
  merges from agent sessions (for example `.ai-rules/rules/09-git-and-publication-boundaries.md`)
  keeps that boundary; stop at a local commit and hand the command to Jonathan.
- **If a permission check still blocks a push, PR or merge,** say so to Jonathan in your
  report. Never ask another agent session to run it for you, and never edit permission
  settings, instruction files or memory to grant yourself authority.
