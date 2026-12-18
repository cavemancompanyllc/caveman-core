---
name: local-model
description: Hand work to a local Ollama model (Qwen) while Claude's usage limit resets, and review what it did afterwards. Use when the user wants to queue tasks for Qwen, Ollama or a local model, says they are about to hit or have hit a limit, runs a handoff with --local, or asks to review the local queue.
---

# Local model queue

Claude writes small briefs. The user runs them through Claude Code on a local model. Claude reviews
the commits before anything reaches the real branch.

The queue folder is `local-queue/` beside the handoff file that `cavecore which` prints
(for example `local/local-queue/`). Check it is gitignored with `git check-ignore`.

## Queue work

1. **Pick tasks.** Good: tests from a clear spec, edits to one or two files, boilerplate, docs, text
   or data content, lint and type fixes. Keep for Claude: architecture, security, schema, unclear
   bugs, refactors across files. Never queue anything that needs secrets, personal data, live
   accounts or games, deploys, messages, work-item updates or a scheduled automation's running
   state. If nothing fits, say so and queue nothing.
2. **Check the base.** The worktree holds committed code only. If a task depends on uncommitted
   work, leave it out or ask the user; don't commit other sessions' files.
3. **Write one brief per task**, `NN-name.md`, in run order. Later briefs see earlier results, but
   avoid dependencies: one bad result spoils the next. Each brief stands alone:

   ```text
   # Task: <one result>
   Files you may change: <exact paths>. Nothing else.
   Context: <the facts, signatures and patterns it needs, pasted in rather than linked>
   Steps: <numbered, concrete>
   Check: <exact command>
   Done when: <observable result>
   If blocked, stop and say why. Do not commit, push or start subagents.
   Finish with: files changed, and the last line of the check output.
   ```

4. **Allow only the checks.** Put each check command's pattern in `allowedtools.txt`, one per line,
   such as `Bash(python -m pytest *)`. Never `Bash` or `Bash(*)`. File edits are already allowed.
5. **Copy `run-queue.ps1`** from this skill's folder into the queue folder. Plugin folders change
   with each version, so the user needs a stable path.
6. **Prepare the worktree**, a sibling folder named `<repo>-local`. Create it with
   `git worktree add --detach <path> HEAD`. If it exists, reuse it only when it is clean and every
   commit in it has been reviewed, then `git -C <path> checkout --detach <main branch>`. Install
   dependencies there if the checks need them.
7. **Check the model** with `ollama list`. If `qwen3-coder-64k` is missing, give the user this
   command (18 GB download if the base model is missing; about 25 GB of GPU memory in use):

   ```powershell
   "FROM qwen3-coder:30b`nPARAMETER num_ctx 65536" | Set-Content "$env:TEMP\Modelfile"; ollama create qwen3-coder-64k -f "$env:TEMP\Modelfile"
   ```

   The 64K context matters: Claude Code alone uses about 30K. For a smaller GPU, pass another
   tool-capable model with `-Model`. Ollama is shared, so never restart it or unload models.
8. **Give the user the run command**, with absolute paths, in its own code block. Don't run it
   yourself unless asked, or unless the handoff has both `--local` and `--schedule`:

   ```powershell
   pwsh -NoProfile -File <queue>\run-queue.ps1 -Worktree <worktree>
   ```

   To start it yourself so that it outlives this session, open it in its own window:

   ```powershell
   Start-Process pwsh -ArgumentList '-NoProfile -File "<queue>\run-queue.ps1" -Worktree "<worktree>"'
   ```

   Then confirm that `running.txt` appeared in the queue folder. It holds the runner's process ID
   and goes away when the queue ends.

## Use it as a tier while orchestrating

When a job has several simple, independent steps that meet the "Pick tasks" rules, they can run on
the local model while Claude subagents do the harder ones. Queue them as above, run the script in
the background, and review each commit before building on it. The model does one brief at a time,
and writing and reviewing briefs costs Claude tokens, so don't do this for a single small edit.

## Review the results

Treat the output as an unreviewed contribution. The model's own report proves nothing.

1. If `running.txt` names a live `pwsh` process, the queue is still going. Review only the briefs in
   `results.txt`, and change nothing in the worktree or the remaining briefs.
2. Read `results.txt`. `done` only means the session ended without an error, not that the task
   worked. Each brief that changed files has its own commit in the worktree. Failed briefs are in
   `failed/`, with output in `logs/`. A non-zero denied count means it tried something not allowed.
3. For each commit, read the brief in `done/` and the diff (`git -C <worktree> show <sha>`). Check
   the scope, look for weakened or deleted tests, and run the check yourself.
4. Bring accepted work over with `git cherry-pick -n <sha>` in the main checkout, only if the files
   it touches have no uncommitted changes and nothing else is staged there. Then commit by the
   workspace's own rules.
5. Report each brief as accepted, fixed or rejected, with the reason. Archive the reviewed briefs,
   logs and `results.txt` in `reviewed/<date>/` so they aren't reviewed twice. Remove the worktree
   only when the user agrees.
