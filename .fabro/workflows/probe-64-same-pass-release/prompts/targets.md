Use the Fabro run tools in exactly this order:

1. `fabro_workflow_version_create` with
   `files_from` = `.fabro/workflows/probe-64-claim-scratch` and
   `entrypoint` = `probe-64-claim-scratch/workflow.toml`.
   (The collection keys every file as `<dir-last-component>/<path>`: the
   entrypoint must carry the `files_from` directory's last component as
   its prefix — naming the scratch dir directly is the shape that
   matches. fabro-4b29.)
   Remember the returned workflow version id.
2. `fabro_run_create` with one run spec:
   `workflow_version_id` = the id from step 1,
   `environment` = `toolchain`,
   `start` = true,
   `title` = `must-succeed: probe-64 claim scratch` (the bench title
   convention: the board tile carries the expectation prefix — this
   run is expected to grant the p1 target and succeed),
   `target` = { "git": { "repo": "denkhaus/fabro-test", "branch": "main" } }
   (explicit target: the no-target inheritance path needs fabro-ac40 —
   the child would inherit the parent's run branch, which origin lacks
   until the publish pipeline pushes run branches).
   `start` = true is DELIBERATE: the child claims the bench's p1 item
   during its run and ENDS — the claim stays held post-terminal (run
   ends are claim-blind, work#1774), which is exactly the state this
   probe's writer stage marks and the reconciler releases.
3. Wait for the target run to reach a terminal state with
   `fabro_run_wait` (or poll `fabro_run_get`). Verify the terminal
   status is succeeded.

Output — exactly one JSON object, no prose, no code fence:
{"outcome": "succeeded", "preferred_next_label": "Target terminal",
 "context_updates": {"target_id": "<the target run id>"}}
