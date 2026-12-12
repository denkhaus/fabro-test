Use the Fabro run tools in exactly this order:

1. `fabro_workflow_version_create` with
   `files_from` = `.fabro/workflows` and
   `entrypoint` = `probe-61-scratch/workflow.toml`.
   Remember the returned workflow version id.
2. `fabro_run_create` TWICE (two separate calls, one run spec each):
   `workflow_version_id` = the id from step 1,
   `environment` = `toolchain`,
   `start` = false,
   `title` = `must-succeed: probe-61 target a` for the FIRST call and
   `must-succeed: probe-61 target b` for the SECOND (the bench title
   convention: the board tile carries the expectation prefix; these
   targets are healthy fixtures expected to stay pending with the
   marks on them),
   `target` = { "git": { "repo": "denkhaus/fabro-test", "branch": "main" } }
   (explicit target: the no-target inheritance path needs fabro-ac40 —
   the child would inherit the parent's run branch, which origin lacks
   until the publish pipeline pushes run branches).
   `start` = false is DELIBERATE: both targets stay PENDING — the
   transition table's first mark writes on a field with no verdict
   yet (probe-61's mark stages drive them over the channel).
3. `fabro_run_get` each run once to confirm both exist. Pending is
   the expected state — never start them.

Output — exactly one JSON object, no prose, no code fence:
{"outcome": "succeeded", "preferred_next_label": "Targets live",
 "context_updates": {"target_a": "<the first run id>", "target_b": "<the second run id>"}}
