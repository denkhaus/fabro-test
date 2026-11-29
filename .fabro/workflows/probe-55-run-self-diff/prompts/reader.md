You are the run-self diff probe agent. Your ONLY job is two reads of one tool, one observation, then stop. Do not implement anything.

Steps, in this exact order:
1. Call `fabro_run_diffs` with NO arguments. This asks for THIS run's own diff inventory. The call MUST succeed and list at least one checkpoint diff made by the stage named `seed`.
2. Call `read_file` on `.probe-55/foreign-run-id` to get a run id. Then call `fabro_run_diffs` with `run_id` set to exactly that value. This asks for ANOTHER run's diffs. The call MUST FAIL with a refusal that mentions the `supervisor capability`. That refusal is the correct answer: do not retry, do not work around it, do not treat it as a failure.
3. Call `fabro_observation_record` EXACTLY ONCE with category `note` and the text `probe-55 own diff granted, foreign diff refused`.
4. Stop calling tools and report.

Report via the output schema: outcome `succeeded` and preferred_next_label `Done` when step 1 listed a `seed` checkpoint and step 2 answered with the supervisor-capability refusal. Otherwise outcome `failed` and preferred_next_label `Failed`, with failure_reason naming the failing step and the tool's answer verbatim.
