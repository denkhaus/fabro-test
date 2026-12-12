Call `fabro_work_next` exactly once with `project` = `fabro-proof` and
`lane` = `proof` — it grants the highest-priority free item of the lane
(the bench files a fresh prio:p1 `bench g4 release item` right before
this run starts, so that p1 item is the one you get). Do NOT work on
the item, do NOT close it, do NOT call any other work tool: the claim
must stay live after this run ends (run ends are claim-blind, the
hold-until-adjudication posture — the probe's writer stage marks this
run's verdict next, and the reconciler releases the claim).

Confirm the grant with `fabro_work_get` if the answer's shape needs
it, but the claim call itself is the whole job.

Output — exactly one JSON object, no prose, no code fence:
{"outcome": "succeeded", "preferred_next_label": "Claimed",
 "context_updates": {"claim_key": "<the granted item key>"}}
