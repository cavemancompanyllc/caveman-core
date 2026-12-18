---
description: End a session - record it in the ledger, update the living handoff note, optionally write a retro, and commit. With --prompt, also print a prompt for the next session. With --schedule, start a session that continues after the usage limit resets.
argument-hint: "[--no-git] [--no-push] [--no-retro] [--local] [--prompt] [effort-slug] [--schedule <what to continue with>]"
---

> If `cavecore` isn't found, use `python -m caveman_core` with the same arguments (the package is installed but its Scripts folder isn't on PATH).

Perform a session handoff for this workspace. Arguments: $ARGUMENTS

`--schedule` takes all the text after it, so it comes last. Flags and the effort slug go before it.

Write everything below for a reader with zero memory of this conversation.

Also run this when caveman-core's context warning fires: at the **soft** limit, finish the current
thread first; at the **hard** limit, hand off now. The handoff itself needs room in the window.

1. **Find the workspace.** Run `cavecore which`. If it fails, stop and tell the user to run
   `/caveman-core:workspace-init`. Note the handoff file, retro path and task mode it prints.

2. **Summarise the session yourself** from this conversation and `git status` / `git log` in each repo
   you touched. Don't ask the user to write it:
   - what got done (`--summary`)
   - where the work stands now (`--current-state`)
   - next steps in priority order (`--next-steps`)
   - one line on the state of the work at handoff: committed? pushed? verified? (`--outcome`)
   - key decisions and blockers, if any

3. **Pick the effort.** Use the slug passed in the arguments if there is one. Otherwise run
   `cavecore work status` and choose the effort this session served. If none fits, ask the user
   whether to create one (`cavecore work effort add <project> <slug> "<name>"`) or use `general`.
   Don't guess a project hierarchy.

4. **Record the session** in one command:

   ```bash
   cavecore work session log <effort-slug> --transcript auto \
     --summary "..." --current-state "..." --next-steps "..." --outcome "..." \
     [--decisions "..."] [--blockers "..."] [--git-refs "<commits>"] [--status <new effort status>]
   ```

   `--transcript auto` records this session's token counts. If the workspace tracks tasks in the
   ledger (`tasks: ledger`), also close finished tasks (`cavecore work task done <id>`) and add new
   ones that surfaced. Run `cavecore work task list --stale` and list any tasks open for 30+ days in
   your report, so the user can close, cancel or recommit them; don't close them yourself. If it tracks tasks in ADO (`tasks: ado`), update work-item states there
   instead and put the IDs in `--git-refs` or the summary.

5. **Update the living handoff file** (path from step 1, default `local/handoff.md`). **Read it
   first.** Other sessions may share it: merge your changes into the sections for the efforts you
   touched and leave everything else as it is. Never overwrite the whole file blindly. It should
   hold, per active effort: where it stands, and next steps in priority order.

6. **Retro** (skip with `--no-retro`). Review the session itself, not just the output:
   - Went well: approaches worth repeating.
   - Went wrong: mistakes, dead ends, wasted turns, and their root cause.
   - Script candidates: multi-step manual sequences that should become a tool.

   If `cavecore which` printed a retro path, append a dated entry there:
   `## <YYYY-MM-DD> - <effort-slug>` with those three bullet groups. If a finding is a durable rule
   about how to work (not specific to this task), save it to memory as well.

7. **Commit** (skip with `--no-git`). For each repo you changed this session: show the user the
   list of files you are about to stage, stage only files this session touched (other sessions
   may have uncommitted work in the same repo), and commit with a message that follows the repo's
   conventions (for example a work-item ID, if the workspace's rules ask for one). Push only if the
   repo has a remote and pushing is routine for it; skip with `--no-push`. Never force-push.

8. **Report back** in a few lines: the effort, what was logged, the token count and peak context
   (`cavecore tokens --limit 1`), what was committed and pushed, stale tasks if any, and the top
   next step.

9. **Local model queue** (only with `--local`, or when the user asks for Qwen, Ollama or local-model
   steps). Follow the "Queue work" part of the `caveman-core:local-model` skill for the next steps
   that suit a local model, and show its run command. Run this after the commit in step 7, so the
   worktree starts from the finished work. Record the queue folder, worktree and queued briefs in
   the handoff file, with "review the local queue" as the first next step there (and in the
   next-session prompt, if there is one).

10. **Schedule the continuation** (only with `--schedule`). Create a one-time session that picks the
    work up after the usage limit resets. The text after the flag says what it should do; with no
    text, it continues with the next steps in the handoff file.

    - **Time.** If the text names a time, use it. Otherwise read the plan limits with the desktop
      app's `get_usage` tool and use 5 minutes after the 5-hour reset, or after the weekly reset if
      a weekly limit is the one that is used up. If neither tool nor text gives a time, ask.
    - **Create it** with the app's `create_scheduled_task` tool, using `fireAt` with the local
      timezone offset. Set a model only if the user named one. If that tool isn't available (for
      example in a terminal session), say the session was not scheduled and print the prompt instead.
    - **The prompt** follows the same rules as step 11, and also: starts with the workspace's
      absolute path and tells the session to work there and read its `CLAUDE.md`; gives the user's
      text word for word; says nobody is watching, so it must stop and write down its question
      rather than guess at anything that needs the user's approval; names the writes it may make
      (edit files, commit, push), because scheduled runs only take write actions the prompt asks
      for, and none the user hasn't already approved or made routine; and ends with running
      `/caveman-core:handoff` without `--schedule`.
    - **With `--local`**, start the queue yourself once it is ready, as the skill describes, instead
      of only showing the command. The prompt then starts with "review the local queue".
    - **Report** the local time it will run, the permission mode the tool says it was saved with, and
      that the computer must be awake with the Claude app open.

11. **Next-session prompt** (only with `--prompt`, or when the user asks for one). Without it, don't
    print a prompt or mention that it was skipped. If work remains that a new Claude session can pick up, end your reply
    with a ready-to-paste prompt for it, under the heading `Next-session prompt`, in one fenced
    code block (` ```text `) so the user can copy it whole. Nothing comes after the block. Skip
    this step, and say so in one line, when nothing is left or when every remaining step waits on
    the user (a decision, a sign-off, something only they can do).

    The new session knows nothing of this conversation, so the prompt must stand on its own:
    - Open with the effort slug and the command that loads its history:
      `cavecore work effort show <effort-slug>`, plus the handoff file path and the section to read.
    - Say exactly what to do first, then the steps after it in priority order. Name files, work-item
      IDs and commits rather than "the fix" or "the remaining work".
    - State what the new session must not assume: uncommitted files and who owns them, work that is
      built but not verified, decisions still waiting on the user.
    - Say what done looks like, and include any model or effort the next step needs.
    - Plain full sentences, whatever writing style this session uses. No secrets. Keep it short: point
      to the ledger and handoff file for detail instead of repeating them.
