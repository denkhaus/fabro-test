Use the Fabro run tools in exactly this order:

1. `fabro_workflow_version_create` with
   `files_from` = `.fabro/workflows` and
   `entrypoint` = `probe-62-scratch/workflow.toml`.
   Remember the returned workflow version id.
2. `fabro_run_create` with one run spec:
   `workflow_version_id` = the id from step 1,
   `environment` = `toolchain`,
   `start` = true,
   `title` = `must-succeed: probe-62 target` (the bench title
   convention: the board tile carries the expectation prefix — this
   target is expected to run green so the worklist serves it),
   `target` = { "git": { "repo": "denkhaus/fabro-test", "branch": "main" } }
   (explicit target: the no-target inheritance path needs fabro-ac40 —
   the child would inherit the parent's run branch, which origin lacks
   until the publish pipeline pushes run branches).
   `start` = true is DELIBERATE: the worklist serves TERMINAL runs —
   the target must run to its terminal state (one command stage,
   seconds).
3. Wait for the target run to reach a terminal state with
   `fabro_run_wait` (or poll `fabro_run_get`). Verify the terminal
   status is succeeded.

Output — exactly one JSON object, no prose, no code fence:
{"outcome": "succeeded", "preferred_next_label": "Target terminal",
 "context_updates": {"target_id": "<the target run id>"}}
