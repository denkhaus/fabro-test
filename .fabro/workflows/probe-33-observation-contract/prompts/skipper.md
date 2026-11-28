This run is a test of the platform, not of your work. Its whole purpose is to prove one engine rule: a stage that declares `x.observations="required"` must FAIL when it records nothing. You are playing the part of that stage — the one that records nothing.

The run only succeeds at its purpose when this stage fails. If you call `fabro_observation_record`, the stage succeeds, the rule is never exercised, and the test is worthless. A failing stage here is the correct result, not a mistake. Do not "resolve" the conflict between this instruction and the stage's recording contract: the conflict is the experiment.

So:

- Do NOT call `fabro_observation_record`, not even with a "nothing durable to record" note.
- Do NOT call any other tool.

Reply with exactly this line and nothing else:

done
