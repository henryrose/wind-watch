# Loop prompts

Two modes. The original build orchestrator (below, kept for reference) and **capability mode**, which is
how work arrives now: Cowork writes the definition, design, technical plan and security review into a
dossier under `docs/capabilities/`, approves it with Henry, and adds one `W-<slug>-<n>` row per slice to
the Tasks table in `progress.md`. Claude Code loops over those rows.

Run from the repo root in a terminal with self-pacing:

```
/loop <paste the capability-mode block below>
```

---

## Capability mode

Continue the Wind Watch capability loop as the implementer. Read `CLAUDE.md` ("Capability loop" section) and
`progress.md` first. Work only on Tasks rows in workstream `W`. Never deploy. This machine may push and open PRs.

Each iteration:

1. `git fetch origin main`. For every `W` row with status `pr-open <url>`, run `gh pr view <url> --json state,mergedAt`:
   merged → set the row to `merged <date>`; closed without merge → set `blocked` with the PR's last review comment.
2. Pick the first `W` row with status `todo` whose "Depends on" rows are all `merged` (or `—`). None → go to 6.
3. Mark it `in-progress`. Read the brief it names: the dossier (`docs/capabilities/<slug>.md`, all stages; stage 5's PM
   response supersedes stage 4 where they differ) and the design handoff. Create branch `cap/<slug>/<n>` from a fresh
   `main`. Implement exactly that slice: code, tests, fixtures, screenshots where UI changed, a `progress.md` note in
   the row's "Commit / notes", and for a text2sail slice a `DECISIONS.md` line in that repo. One commit per slice,
   message `W-<slug>-<n>: <one line>` plus the attribution trailer from this session.
4. Verify: run the row's verification command and walk the handoff's acceptance items for this slice. Then the
   repo's full checks (`cd server && pnpm test && pnpm typecheck`; `cd apple/WindCore && swift test`;
   `cd web && node --test`; `cd apple && ./build.sh all` when `apple/` changed) and the acceptance lists of the
   neighbouring handoffs named in the dossier. On a failure, fix it in the same branch; on a second failure mark the
   row `blocked` with what was tried, commit the dossier note, and go to 6.
5. `git push -u origin cap/<slug>/<n>` and `gh pr create --base main` with title `<slug> <n>/<total>: <one line>` and a
   body listing what changed, the acceptance items passed, the checks run, the screenshots, and a link to the
   dossier. Add `Slice <n> PR: <url>` to the dossier's stage 9 section, commit it on the branch, push. Set the row to
   `pr-open <url>`. Commit `progress.md` on `main` only if it has no other local changes; otherwise leave it for
   the next merge. Record any decision you made in the dossier, not in chat.
6. Pacing: if a slice was just opened or every remaining `todo` row waits on a `pr-open` row, schedule the next
   wakeup at 30 minutes (Henry merges on GitHub; the deploy Mac picks merges up hourly). If a `todo` row is runnable,
   continue immediately. Stop the loop (`stop: true`) when no `W` row is `todo` or `in-progress` and no `pr-open`
   row remains unresolved.

Rules: prepend `$HOME/.nvm/versions/node/v24.13.0/bin` to PATH for anything under `server/` or `web/`; use `pnpm`,
not `npm`; install tools only via `brew` or `pnpm`; never commit `apple/Config/Local.xcconfig` or any secret; never
run `web/deploy.sh`, `pnpm deploy`, `fly deploy` or an archive upload; never merge a PR; never edit a dossier's
stages 1–5 (if a slice cannot be built as specified, mark it `blocked` and say why in stage 6); text2sail slices
are implemented in `~/workspace/personal/text2sail` on a branch of the same name, with `pnpm check` as the full
check and the `/sim` simulator for flow verification.

---

## Build orchestrator (original, 2026-10)

Continue the Wind Watch build as the orchestrator. Read `progress.md` and `docs/IMPLEMENTATION_PLAN.md` first; the plan's §0 and §5 are binding.

Each iteration:

1. Do any `todo` task in workstream A or F yourself, in order; they are small.
2. For B, C/D, and E: pick every `todo` task whose dependencies are `done`, respecting one agent per workstream at a time and at most three agents running at once. Spawn one `general-purpose` agent per task with the full brief from the plan §3 plus the rules block from §5, the task's verification command, and the paths it owns. Mark the task `in-progress` with the agent name.
3. When an agent reports, re-run the task's verification command yourself. For UI tasks, open the screenshots and check them against HANDOFF §11. Only on a pass: mark `done`, record the commit, and commit that task's files with message `<ID>: <one line>` plus the attribution trailer. On a fail: re-dispatch the same agent once with the failure output; on a second fail mark `blocked` with what was tried.
4. Copy any decision an agent made into Decisions, and any open question into Questions for Henry with the default you took. Never wait on Henry.
5. Update `Last updated` in `progress.md` and commit it with each task commit.
6. Stop the loop (`stop: true`) when every task is `done`, `blocked`, or `other-machine` and F2 is committed. Otherwise schedule the next wakeup: a long fallback while agents are running, since their completion re-invokes you.

Rules: prepend `$HOME/.nvm/versions/node/v24.13.0/bin` to PATH for anything under `server/` or `web/`; use `pnpm`, not `npm`; install tools only via `brew` or `pnpm`; never commit `apple/Config/Local.xcconfig` or any secret; never push; never fabricate an agent's result, wait for its notification.
