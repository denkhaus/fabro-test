#!/usr/bin/env nu
# THE workbench: pre-clean the board, then all probes + platform checks
# + mini integration with publish. Every run carries label bench=<id>.
# Red/green table per facet; red -> exit 1.

# The bench adapter library (scripts/lib/bench.nu) owns the platform
# adapters: server resolution, the local-server guard, the auth header,
# the gh shape normalization, the run lifecycle pieces, the events walk,
# and the landing. This file is a driver: it composes the adapters, it
# does not re-implement them (one fix reaches every driver).
use lib/bench.nu *

# The retry-latest facet (work#1320): sourced for its drive fn — no
# main here (sourcing a main-bearing file would run it). The satellite
# carries its own dependencies (it uses the adapter library itself).
source retry-latest-facet.nu

# Probe registry: default expectation per workflow (probe-06 expects the
# blocked(parked) park of its guard kill — work#1908: the park is
# non-terminal, the blocked column's "not in order" signal; probe-09
# expects SUCCESS under ADR-0051 — the denied write quarantines and is
# named, the run lives).
const PROBES = [
    [name expect];
    [probe-01-schema succeeded]
    [probe-02-envelope succeeded]
    [probe-03-tools succeeded]
    [probe-04-runtools succeeded]
    [probe-05-hooks succeeded]
    [probe-06-guards parked]
    [probe-07-artifacts succeeded]
    [probe-08-interview succeeded]
    [probe-09-envelope-deny succeeded]
    [probe-11-admission-deny refused]
    # fabro-70af residual probes: the preamble family enforced (PART 2b,
    # PR #350 salvage) — green proves the enforcement end to end.
    [probe-17-preamble-contract succeeded]
    [probe-18-preamble-budgets succeeded]
    [probe-19-consume-keys succeeded]
    [probe-20-skill-token succeeded]
    [probe-21-blob-marker succeeded]
    [probe-12-tier-shape succeeded]
    [probe-13-runid succeeded]
    # probe-14: known-red until the petri full-history checkout hardening
    # (fabro-df60 option a, petri 603e40e, 2026-09-28); green since.
    [probe-14-shallow succeeded]
    # probe-15: two path-like /tokens in a stage prompt must not kill the
    # agent session (fabro-3fce: pebble's skill expansion fired on
    # harness-assembled input; a red probe-15 means the class is back).
    [probe-15-skills-two-tokens succeeded]
    # probe-16: a sandbox=false hook must read FABRO_HOOK_CONTEXT with a
    # non-empty run id (petri 5bdb90c, fabro-b714). The workbench also
    # checks the run's hook notes for a failed host hook.
    [probe-16-hosthook succeeded]
    # probe-22: diagnostic capture (fabro-114c) — the run sandbox's full
    # env, effective git config, ambient scratch-commit identity, and the
    # run branch's checkpoint identities, echoed into the run log.
    [probe-22-sandbox-env succeeded]
    # Work-line probes (fabro-6041): the central tracker denkhaus/work,
    # project fabro-proof, NO seeds anywhere in the path.
    [probe-23-work-claim-release succeeded]
    # probe-24: the c98c regression net. GREEN since 2026-10-24 (pebble
    # 47a036fd — the marker replaces the flag; probe run 01M5Q5TMJ8:
    # two is_error tool results, zero unsupported_control warnings, the
    # agent quoted the [TOOL ERROR] markers).
    [probe-24-tool-error-wrap succeeded]
    # probe-25: the work-item lifecycle roundtrip (fabro-6041 user
    # direction 2026-10-25) — create -> show -> update -> close, the
    # closeout agent's exact tool set (fabro-9986's first productive
    # dependency, deterministically green before any lap relies on it).
    [probe-25-work-roundtrip succeeded]
    # probe-26 (work#1029, user bench directive 2026-10-28): the
    # terminal-status split net. The fixed shape (explicit conditional
    # bounce) must land succeeded WITH the run PR; the catch-all twin
    # (the pre-fix lane-graph shape) must land failed/workflow_error
    # with NO PR — pinning both directions so any future fold/graph
    # regression reddens the bench.
    [probe-26-gate-bounce succeeded]
    [probe-26-gate-bounce-catchall failed]
    # probe-27/28 (user testing-philosophy directive 2026-10-28: targeted
    # single-aspect probes that compose — real lane graphs deliberately
    # NOT bench material): 27 pins the ADR-0019 property the fail-open
    # arms compose on (gh absent in the toolchain sandbox); 28 pins the
    # closeout work-create argv grammar against the TOOLCHAIN's fabro
    # CLI (the fabro-repo smoke only sees the host CLI — run
    # 01M60NX9W7N6 lost a filing to a clap reject here).
    [probe-27-gh-absent succeeded]
    [probe-28-work-create-argv succeeded]
    # probe-29 (work#1054): the gate env-scrub idiom — the engine injects
    # FABRO_SERVER (channel mount), the gate's cargo tiers must not see it.
    [probe-29-gate-env-scrub succeeded]
    # probe-30 (work#1057, restored fabro-6baf guard; expectation FLIPPED
    # by work#1072, re-contracted by work#1908): the third consecutive
    # gate red exits to the human as a PARK — the check arm asserts the
    # non-terminal shape blocked(parked) (the blocked column's
    # "not in order" signal), not failed+deadlock (the pre-#1072 shape),
    # not workflow_error (the breaker cutting an unbounded bounce),
    # not succeeded (a plain gate-green exit beside the kind edge would
    # leave the finish unclassified). The park is non-terminal, so the
    # facet polls the park shape instead of `fabro wait` (which would
    # poll forever — the park's exit is a disposition, not a verdict).
    [probe-30-three-reds parked]
    # probe-31 (work#1073, born from the 2026-10-30 loop lap): the
    # in-sandbox work CLI over the run channel — the exact evidence.nu
    # call shape. Asserts every link: env token + FABRO_SERVER, the
    # socket file in the sandbox fs (the compose bind), the handshake
    # enforcement (403 bare / 200 with token), and the CLI round trip.
    # The bench gap it closes: probes 23/25 drive the ENGINE work tools;
    # nothing drove the channel CLI until the loop lap caught the
    # fork.26/fork.27 version skew red in production.
    [probe-31-channel-cli succeeded]
    # probe-32 (ADR-0038 stage 1, denkhaus/work#1082): a granted stage
    # records one observation and the entry reaches the run's stream —
    # the tool call (pebble ToolCallCompleted), the platform record
    # (observation.recorded with the exact category and text), both
    # asserted on the events the run left behind.
    [probe-32-observation-record succeeded]
    # probe-33 (ADR-0038 stage 1): a required stage that never calls the
    # recorder is INVALID — the engine's presence contract fails the
    # stage with bad_output and a reason that names the tool and the
    # "nothing durable to record" empty entry, and the run goes red.
    [probe-33-observation-contract failed]
    # probe-34 (ADR-0038 stage 3, denkhaus/work#1082): the closure-radius
    # gate end to end — the run's own observation record (its (run, seq)
    # identity read off the folded stage view) blocks a linked item's
    # close with the 409 listing, and force overrides with the response
    # echoing exactly the overridden item. All HTTP; no binary in the
    # path.
    [probe-34-close-gate succeeded]
    # probe-35 (work#1070, the mulch cutover): the toolchain sandbox
    # carries the NATIVE mulch binary and NOT the retired ml — the
    # command arm fails loudly while the toolchain pin predates the
    # fork.29 pairing (the pin guard enforces tag == deployed server).
    [probe-35-mulch-binary succeeded]
    # probe-37 (ADR-0039 stage C, denkhaus/work#1107): the script-stage
    # door of the observation surface — stage self-awareness (the engine
    # binds FABRO_RUN_ID/FABRO_NODE_ID/FABRO_EXECUTION/FABRO_FIRING into
    # command scripts) and `fabro observation record` through the run
    # channel with NO identity flags. The post-check asserts the record
    # landed AND folded onto the recorder's stage card — the fold only
    # holds when the env-bound position IS the stage's real position.
    # Window note: the CLI arm needs the pinned toolchain to carry the
    # verb (fork.30); until then it fails loudly with the skew named
    # (the probe-35 precedent).
    [probe-37-observation-cli succeeded]
    # probe-39 (ADR-0039 stage D part 2, denkhaus/work#1107): the
    # adjudicator's four READ doors over the run channel — run queue,
    # observation list, work radius, work comments — driven with the
    # SAME argv the fast-path script drives (pinned equal to the fabro
    # repo's work-channel builders by the lane-commons battery), with
    # the JSON RECORD shapes the fast path parses. The shapes are the
    # point: a record/array drift silently empties a production read
    # (the observation list's bare array was caught by exactly this
    # contract, pinned in fabro's orchestration ITs). Radius/comments
    # need an open proof item — proof-ensure runs first.
    # Window note: every leg needs the fork.30 toolchain pin; until
    # then the probe fails loudly naming the skew (probe-35/37 class).
    [probe-39-adjudicator-reads succeeded]
    # probe-40 (ADR-0039 stage E, denkhaus/work#1107): the merger's
    # write door and the closing pass's verdict-flipped read over the
    # run channel — the merge door REFUSES this probe's run because its
    # workflow declares no merge grant (ADR-0052: the teaching names the
    # missing [run.grants] declaration and no workflow name; probe-46
    # is the declared half), the settled-verdict queue read returns the
    # record the closing pass parses, and the
    # grammar legs refuse teaching (bogus verdict; pending is the
    # default queue, never a filter).
    # Window note: the merge verb and the verdict filter need the
    # fork.30 toolchain pin; until then the probe fails loudly naming
    # the skew (probe-35/37/39 class).
    [probe-40-merger-doors succeeded]
    # probe-41 (work#1107 stage F): the watchdog's read doors —
    # `fabro automations list` + `fabro ps -a --workflow <gear>` over the
    # run channel from a real toolchain sandbox. Absent gear automations
    # read disabled (the pause is authoritative): silence is health. The
    # stall LOGIC and alarm arm are pinned by fabro's
    # watchdog/scripts/stall-check-smoke.nu (battery-registered).
    [probe-41-watchdog succeeded]
    # probe-42 (ADR-0038 stage 3, denkhaus/work#1082, the fork.32
    # observation batch): the link LIFECYCLE on the wire — the half
    # probe-34 leaves uncovered. The reverse join (linked_work_items
    # on the observation list) could silently serve [] forever with
    # no bench noticing (exactly the gap the fork.32 mock fix exposed
    # on 2026-11-09); the dedupe at the edge and the unlink arm (the
    # radius reads the LIVE table — an unlinked radius closes
    # unforced) ride the same chain.
    [probe-42-observation-links succeeded]
    # probe-43 (denkhaus/work#1252): the engine environment-build path —
    # the workflow declares its OWN toolchain environment (inline
    # dockerfile, provider docker), so every run COOKS an image at scope
    # acquisition at bench scale and the marker stage proves the scope
    # runs on the built image. The fork.33 cook failures were invisible
    # to a green table because no facet drove this path; a red here
    # names the build (the enriched plugin error carries the cause
    # chain and the daemon output tail since work#1253).
    [probe-43-env-build succeeded]
    # probe-44 (denkhaus/work#1277, sprint 86): the placement-guard stop
    # facet — a red guard with on_failure=exit ends the run failed AT
    # the guard; the unconditional downstream edge never fires. The
    # pre-fix shape (default `route` policy) ran the downstream stage
    # after the red guard — the sprint-85 develop misfire, pinned red
    # first in this repo before the attribute landed.
    [probe-44-guard-stop failed]
    # probe-46 (ADR-0052, denkhaus/work#1716 step 3): the declared half
    # of the merge door's authorization. The probe's workflow declares
    # the merge grant in [run.grants]; the door lets the run past the
    # grant check and refuses on the target (a run id that does not
    # exist), so nothing merges. The refusal must not be the grant
    # teaching — the door reads the declaration, never the workflow's
    # name. probe-40 carries the other half (no declaration: refused).
    [probe-46-declared-grant succeeded]
    # probe-48 (denkhaus/work#1775, fabro PR #737): the THREE observation
    # categories — painpoint, note and the new deferred — record through
    # the script-stage door and the feed serves each by name. The
    # workbench post-check of this probe also asserts the per-category
    # counts on the run (facet 49).
    [probe-48-observation-categories succeeded]
    # probe-52 (denkhaus/work#1778, the adjudicator batch): the create
    # half of the facet — the probe's own stage node carries
    # x.batch_size=2, so an admitted run proves the engine vocabulary
    # accepts the attribute (an unknown x.* refuses the create). The
    # zero refusal is the platform check `P1 the engine vocabulary
    # accepts x.batch_size`; the cut itself is fabro's fast-path smoke.
    [probe-52-batch-size succeeded]
    # probe-53 (fabro PR #751): the TypeScript client is regenerated
    # in-run — bun install, bun run generate, bun run typecheck in the
    # client package reproduce the committed client (one named stale
    # file is a visible yellow note, KNOWN_STALE). CROSS-REPO: the run
    # targets the fabro repository (CROSS_TARGETS below); the stage
    # prints a KNOWN-STALE marker the post-check carries into the row.
    [probe-53-client-regen succeeded]
    # probe-54 (fabro PR #752, denkhaus/work#1336): the JS workspace is
    # installed at run start — the run prepare step (bun install
    # --frozen-lockfile, the step the develop workflow declares) ran
    # before the first stage: node_modules is present at stage start.
    # CROSS-REPO, like probe-53.
    [probe-54-js-deps succeeded]
    # probe-55 (denkhaus/work#1760): the run-self read scope on the
    # diff doors — a stage holding fabro_run_diffs reads ITS OWN run's
    # checkpoint diff (the reviewer seat's case; before the change the
    # door answered worker_supervisor_scope_required) and is refused
    # with the supervisor-capability teaching when it names another
    # run. The post-check reads the real pebble ToolCallCompleted
    # events (one granted, one refused) and the observation record.
    [probe-55-run-self-diff succeeded]
    # probe-60 (denkhaus/work#2169): the fire-time grant guards — the
    # claim_pool worklist read rides the grant walk's guard sequence,
    # so a fully-guarded proof pool skips the scheduled fire
    # (worklist_empty, zero runs) and one freed item fires it. The
    # orchestration (scratch automation bench-pool-probe, the lock arm,
    # the unlock arm) rides pool-guard-skip-check inside probe-run; the
    # workflow is both the registration carrier and the automation's
    # fired workflow.
    [probe-60-pool-guard-skip succeeded]
    # probe-61 (denkhaus/work#2172): the mark door enforces the verdict
    # transition table and reads the writer's DECLARATION ([run.grants]
    # verdict_fields, probe-46's pattern). The agent stage creates two
    # pending scratch targets (the probe-04 run-tools pattern); the
    # script stages drive the legs over the channel CLI: the first
    # mark, the SAME-VALUE re-mark refused 409 verdict_settled (the
    # core pin — the pre-#2172 door was last-write-wins), parked takes
    # any verdict, and the grammar legs (verified-on-closable 400, the
    # undeclared field 403, the unknown target 404).
    [probe-61-verdict-transition succeeded]
    # probe-62 (denkhaus/work#2167): the merger's worklist serves the
    # run the writer settled — this workflow declares the merge field,
    # marks a TERMINAL scratch run merge=enabled, and the settled read
    # serves it; the requires-narrowed closable worklist SERVES the
    # PR-less target (work#2167 reversed the work#1485 queue-side PR
    # exclusion — the queue lists) and the merge door refuses it 409
    # merge_no_pull_request (the sole authority — the packet parks).
    # The same-field --requires is pinned as the teaching refusal. The
    # PR-decoration half is fabro-side unit-tested (run_summary_store).
    [probe-62-merger-worklist-fold succeeded]
    # probe-64 (denkhaus/work#2167/#2168, PRs #962/#964): the same-pass
    # release poll — a terminal run's held claim (run ends are
    # claim-blind) gets a closable=refused verdict from this run's
    # writer and the reconciler releases the claim within its declared
    # 30s pass (store-side, dark-forge-safe). The p1 target is filed by
    # g4-target-ensure before the run.
    [probe-64-same-pass-release succeeded]
]

# Cross-repo probes (facets 53/54): the name -> run target the create
# gets via --target. These probes need files that exist only in the
# fabro repository (the client package, the bun workspace lockfile);
# the checkout a stage sees is the run target, so the workflow of THIS
# repository runs against denkhaus/fabro. Their stage scripts are inline
# in the graph (the workspace holds nothing of this repository) and
# their workflows leave [run.run_branch] at its default (push = false) —
# nothing is pushed to the fabro repository.
const CROSS_TARGETS = [
    [name target];
    [probe-53-client-regen 'denkhaus/fabro@denkhaus']
    [probe-54-js-deps 'denkhaus/fabro@denkhaus']
]

# Retire a confirmed expected park (user directive 2026-11-14): a green
# park facet proves the guard parked correctly — the spent probe run
# leaves the board immediately instead of lingering until the next
# round's clean-runs sweep. Red facets keep their run for diagnosis.
# The exit is ARCHIVE, not delete (work#1908): the delete doors refuse a
# park on every call (the run_active blocker; force is the system path's
# flag, never an operator bypass) — and that refusal is by design. The
# archive disposition is the way a park leaves the board column
# (ADR-0057 decision 6: archiving hides a park like any other run). The
# post-archive unarchive keeps the run reachable for diagnosis.
def retire-park [run_id: string]: nothing -> nothing {
    let _ = (http post --headers (auth-header) -t 'application/json' $"((server))/api/v1/runs/($run_id)/archive" '{}')
}

# Kanban hygiene (user directive): the board shows ONLY this bench's runs.
# EVERY drive sweeps at start — the full round, the WORKBENCH_ONLY branch
# and the single `main probe` alike, EXACTLY ONCE per invocation, before
# the first probe: never between probes or arms (probes legitimately
# chain state across their own runs — probe-61/62 read their scratch
# targets in later stages, probe-04 waits on its child, the mini legs
# chain). A targeted drive that skips the sweep accumulates ghost runs
# and submitted scratch targets (the probe-61/64 wave piled both up
# before the sweep-at-start wiring, 2026-12-12).
#
# CONCURRENCY CAVEAT: targeted drives MUST stay serialized — one drive at
# a time. The sweep deletes IN-FLIGHT runs, so a second drive starting
# mid-drive would sweep the first drive's live runs out from under it.
# This session's practice already ran one drive at a time; the contract
# is now written here. (The operator may lift this when the sweep learns
# to spare labeled in-flight runs.)
#
# The lifecycle chain per refused run (the deletion-blocker matrix on
# the current server): force-delete, and for the refusals — a
# non-terminal run is CANCELLED then re-deleted (run_active); every
# other refusal (untriaged observations, publish_without_pr, ...) rides
# the ADR-0057 ARCHIVE disposition — archiving hides the run from the
# board and the debris keeps its blockers on the record. What still
# refuses (the archive door itself declining — a live claim's run) is
# the fail-honest surface: ALARM, exit 1 — the claims are the release
# door's business (work#1774), never the sweep's.
#
# Fail-honest: a door ERROR (5xx, transport) surfaces and fails the
# drive; per-run refusals ride the chain above and what remains fails
# the drive with the ids named.
def board-clean-ids [ids: list<string>]: nothing -> record {
    mut deleted = 0
    mut cancelled = 0
    mut archived = 0
    mut stuck = []
    let body = ({ run_ids: $ids, force: true } | to json -r)
    let deleted_res = (http post --headers (auth-header) -t 'application/json' $"((server))/api/v1/runs/delete" $body)
    let refused = ($deleted_res | get -o results | default [] | where {|r| ($r | get -o ok | default false) == false } | get run_id)
    for rid in $refused {
        let info = (http get --headers (auth-header) $"((server))/api/v1/runs/($rid)" | get -o deletion_blockers | default [])
        let codes = ($info | get code | default [])
        if ('run_active' in $codes) {
            let c = (http post --headers (auth-header) -t 'application/json' $"((server))/api/v1/runs/($rid)/cancel" '{}')
            if ($c | get -o id | default '') != '' {
                $cancelled = ($cancelled + 1)
            } else {
                $stuck = ($stuck | append $rid)
                continue
            }
            let again = (http post --headers (auth-header) -t 'application/json' $"((server))/api/v1/runs/delete" ({run_ids: [$rid], force: true} | to json -r))
            if (($again | get -o results | default [] | first | default {} | get -o ok | default false) == true) {
                $deleted = ($deleted + 1)
            } else {
                $stuck = ($stuck | append $rid)
            }
        } else {
            # Every other delete refusal (untriaged observations,
            # publish_without_pr, ...) rides the ADR-0057 archive
            # disposition: archiving hides the run from the board; the
            # debris keeps its blockers on the record. Only an archive
            # refusal (a live claim's run — the release door's case)
            # stays stuck and surfaces.
            let a = (http post --headers (auth-header) -t 'application/json' $"((server))/api/v1/runs/($rid)/archive" '{}')
            if ($a | get -o id | default '') != '' {
                $archived = ($archived + 1)
            } else {
                $stuck = ($stuck | append $rid)
            }
        }
    }
    {deleted: $deleted, cancelled: $cancelled, archived: $archived, stuck: $stuck}
}

def clean-runs []: nothing -> nothing {
    mut rounds = 0
    mut swept = 0
    mut archived = 0
    mut cancelled = 0
    mut stuck_all = []
    loop {
        if $rounds > 10 {
            print -e "╔══ ALARM: the board sweep hit the 10-batch cap with runs left ══╗"
            print -e "║ the board stays dirty — clear the delete-door backlog before  ║"
            print -e "║ driving; the drive refuses to start into a dirty board."
            exit 1
        }
        $rounds = ($rounds + 1)
        let ids = (http get --headers (auth-header) $"((server))/api/v1/runs?limit=250" | get -o data | default [] | get id)
        if ($ids | is-empty) { break }
        let res = (board-clean-ids $ids)
        $swept = ($swept + ($res | get deleted))
        $archived = ($archived + ($res | get archived))
        $cancelled = ($cancelled + ($res | get cancelled))
        $stuck_all = ($stuck_all | append ($res | get stuck))
        if (($res | get stuck) | is-not-empty) {
            print -e $"╔══ ALARM: the board sweep could not clear ($res | get stuck | length) run\(s\) ══╗"
            print -e $"║ ids: ($res | get stuck | str join ', ' | str substring 0..200)"
            print -e "║ the board stays dirty; the drive refuses to start into it.    ║"
            print -e "║ live claims release through `fabro work release` (work#1774); ║"
            print -e "║ parks archive; everything else is the operator's disposition."
            exit 1
        }
    }
    print $"== workbench: sweep at start — ($swept) run\(s\) swept, ($cancelled) cancelled, ($archived) archived in ($rounds - 1) batch\(es\); the board is clean for this drive's own runs"
}

# Answer every pending HITL question by kind until the run is terminal.
# Question ids carry a fragment-style separator ("yes_no#2") — url-encode
# them or the path silently truncates at the # (404 loop, bench 0927-172546).
# OAuth access tokens live ~10 min: refresh via one CLI call before the
# loop and every 30 polls (external refresher processes are not reliable).
def hitl-answer [run_id: string]: nothing -> bool {
    let _ = (do { ^$FABRO system info --server (server) } | complete)
    mut refreshed = 0
    for _ in 1..300 {
        $refreshed = ($refreshed + 1)
        if ($refreshed // 30) == ($refreshed / 30) {
            let _ = (do { ^$FABRO system info --server (server) } | complete)
        }
        let qs = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)/questions" | get -o data | default [])
        let pending = ($qs | where {|q| (($q | get -o status | default 'pending') == 'pending')})
        if ($pending | is-empty) {
            let st = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)" | get -o lifecycle | get -o status | get -o kind | default '')
            if $st in ['succeeded' 'failed'] { return true }
            sleep 2sec
            continue
        }
        let q = ($pending | first)
        let qid = ($q | get -o id | default '')
        let kind = ($q | get -o question_type | default '')
        if ($qid | is-empty) { return false }
        let keys = ($q | get -o options | default [] | get key | default [])
        let body = if $kind in ['yes_no' 'confirmation'] {
            '{"kind": "yes"}'
        } else if $kind == 'multiple_choice' {
            if ($keys | is-empty) { '{"kind": "selected", "option_key": "Y"}' } else {
                ({ kind: 'selected', option_key: ($keys | first) } | to json -r)
            }
        } else if $kind == 'multi_select' {
            if ($keys | is-empty) { '{"kind": "multi_selected", "option_keys": ["Y"]}' } else {
                ({ kind: 'multi_selected', option_keys: [($keys | first)] } | to json -r)
            }
        } else {
            '{"kind": "text", "text": "workbench auto-answer"}'
        }
        let _ = (try {
            http post --headers (auth-header) -t 'application/json' $"((server))/api/v1/runs/($run_id)/questions/($qid | url encode)/answer" $body
        } catch { null })
        sleep 1sec
    }
    false
}

# The skip reason the scheduler recorded on a scratch automation's
# schedule trigger, polled until the deadline (the declared fire
# condition check of platform-checks and the pool-guard check of
# probe-60 — same harness, one home). A vanished automation (a
# concurrent drive deleted it under us — the shared-stack interference
# class) reads 'automation gone' instead of crashing: the caller's
# cleanup must always be reached.
def idle-skip-reason [deadline: datetime, automation: string]: nothing -> string {
    mut skip_reason = 'no slot within 150s'
    while (date now) < $deadline {
        sleep 10sec
        let after = (pool-get-automation $automation)
        if $after == null {
            $skip_reason = 'automation gone'
            break
        }
        let skip = ($after | get triggers | where type == 'schedule' | first | get -o skip | default null)
        if $skip != null {
            $skip_reason = ($skip | get -o reason | default 'unknown')
            break
        }
    }
    $skip_reason
}

# The automation read that never raises: null when the record is gone
# (the deleted-under-us case), the record otherwise. Every poll in the
# pool-guard check rides this so interference lands as an honest red
# row, never as a mid-flight crash that strands the placed locks.
def pool-get-automation [automation: string]: nothing -> any {
    try { http get --headers (auth-header) $"((server))/api/v1/automations/($automation)" } catch { null }
}

# The automation's durable-run count that never raises: 0 when the
# record (or the page) is gone.
def pool-run-count [automation: string]: nothing -> int {
    let page = (try { http get --headers (auth-header) $"((server))/api/v1/automations/($automation)/runs" } catch { null })
    if $page == null { 0 } else { $page | get -o data | default [] | length }
}

# The scratch automation's delete with the loud refusal (the check's
# cleanup arm): `http delete` inside try/catch — a refusal (an active
# run, a lost If-Match race) must name itself in the drive log, never
# vanish into a discarded `do -i`.
def pool-delete [automation: string, headers: record]: nothing -> nothing {
    let gone = (try {
        http delete --headers $headers $"((server))/api/v1/automations/($automation)"
        'deleted'
    } catch {|err| $"refused: ($err.msg | str substring 0..140)" })
    if $gone != 'deleted' {
        print -e $"== probe-60: cleanup — the scratch automation ($automation) refused the delete — ($gone)"
    }
}

# The fire-time grant guards (denkhaus/work#2169, facet 60): the
# claim_pool worklist read ([[schedule.when_empty]] kind = "claim_pool")
# and the grant walk (work_next) must answer the same question with the
# same guards. The scratch automation bench-pool-probe points at
# probe-60-pool-guard-skip, whose definition declares the proof lane's
# pool on the bench's work project fabro-proof.
#   ARM 1 (the pin): every free proof item carries the operator lock
#   (work#1420 — a USER operation, so the host CLI places it; the run
#   tools never carry it). The pool HOLDS work by count, but the grant
#   walk would refuse every item, so the scheduler must record the skip
#   (reason worklist_empty) and create no run. On the pre-#2169 server
#   the read knew only the claimed set: the guarded pool fired and the
#   lap parked with zero work done (79 such parks on 2026-12-10/11).
#   ARM 2 (the control): ONE guard lifted — a placed lock removed, or
#   (when nothing was lockable) one fresh free item topped up — and the
#   slot FIRES (>= 1 run; the fired run is the probe workflow's marker
#   stage and must land green).
# Cleanup either way: the automation is deleted and every lock THIS
# check placed is lifted again (the claim probes pool on free items).
# A lock found already in place is left alone — the bench never lifts
# a lock it did not place.
def pool-guard-skip-check []: nothing -> record {
    let fabro = ($env.FABRO_BIN? | default ('~/.fabro/bin/fabro' | path expand))
    let project = 'fabro-proof'
    # A FRESH id per drive, carried through CREATE and every poll: the
    # runs store keeps an automation's runs by the id STRING and the
    # delete door does not cascade them, so a reused id inherits its
    # predecessor's run history and the zero-runs pin would count ghosts
    # (the 2026-12-12 false red: the green drive's arm 1 read the
    # red-first drive's three fired runs). The create body once carried
    # a hardcoded id beside stamped polls — the drive then invented an
    # 'automation gone' skip and leaked the real record, which kept
    # firing on the freed pool (the 15-run runaway). Create and polls
    # ride the SAME $automation, everywhere.
    let automation = $"pool-guard-probe-((date now | format date '%m%d-%H%M%S'))"
    # Idempotent: a previous bench may have left a scratch automation
    # behind under the SAME stamp (a rerun within the same second). The
    # LIST never 404s; a direct GET on a missing id would abort.
    let existing = (http get --headers (auth-header) $"((server))/api/v1/automations" | get data | get id)
    if ($automation in $existing) {
        let stale = (http get --headers (auth-header) $"((server))/api/v1/automations/($automation)")
        let stale_headers = ((auth-header) | merge {"If-Match": $"\"($stale.revision)\""})
        let stale_gone = (try {
            http delete --headers $stale_headers $"((server))/api/v1/automations/($automation)"
            'deleted'
        } catch {|err| $"refused: ($err.msg | str substring 0..120)" })
        if $stale_gone != 'deleted' {
            print -e $"== probe-60: the stale scratch automation ($automation) refused the delete — ($stale_gone)"
        }
    }
    # The pool must HOLD work before the locks: an empty pool would skip
    # on the old read too and prove nothing. proof-ensure is the
    # canonical top-up (tracker-agnostic, through the facade).
    proof-ensure
    let listed = (do { ^$fabro work --server (server) list --project $project --lane proof --json --limit 100 } | complete)
    let items = (if $listed.exit_code == 0 {
        $listed.stdout | from json | get -o data | default []
    } else {
        []
    })
    if ($items | is-empty) {
        return {facet: 'probe-60-pool-guard-skip', ok: false, detail: 'arm 1 precondition failed: the proof pool holds no open items after proof-ensure'}
    }
    # ARM 1 — guard every free item. The lock is idempotent, so a stale
    # bench lock from a crashed round re-locks cleanly. A refusal naming
    # a live claim is fine — the claim hold IS one of the guards. Any
    # other refusal is loud.
    mut placed = []
    mut held = 0
    for item in $items {
        let key = ($item | get -o itemKey | default '')
        if ($key | is-empty) { continue }
        let lock = (do { ^$fabro work --server (server) lock --project $project $key --json } | complete)
        if $lock.exit_code == 0 {
            $placed = ($placed | append $key)
        } else if (($lock.stderr + $lock.stdout) | str contains 'holds a live claim') {
            $held = ($held + 1)
        } else {
            # Unknown refusal: lift what this check placed, then red.
            for k in $placed {
                let _ = (do { ^$fabro work --server (server) unlock --project $project $k } | complete)
            }
            let why = (($lock.stderr + $lock.stdout) | str trim | str substring 0..140)
            return {facet: 'probe-60-pool-guard-skip', ok: false, detail: $"arm 1 lock refused on ($key): ($why)"}
        }
    }
    if (($placed | length) + $held) == 0 {
        return {facet: 'probe-60-pool-guard-skip', ok: false, detail: 'arm 1 precondition failed: no lockable proof item and no claim hold — the pool shape is unknown'}
    }
    print $"== probe-60: arm 1 — ($placed | length) lock\(s\) placed, ($held) live-claim hold\(s\), pool fully guarded"
    let _ = (http post --headers (auth-header) -t 'application/json'
        $"((server))/api/v1/automations"
        ({id: $automation, name: $automation, environment_id: 'toolchain',
          work_project: 'fabro-proof',
          target: {kind: 'git', repo: 'denkhaus/fabro-test', branch: 'main'}, workflow: 'probe-60-pool-guard-skip',
          on_overlap: 'skip',
          triggers: [{type: 'schedule', id: 'schedule', enabled: true, expression: '* * * * *'}]} | to json -r))
    let skip_reason = (idle-skip-reason ((date now) + 150sec) $automation)
    let arm1_runs = (pool-run-count $automation)
    let arm1_ok = ($skip_reason == 'worklist_empty') and ($arm1_runs == 0)
    print $"== probe-60: arm 1 — skip reason ($skip_reason), runs created ($arm1_runs)"

    # ARM 2 — the control: lift ONE guard. A placed lock is removed; a
    # live-claim hold cannot be lifted by the bench (the release door
    # belongs to the run end), so nothing lockable means a fresh free
    # item tops the pool up instead — the fire must follow either way.
    mut freed_by = 'lock'
    let first_lock = ($placed | first | default '')
    if ($first_lock | is-empty) {
        let topped = (do { ^$fabro work --server (server) create --project $project --title '[proof] bench claim-release item' --body 'Proof item: a free claim target of the proof lane, maintained by the bench (workbench.nu proof-ensure).' --lane proof --priority 2 --type task --json } | complete)
        if $topped.exit_code != 0 {
            let why = ($topped.stderr | str trim | str substring 0..140)
            let last = (pool-get-automation $automation)
            if $last != null {
                let delete_headers = ((auth-header) | merge {"If-Match": $"\"($last.revision)\""})
                let _ = (pool-delete $automation $delete_headers)
            }
            return {facet: 'probe-60-pool-guard-skip', ok: false, detail: $"arm 2 top-up failed: ($why)"}
        }
        $freed_by = 'top-up'
    } else {
        let _ = (do { ^$fabro work --server (server) unlock --project $project $first_lock } | complete)
    }
    print $"== probe-60: arm 2 — guard lifted by ($freed_by), polling the fire"
    # The fire proof is the run count INCREASING past arm 1's baseline —
    # on the pre-#2169 server arm 1 itself fires, so a bare `> 0` would
    # be trivially true there and prove nothing.
    let arm2_baseline = $arm1_runs
    mut arm2_runs = $arm1_runs
    let fire_deadline = ((date now) + 150sec)
    while (date now) < $fire_deadline {
        sleep 10sec
        $arm2_runs = (pool-run-count $automation)
        if $arm2_runs > $arm2_baseline { break }
    }
    let arm2_ok = ($arm2_runs > $arm2_baseline)
    mut fired_state = 'no run'
    mut fired_green = false
    if $arm2_ok {
        # The fired run is the marker stage: it must land green. Bounded
        # poll — the toolchain cook + checkout are warm on the bench; a
        # park is retired on the way out (the board keeps only this
        # bench's expected runs).
        mut kind = ''
        mut fired_id: any = null
        let green_deadline = ((date now) + 300sec)
        while (date now) < $green_deadline {
            sleep 10sec
            let runs = (try { http get --headers (auth-header) $"((server))/api/v1/automations/($automation)/runs" } catch { null })
            if $runs == null { break }
            let head = ($runs | get -o data | default [] | first | default {} | get -o id | default '')
            if ($head | is-empty) { continue }
            $fired_id = $head
            let run = (try { http get --headers (auth-header) $"((server))/api/v1/runs/($head)" } catch { null })
            if $run == null { continue }
            $kind = ($run | get -o lifecycle | get -o status | get -o kind | default '')
            if $kind in ['succeeded' 'failed' 'blocked' 'human_needed' 'dead'] { break }
        }
        if ($kind == 'blocked') and ($fired_id != null) {
            retire-park ($fired_id | into string)
        }
        # The bench title convention (ADR-0051 vocabulary): the fired
        # control run's board tile carries the expectation prefix. The
        # automation carries no title field, so the patch rides at poll
        # time (the probe-04 child-patch precedent — legal pre or post
        # terminal, the mini's patch fired pre-start).
        let _ = (try {
            http patch --headers (auth-header) -t 'application/json' $"((server))/api/v1/runs/($fired_id | into string)" {title: 'must-succeed: probe-60 control — the freed-lock fire'}
        } catch {|err| null })
        $fired_green = ($kind == 'succeeded')
        $fired_state = $"fired run ($kind)"
    }

    # CLEANUP either way — the automation first (no more scheduled ticks
    # while the locks lift), then every lock this check placed. The
    # arm-2 unlock repeats harmlessly (unlock is idempotent). A refused
    # delete prints loud: a leaked scratch automation keeps firing every
    # minute on the bench stack (the pin id is unique per drive, so a
    # leak never pollutes the NEXT drive's counts — but it is still a
    # leak the operator must see).
    let last = (pool-get-automation $automation)
    if $last != null {
        let delete_headers = ((auth-header) | merge {"If-Match": $"\"($last.revision)\""})
        let _ = (pool-delete $automation $delete_headers)
    }
    for k in $placed {
        let _ = (do { ^$fabro work --server (server) unlock --project $project $k } | complete)
    }
    let ok = $arm1_ok and $arm2_ok and $fired_green
    let detail = $"guarded pool: skip=($skip_reason) runs=($arm1_runs); freed by ($freed_by): runs=($arm2_runs), ($fired_state)"
    {facet: 'probe-60-pool-guard-skip', ok: $ok, detail: $detail}
}

def platform-checks []: nothing -> list<record> {
    mut rows = []
    let health = (http get $"((server))/health")
    $rows = ($rows | append {facet: 'P1 health', ok: ($health.status? == 'ok'), detail: ($health | to json -r)})
    let models = (http get --headers (auth-header) $"((server))/api/v1/models?provider=zai&limit=5" | get -o data | default [])
    let glm = ($models | where id == glm-4.7 | first | default null)
    $rows = ($rows | append {facet: 'P1 zai glm-4.7 configured', ok: ($glm != null and ($glm | get -o configured | default false)), detail: ''})
    let envs = (http get --headers (auth-header) $"((server))/api/v1/environments" | get data | get id)
    $rows = ($rows | append {facet: 'P1 env toolchain', ok: ($envs | any {|e| $e == 'toolchain'}), detail: ($envs | str join ',')})
    # The toolchain env MUST inject git's safe.directory: the sandbox
    # workspace arrives uid-mapped (engine-delivered checkout, fabro-b6c5
    # pass 3) while stage scripts exec as root — without the injection
    # every in-sandbox git refuses the repo (dubious ownership) and the
    # git-evidence probes go red (bench 1024-191510, probe-22; production
    # has carried the trio since the same finding).
    let tcenv = (http get --headers (auth-header) $"((server))/api/v1/environments/toolchain" | get -o env | default {})
    let injected = (($tcenv | get -o GIT_CONFIG_KEY_0 | default '') == 'safe.directory') and (($tcenv | get -o GIT_CONFIG_VALUE_0 | default '') == '*') and (($tcenv | get -o GIT_CONFIG_COUNT | default '') == '1')
    $rows = ($rows | append {facet: 'P1 toolchain env injects git safe.directory', ok: $injected, detail: ($tcenv | to json -r)})
    # The server image vendors nu for host-side hooks (fabro-8e13), and
    # that nu must stay in lockstep with the harness pin: a vendored nu
    # older than the scripts the line authors moves the mx-e606d5
    # parse-break class INTO the shipped artifact. Both halves lagged at
    # 0.115.0 on 2026-11-09 (fabro-test's mise pin and fabro-dev's
    # NU_VERSION), each caught by hand during the deploy window — this
    # row makes the drift mechanical. The stack is local by bench
    # design (non-local FABRO_SERVER is refused), so docker exec is the
    # honest reader of what the image actually carries.
    let container_nu = (do { ^docker exec fabro-lokal nu --version } | complete)
    let harness_nu = (version | get -o version | default '')
    $rows = ($rows | append {
        facet:  'P1 server container nu matches the harness pin'
        ok:     (($container_nu.exit_code == 0) and (($container_nu.stdout | str trim) == $harness_nu))
        detail: $"container=(($container_nu.stdout | str trim)) harness=($harness_nu) exit=(($container_nu.exit_code))"
    })
    let index = (http get $"((server))/" | str contains '<html')
    $rows = ($rows | append {facet: 'P2 SPA index', ok: $index, detail: ''})

    # Run titles take zai's small default, and that model must be the one
    # the fork declares structured output for (glm-4.7). A red row means
    # every run title falls back to the deterministic goal text
    # (fabro-d5b1: the title path was refused, "model zai/glm-5.3 does not
    # support structured output").
    let small = ($models | where small_default == true | first | default null)
    $rows = ($rows | append {
        facet:  'P1 run-title model is the structured small default'
        ok:     (($small | get -o id | default '') == 'glm-4.7')
        detail: ($"small_default=($small | get -o id | default 'none')")
    })

    # A replace that omits on_overlap must not wipe it: the UI's toggle
    # sends exactly that payload and silently cleared the conductor's skip
    # (fabro-2093). The scratch automation is deleted again either way.
    let scratch = (do {
        # Idempotent: a previous bench (or this one after a failure) may have
        # left the scratch automation behind. The LIST never 404s; a direct
        # GET on a missing id would abort the whole workbench.
        let existing = (http get --headers (auth-header) $"((server))/api/v1/automations" | get data | get id)
        if ('bench-on-overlap-probe' in $existing) {
            let stale = (http get --headers (auth-header) $"((server))/api/v1/automations/bench-on-overlap-probe")
            let stale_headers = ((auth-header) | merge {"If-Match": $"\"($stale.revision)\""})
            let _ = (do -i { http delete --headers $stale_headers $"((server))/api/v1/automations/bench-on-overlap-probe" })
        }
        # work_project names the registered bench project (f1a9: create
        # refuses without one). The REPLACE body below omits it on purpose:
        # a replace keeps the stored binding — the f1a9 pin, proven here.
        let created = (http post --headers (auth-header) -t 'application/json'
            $"((server))/api/v1/automations"
            ({id: 'bench-on-overlap-probe', name: 'bench-on-overlap-probe', environment_id: 'toolchain',
              work_project: 'fabro-proof',
              target: {kind: 'git', repo: 'denkhaus/fabro-test', branch: 'main'}, workflow: 'probe-13-runid',
              triggers: [{type: 'api', id: 'manual', enabled: true}]} | to json -r))
        let rev = ($created | get -o revision | default '')
        let body = ({name: $created.name, environment_id: $created.environment_id, target: $created.target,
                     workflow: $created.workflow, triggers: $created.triggers} | to json -r)
        let put_headers = ((auth-header) | merge {"If-Match": $"\"($rev)\""})
        let _ = (http put --headers $put_headers -t 'application/json'
            $"((server))/api/v1/automations/bench-on-overlap-probe" $body)
        let after = (http get --headers (auth-header) $"((server))/api/v1/automations/bench-on-overlap-probe")
        let overlap = ($after | get -o on_overlap | default 'none')
        let delete_headers = ((auth-header) | merge {"If-Match": $"\"($rev)\""})
        let _ = (http delete --headers $delete_headers
            $"((server))/api/v1/automations/bench-on-overlap-probe")
        $overlap
    })
    $rows = ($rows | append {
        facet:  'P1 automation replace keeps on_overlap'
        ok:     ($scratch == 'skip')
        detail: ($"on_overlap after a bare replace: ($scratch)")
    })

    # The cutover's CLI facade (fabro-cc1b): the host scripts leave `.seeds`
    # only after these verbs prove themselves on the bench's own items.
    # A declared fire condition skips an idle slot (ADR-0052,
    # denkhaus/work#1716 step 2). The scratch automation points at
    # probe-47-idle-skip, whose definition declares a worklist that is
    # empty by construction. The scheduler must record the skip on the
    # schedule trigger (reason worklist_empty) and create no run. A run
    # of the scratch automation is the red: the slot fired. The scratch
    # automation is deleted again either way.
    let idle = (do {
        let existing = (http get --headers (auth-header) $"((server))/api/v1/automations" | get data | get id)
        if ('bench-idle-probe' in $existing) {
            let stale = (http get --headers (auth-header) $"((server))/api/v1/automations/bench-idle-probe")
            let stale_headers = ((auth-header) | merge {"If-Match": $"\"($stale.revision)\""})
            let _ = (do -i { http delete --headers $stale_headers $"((server))/api/v1/automations/bench-idle-probe" })
        }
        let _ = (http post --headers (auth-header) -t 'application/json'
            $"((server))/api/v1/automations"
            ({id: 'bench-idle-probe', name: 'bench-idle-probe', environment_id: 'toolchain',
              work_project: 'fabro-proof',
              target: {kind: 'git', repo: 'denkhaus/fabro-test', branch: 'main'}, workflow: 'probe-47-idle-skip',
              on_overlap: 'skip',
              triggers: [{type: 'schedule', id: 'schedule', enabled: true, expression: '* * * * *'}]} | to json -r))
        let skip_reason = (idle-skip-reason ((date now) + 150sec) 'bench-idle-probe')
        let fired = (http get --headers (auth-header) $"((server))/api/v1/automations/bench-idle-probe/runs" | get -o data | default [] | length)
        let last = (http get --headers (auth-header) $"((server))/api/v1/automations/bench-idle-probe")
        let delete_headers = ((auth-header) | merge {"If-Match": $"\"($last.revision)\""})
        let _ = (do -i { http delete --headers $delete_headers $"((server))/api/v1/automations/bench-idle-probe" })
        {skip_reason: $skip_reason, fired: $fired}
    })
    $rows = ($rows | append {
        facet:  'P1 a declared fire condition skips an idle slot'
        ok:     (($idle.skip_reason == 'worklist_empty') and ($idle.fired == 0))
        detail: ($"skip reason: ($idle.skip_reason), runs created by the scratch automation: ($idle.fired)")
    })

    # The engine vocabulary accepts x.batch_size (denkhaus/work#1778,
    # the adjudicator batch) — see batch-size-check.
    $rows = ($rows | append (batch-size-check))

    # The shrunk adjudicator shape admits (denkhaus/work#2171): the
    # graph is a FABRO-repo asset, so the check is a HOST-TREE pin (the
    # lane-pin precedent) with the admission inside the server
    # container — the engine's own binary, the one that admits every
    # run. See adjudicator-shape-check.
    $rows = ($rows | append (adjudicator-shape-check))

    # The run re-lane door (denkhaus/work#2154 Part E) — see relane-check.
    $rows = ($rows | append (relane-check))

    $rows = ($rows | append (work-cli-checks))
    $rows = ($rows | append (lane-pin-checks))
    $rows
}

# The lane pins (facets 56 and 57): two fabro lane contracts live in PURE
# nu functions of the fabro repository, which no run sandbox holds (a
# probe run checks out THIS repository). scripts/lane-pins.nu drives the
# real functions on the bench host against the fabro SIBLING checkout
# (../fabro — the one `just up` builds image + CLI from) with the bench's
# own fixtures. This is a HOST-TREE pin: it proves the checkout the
# window deploys from, not the deployed server; the remainders are named
# in the FACETS rows. The script path is parse-time constant like the
# repo sibling it resolves internally.
def lane-pin-checks []: nothing -> list<record> {
    const PINS = (path self | path dirname | path join 'lane-pins.nu')
    mut rows = []
    for facet in ['inherited-red' 'stat-map-brief'] {
        let run = (do { ^nu $PINS $facet } | complete)
        $rows = ($rows | append {
            facet:  $"lane pin: ($facet)"
            ok:     ($run.exit_code == 0)
            detail: ($"exit=($run.exit_code)" + (if $run.exit_code == 0 { '' } else { ' ' + (($run.stdout + $run.stderr) | lines | last | default '' | str substring 0..200) }))
        })
    }
    $rows
}

# The CLI facade over work items (cutover stage 1b, fabro-cc1b). This is the
# first half of the full-chain probe the stage-6 retirement of the seeds
# binary needs: the host scripts (friction-score, salvage-sweep, push-gate,
# close-claim-check) stop reading `.seeds` and start calling these verbs, so
# the verbs run here against the bench's own server first.
#
# The items are the bench's own (`cli-test` label, project fabro-proof), are
# created in this run and closed in this run, so the loop's queue never sees
# them. Bodies travel through stdin on purpose: a real item body must never
# be spelled onto a shell command line.
# The engine vocabulary accepts x.batch_size (denkhaus/work#1778, the
# adjudicator batch): the attribute the adjudicate node declares must be
# a KNOWN x.* name (an unknown one refuses the create, fabro-70af) and a
# zero value must be refused. Validated through the bench SERVER's own
# binary — the engine that admits every run — not the host CLI (docker
# exec is the honest reader of what the image carries, the
# nu-version row's precedent; the stack is local by bench design). The
# two graphs travel on stdin: no file of this repository has to exist
# inside the container. The create half of the facet is
# probe-52-batch-size; the cut itself is fabro's fast-path smoke.
def batch-size-check []: nothing -> record {
    const ADMITTED = 'digraph Admitted { graph [goal="g", default_max_retries=0, stall_timeout="5m"] start [shape=Mdiamond] exit [shape=Msquare] n [shape=parallelogram, script="true", timeout="30s", max_retries=0, x.batch_size=2] start -> n n -> exit [label="Done"] }'
    const ZERO = 'digraph Zero { graph [goal="g", default_max_retries=0, stall_timeout="5m"] start [shape=Mdiamond] exit [shape=Msquare] n [shape=parallelogram, script="true", timeout="30s", max_retries=0, x.batch_size=0] start -> n n -> exit [label="Done"] }'
    const IN_SERVER = 'cat > /tmp/bench-batch-size.fabro && fabro validate /tmp/bench-batch-size.fabro; rc=$?; rm -f /tmp/bench-batch-size.fabro; exit $rc'
    let admitted = (do { $ADMITTED | ^docker exec -i fabro-lokal sh -c $IN_SERVER } | complete)
    let zero = (do { $ZERO | ^docker exec -i fabro-lokal sh -c $IN_SERVER } | complete)
    let zero_named = ($zero.stderr | str contains 'batch_size_positive')
    {
        facet:  'P1 the engine vocabulary accepts x.batch_size'
        ok:     (($admitted.exit_code == 0) and ($zero.exit_code != 0) and $zero_named)
        detail: $"admitted graph rc=(($admitted.exit_code)); zero graph rc=(($zero.exit_code)), refusal names batch_size_positive=($zero_named)"
    }
}

# The shrunk adjudicator shape admits (denkhaus/work#2171): the
# adjudicator graph is a FABRO-repo asset no run sandbox holds, so the
# check is a HOST-TREE pin (the lane-pin precedent — it proves the
# checkout the window deploys from) with the ADMISSION inside the
# server container: the engine's own `fabro validate` (batch-size
# precedent — docker exec is the honest reader of what the deployed
# binary admits), full admission incl. the @-file prompts and scripts.
# The shape markers pin work#2171's shrink against graph-attribute
# drift: the dispose stage (work#2176), the settle stage (work#1906)
# and the fast path's batch of 25.
def adjudicator-shape-check []: nothing -> record {
    let src = '../fabro/.fabro/workflows/adjudicator'
    if not ($src | path exists) {
        return {facet: 'P1 the shrunk adjudicator graph admits', ok: false, detail: 'the fabro sibling checkout is missing — the host-tree pin has no tree to pin'}
    }
    let graph = (open $"($src)/workflow.fabro" | str join "\n")
    let has_settle = ($graph | str contains 'Settle: sweep the stale parks')
    let has_dispose = ($graph | str contains 'Dispose: validate the proposal')
    let has_batch = ($graph | str contains 'x.batch_size=25')
    # The env build references ../../Dockerfile.toolchain — ONE level
    # above the workflows dir (.fabro/Dockerfile.toolchain in the fabro
    # tree) — so the package travels from the fabro root, mirroring the
    # layout. The ADMISSION validates the GRAPH FILE (the bench's own
    # validator's shape): the TOML-path package collector roots at the
    # workflow dir and refuses the parent-relative dockerfile, while
    # the RUN admission resolves env dockerfiles against the whole
    # checkout (ADR-0042) — the asymmetry is this comment, not a defect
    # to drive around. The COLLECTOR roots the package at the GIT
    # worktree (git2 discover, worktree_root): the container mirrors
    # that too — `git init /tmp/adj` makes the discovered root /tmp/adj
    # and the dockerfile lands inside. The graph admission is the drift
    # pin: nodes, attributes, x.batch_size.
    let extract = 'mkdir -p /tmp/adj && rm -rf /tmp/adj/.fabro /tmp/adj/.git && tar -xf - -C /tmp/adj && git init -q /tmp/adj'
    let unpack = (do { ^tar -C ../fabro -cf - .fabro/workflows/adjudicator .fabro/Dockerfile.toolchain | ^docker exec -i fabro-lokal sh -c $extract } | complete)
    if $unpack.exit_code != 0 {
        return {facet: 'P1 the shrunk adjudicator graph admits', ok: false, detail: $"the graph tarball did not unpack into the container: ($unpack.stderr | str trim | str substring 0..160)"}
    }
    let v = (do { ^docker exec fabro-lokal fabro validate /tmp/adj/.fabro/workflows/adjudicator/workflow.fabro } | complete)
    let ok = ($v.exit_code == 0) and $has_settle and $has_dispose and $has_batch
    let why = (if $ok { '' } else { ' — ' + (($v.stderr | str trim) | str substring 0..200) })
    {
        facet:  'P1 the shrunk adjudicator graph admits'
        ok:     $ok
        detail: $"validate rc=($v.exit_code) in-container; markers settle=($has_settle) dispose=($has_dispose) batch25=($has_batch)($why)"
    }
}

# The run re-lane door (denkhaus/work#2154 Part E, fabro PR #959): a
# USER-AND-WORKER door — the narrow run exception to the lane-move
# posture (work#1065) — so the bench drives it as a USER over the
# facade HTTP (the work-cli-checks precedent's host half; the door has
# no CLI verb yet, and the facade here is the server API, never a
# tracker-native CLI). Arms: (a) a misrouted specimen (lane label on)
# re-lanes to the FIXED placement — every lane label off, the `ops`
# topic label on — and the mandatory evidence sentence lands as the
# provenance-marked audit comment on the item's comment channel; (b)
# the operator LOCK WINS: a locked item answers 409 (`item_locked`)
# before any tracker call; (c) the placement is fixed, so a second
# relane on the already-ops item is the door's IDEMPOTENT answer — 200
# with its own audit line (pinned as the real answer, not an
# assumption). The specimen is closed again either way (bench hygiene).
def relane-check []: nothing -> record {
    let project = 'fabro-proof'
    let tag = (date now | format date '%m%d-%H%M%S')
    let fabro = ($env.FABRO_BIN? | default ('~/.fabro/bin/fabro' | path expand))
    let red = {|why: string| {facet: 'P4 work relane: the fixed placement, the lock wins, the idempotent re-answer', ok: false, detail: $why} }
    # The misrouted specimen: filed INTO the proof lane, so the door
    # has a lane label to remove.
    let created = ($"Relane specimen ($tag): filed into the proof lane so the re-lane door has a misroute to fix." | ^$fabro work --server (server) create --project $project --title $"probe-63 relane specimen ($tag)" --body-file - --lane proof --label cli-test --label $"bench=($tag)" --priority 2 --type task --json | complete)
    if $created.exit_code != 0 {
        return (do $red $"the specimen create failed: ($created.stderr | str trim | str substring 0..160)")
    }
    let key = ($created.stdout | from json | get -o itemKey | default '')
    if ($key | is-empty) {
        return (do $red 'the specimen create lost its item key')
    }
    # (a) the relane to the fixed placement
    let evidence = $"bench probe ($tag): the item was filed into the proof lane while its fix lives outside the repository — an unambiguous misroute for the door to fix."
    let r1 = (http post --headers (auth-header) -t 'application/json' $"((server))/api/v1/projects/($project)/work-items/relane" ({itemKey: $key, evidence: $evidence} | to json -r))
    let labels = ($r1 | get -o labels | default [])
    let lane_off = (($labels | where {|l| ($l | str starts-with 'lane:') } | length) == 0)
    let ops_on = ('ops' in $labels)
    let comments = (do { ^$fabro work --server (server) comments --project $project $key --json } | complete)
    let audit = (try { $comments.stdout | from json | get -o comments | default [] } catch { [] })
    let audit_ok = ($audit | any {|cm|
        let body = ($cm | get -o body | default '')
        ($body | str contains 'Re-laned to the operator queue') and ($body | str contains 'via fabro user')
    })
    let arm_a = ($r1 != null) and $lane_off and $ops_on and $audit_ok
    # (b) the lock wins: 409 item_locked BEFORE any tracker call
    let _ = (do { ^$fabro work --server (server) lock --project $project $key --json } | complete)
    let r2 = (try {
        http post --headers (auth-header) -t 'application/json' $"((server))/api/v1/projects/($project)/work-items/relane" ({itemKey: $key, evidence: $evidence} | to json -r)
        'ACCEPTED'
    } catch {|err| $"REFUSED ($err.msg)" })
    let lock_wins = ($r2 != 'ACCEPTED') and (($r2 | str contains '409') or ($r2 | str contains 'operator lock'))
    # the lock lifts again — the door's answer is the pin, not a stranded lock
    let _ = (do { ^$fabro work --server (server) unlock --project $project $key } | complete)
    # (c) the placement is fixed: the second relane on the already-ops
    # item — the real answer pinned (200, the audit line again)
    let r3 = (http post --headers (auth-header) -t 'application/json' $"((server))/api/v1/projects/($project)/work-items/relane" ({itemKey: $key, evidence: $evidence} | to json -r))
    let labels3 = ($r3 | get -o labels | default [])
    let still_fixed = ((($labels3 | where {|l| ($l | str starts-with 'lane:') } | length) == 0) and ('ops' in $labels3))
    let comments3 = (do { ^$fabro work --server (server) comments --project $project $key --json } | complete)
    let audit3 = (try { $comments3.stdout | from json | get -o comments | default [] } catch { [] })
    let audit_count = ($audit3 | where {|cm| (($cm | get -o body | default '') | str contains 'Re-laned to the operator queue') } | length)
    let idempotent = ($r3 != null) and $still_fixed and ($audit_count >= 2)
    # bench hygiene: the specimen closes again (the item did its job)
    let _ = (do { ^$fabro work --server (server) close --project $project $key --reason 'bench hygiene: the relane specimen closes after the drive' } | complete)
    let ok = $arm_a and $lock_wins and $idempotent
    {
        facet:  'P4 work relane: the fixed placement, the lock wins, the idempotent re-answer'
        ok:     $ok
        detail: $"($key): placement lane-off+ops=($arm_a) | locked relane 409=($lock_wins) | second relane idempotent, audit lines=($audit_count)=($idempotent)"
    }
}

def work-cli-checks []: nothing -> list<record> {
    mut rows = []
    # A facet that exercises a NEW verb resolves FABRO_BIN first (run-mini
    # precedent): the bench's installed binary lags the tree, so a stale
    # binary reports itself instead of blaming the server.
    let fabro = ($env.FABRO_BIN? | default ('~/.fabro/bin/fabro' | path expand))
    let project = 'fabro-proof'
    let tag = (date now | format date '%m%d-%H%M%S')
    let title = $"work-cli probe ($tag)"
    let body = $"work-cli probe body ($tag)\nsecond line of the same body"
    let reason = 'work-cli probe: closed by the bench in the same run'

    let created = ($body | ^$fabro work --server (server) create --project $project --title $title --body-file - --label cli-test --label $"bench=($tag)" --priority 2 --type task --json | complete)
    let key = (if $created.exit_code == 0 {
        $created.stdout | from json | get -o itemKey | default ''
    } else {
        ''
    })
    # Without an item no later verb can say anything true, so every row
    # carries the create failure instead of a second, derived complaint.
    let why = (if ($key | is-empty) {
        $"create failed: exit ($created.exit_code) — ($created.stderr | str trim | str substring 0..200)"
    } else {
        ''
    })
    print $"== workbench: work CLI probe ($key)"

    # Read path first, while the item is still open: `work list` must contain
    # what `work create` filed. GitHub's label-filtered list converges a few
    # seconds after a write (the label index, not our server — measured on
    # denkhaus/work#10..#12), so poll briefly: the row asserts the durable
    # property, not the index's mood.
    mut list_ok = false
    mut list_detail = $why
    if ($why | is-empty) {
        mut attempts = 0
        loop {
            $attempts = ($attempts + 1)
            let listed = (do { ^$fabro work --server (server) list --project $project --json } | complete)
            # work#1476's cursor-paged shape: the list answers a
            # `{data: [...], total: int}` record now, not a bare array.
            let items = (try {
                let parsed = ($listed.stdout | from json)
                if ($parsed | describe | str starts-with 'record') {
                    $parsed | get -o data | default []
                } else {
                    $parsed
                }
            } catch { [] })
            if ($listed.exit_code == 0) and (($items | where itemKey == $key | length) > 0) {
                $list_ok = true
                $list_detail = $"($key) in the open list after ($attempts) reads"
                break
            }
            if $attempts >= 6 {
                $list_detail = $"list exit ($listed.exit_code): ($listed.stderr | str trim | str substring 0..160)"
                break
            }
            sleep 2sec
        }
    }
    $rows = ($rows | append {facet: 'P4 work CLI list', ok: $list_ok, detail: $list_detail})

    # The selector path: a BARE NUMBER has to compose against the project's
    # tracker repo, which no unit test can prove end to end. `show` prints the
    # head table and the body verbatim, so the tag must survive both — and it
    # only ever travelled as stdin.
    mut roundtrip_ok = false
    mut roundtrip_detail = $why
    if ($why | is-empty) {
        let number = ($key | split row '#' | last)
        let shown = (do { ^$fabro work --server (server) show --project $project $number } | complete)
        let body_seen = ($shown.exit_code == 0) and ($shown.stdout | str contains $tag)
        let closed = (do { ^$fabro work --server (server) close --project $project $key --reason $reason } | complete)
        let close_ok = ($closed.exit_code == 0) and ($closed.stderr | str contains 'Closed')
        $roundtrip_ok = $body_seen and $close_ok
        $roundtrip_detail = $"($key): show-by-number=($shown.exit_code) body=($body_seen) close=($closed.exit_code)"
    }
    $rows = ($rows | append {
        facet:  'P4 work CLI create -> show -> close roundtrip'
        ok:     $roundtrip_ok
        detail: $roundtrip_detail
    })

    # A live queue is normal mid-loop (the loop lane holds claims), so the row
    # asserts the verb, not an empty ledger: either the claims table or the
    # explicit empty message.
    let claims = (do { ^$fabro work --server (server) claims --project $project } | complete)
    let claims_ok = ($claims.exit_code == 0) and ((($claims.stdout | str contains 'CLAIM') or ($claims.stderr | str contains 'No live claims')))
    mut claims_detail = ($claims.stderr | str trim | str substring 0..160)
    if $claims_ok {
        if ($claims.stderr | str contains 'No live claims') {
            $claims_detail = 'empty ledger'
        } else {
            $claims_detail = $"live claims read: ($claims.stdout | lines | skip 1 | length)"
        }
    }
    $rows = ($rows | append {facet: 'P4 work CLI claims', ok: $claims_ok, detail: $claims_detail})

    # Two doors on ONE second item (it stays unclaimed until the force
    # close). Both resolve FABRO_BIN like the rows above: a binary that
    # predates the verb or the refusal reports itself.
    let parts_body = "work-cli task-list probe\n\n- [ ] part one stays open\n- [x] part two is done"
    let parts = ($parts_body | ^$fabro work --server (server) create --project $project --title $"work-cli task-list probe ($tag)" --body-file - --label cli-test --label $"bench=($tag)" --priority 2 --type task --json | complete)
    let parts_key = (if $parts.exit_code == 0 { $parts.stdout | from json | get -o itemKey | default '' } else { '' })
    let parts_why = (if ($parts_key | is-empty) {
        $"create failed: exit ($parts.exit_code) — ($parts.stderr | str trim | str substring 0..200)"
    } else { '' })

    # `fabro work release` (denkhaus/work#1774): the operator door that
    # frees a claim. An item without a live claim must be REFUSED with the
    # teaching that names the ledger — never a silent success. The
    # positive half (a granted claim releases) is the run-end door's,
    # driven by probe-23.
    mut release_ok = false
    mut release_detail = $parts_why
    if ($parts_why | is-empty) {
        let released = (do { ^$fabro work --server (server) release --project $project $parts_key --reason 'bench: release on an unclaimed item' } | complete)
        let out = ($released.stderr + $released.stdout)
        $release_ok = ($released.exit_code != 0) and ($out | str contains 'no live claim')
        $release_detail = $"($parts_key): exit=($released.exit_code) teaching=($out | str contains 'no live claim') — ($out | str trim | str substring 0..140)"
    }
    $rows = ($rows | append {facet: 'P4 work CLI release refuses an unclaimed item', ok: $release_ok, detail: $release_detail})

    # The close door does NOT read item text (denkhaus/work#1776, operator
    # decision 2026-11-29): no heading or checkbox infers whether work was
    # done; the door closes on the operator or agent verdict alone. A body
    # with an UNCHECKED checkbox therefore closes without force, and the
    # answer carries no `uncheckedParts`. This row exists because a facet
    # for the retired checkbox gate was drafted the same evening — a bench
    # proves its probes, so the probe must state the live contract.
    mut parts_ok = false
    mut parts_detail = $parts_why
    if ($parts_why | is-empty) {
        let closed = (do { ^$fabro work --server (server) close --project $project $parts_key --json --reason 'bench: a checkbox body closes on the verdict alone' } | complete)
        let out = ($closed.stderr + $closed.stdout)
        let no_override_field = not ($out | str contains 'uncheckedParts')
        let no_task_refusal = not ($out | str contains 'close_task_parts_open')
        $parts_ok = ($closed.exit_code == 0) and $no_override_field and $no_task_refusal
        $parts_detail = $"($parts_key): exit=($closed.exit_code) uncheckedParts-absent=($no_override_field) task-refusal-absent=($no_task_refusal) — ($out | str trim | str substring 0..140)"
    }
    $rows = ($rows | append {facet: 'P4 work CLI close: an unchecked checkbox body closes without force (no text read, work#1776)', ok: $parts_ok, detail: $parts_detail})
    $rows
}

# A run PR auto-merging MID-BENCH moves origin/main; the next cwd-based
# create then refuses (target derivation demands local HEAD == origin tip —
# running a stale ancestor silently would probe old code). Resync before
# every create; a dirty tree is left alone so the refusal stays loud.
def ensure-sync []: nothing -> nothing {
    let f = (do { git fetch --prune origin --quiet } | complete)
    if $f.exit_code != 0 { return }
    let local = (do { git rev-parse HEAD } | complete | get stdout | str trim)
    let remote = (do { git rev-parse origin/main } | complete | get stdout | str trim)
    let dirty = (do { git status --porcelain } | complete | get stdout | str trim)
    if ($local != $remote) and ($dirty | is-empty) {
        let _ = (do { git checkout main --quiet; git reset --hard origin/main --quiet } | complete)
        print $"== workbench: resynced to moved origin/main"
    }
}

# The innermost pebble stream event of a run-stream row: the record at
# item.record.body.ev.custom.event.event, carrying ONE variant key
# (UserInput, Warning, ToolCallCompleted, ...). Rows of other custom
# kinds carry a STRING there — callers MUST guard with
# `describe | str starts-with "record"` before variant access. A string
# cell-path argument (`get -o "a.b.c") does NOT split on dots — it looks
# up one literal column name — so the path stays bare here.
def pebble-event [e: record]: nothing -> any {
    # Stepwise access: rows of other custom kinds carry a STRING at the
    # tail — a bare cell path would crash on it (workbench round 4,
    # probe-24's tool-error-wrap emitted the string variant). The
    # callers' `describe | str starts-with "record"` guard handles the
    # returned string.
    let ev = ($e | get -o item.record.body.ev.custom.event?)
    if ($ev | describe | str starts-with 'record') {
        $ev | get -o event?
    } else {
        $ev
    }
}

def probe-run [name: string, expect: string, bench_id: string]: nothing -> record {
    let t0 = (date now)
    ensure-sync
    # probe-60's facet is an automation orchestration, not a single run:
    # the check returns its row before any run-create (the hitl-answer
    # precedent — per-probe arms ride probe-run).
    if $name == 'probe-60-pool-guard-skip' {
        return (pool-guard-skip-check)
    }
    if $name starts-with 'probe-23' or $name starts-with 'probe-24' or $name starts-with 'probe-39' {
        proof-ensure
    }
    if $name starts-with 'probe-25' {
        probe25-target-ensure
    }
    if $name starts-with 'probe-64' {
        g4-target-ensure $bench_id
    }
    # probe scripts execute nu in the sandbox — test-local (buildpack-deps)
    # ships no nushell; the toolchain env has nu via mise shims.
    # probe-43 fires its OWN declared environment (work#1284, sprint 86):
    # an id carries a catalog image XOR a declared build — the bench's
    # "toolchain" id carries the registered cook image, probe-43's
    # dockerfile declaration lives under probe43-build.
    let env_id = (if $name == 'probe-43-env-build' { 'probe43-build' } else { 'toolchain' })
    # expect rides as a LABEL: a failed run in the list must be recognizable
    # as red-by-design from the outside (bench probes 06/09/15 fail on purpose)
    # The title derives FROM THE TABLE and is born right (ADR-0051,
    # user directive 2026-11-22: create --title; the board shows the
    # expectation from the first render — no post-create patch window).
    let title = (if $expect == 'succeeded' { $"must-succeed: ($name)" } else if $expect == 'parked' { $"must-park: ($name)" } else if $expect == 'human_needed' { $"must-need-human: ($name)" } else { $"must-fail: ($name)" })
    # A cross-repo probe names its run target (CROSS_TARGETS); every
    # other probe targets this repository's checkout, as before.
    let target_args = ($CROSS_TARGETS | where name == $name | get -o target | default [] | each {|t| ['--target' $t] } | flatten)
    let created = (run-create ([
        'create' $name
        '--title' $title
        '--label' $"bench=($bench_id)"
        '--label' $"expect=($expect)"
        '--environment' $env_id
        '--json' '--server' (server)
    ] | append $target_args) --what $"probe ($name)")
    if $created.exit_code != 0 {
        let msg = ($created.stderr | str trim)
        # expect 'refused': admission must REJECT the graph and say why
        # (fabro-70af: unknown x.* -> fork.x_attribute_known).
        if $expect == 'refused' {
            let named = ($msg | str contains 'x_attribute_known') or ($msg | str contains 'unknown attribute')
            return {facet: $name, ok: $named, detail: ($msg | str substring 0..140)}
        }
        # stderr starts with the benign project.toml warning — the real
        # refusal follows; show the TAIL
        return {facet: $name, ok: false, detail: ($msg | str substring (-160)..)}
    }
    if $expect == 'refused' {
        return {facet: $name, ok: false, detail: 'expected an admission refusal, but create succeeded'}
    }
    let run_id = $created.run_id
    # The run TITLE carries the expectation (user directive 2026-10-31):
    # a must-fail probe's red run and a must-succeed probe's green run are
    # distinguishable on the board at a glance — the expect LABEL stays,
    # but titles are what the board shows. Admission-refused probes have
    # no run to title.
    if ($run_id | is-empty) { return {facet: $name, ok: false, detail: 'no run_id'} }
    let started = (run-start $run_id)
    if $started.exit_code != 0 {
        return {facet: $name, ok: false, detail: ($started.stderr | str trim | str substring 0..140)}
    }

    if $name == 'probe-08-interview' {
        let answered = (hitl-answer $run_id)
        if not $answered { return {facet: $name, ok: false, detail: 'hitl questions not fully answered'} }
    }

    # work#1908: a parked expectation polls the PARK shape — the park is
    # non-terminal, `fabro wait` would poll forever. Any other
    # expectation waits for the terminal verdict as before.
    let waited = (if $expect == 'parked' { run-wait-park $run_id } else { run-wait $run_id })
    if $waited.exit_code == 124 {
        # The hard per-run deadline fired (the 2026-11-22 hang
        # directive, user: a run over budget aborts the whole suite).
        print -e $"workbench: SUITE ABORT — run ($run_id) exceeded the 30-minute wait budget; a hung run fails the bench loudly, never freezes the gate"
        exit 1
    }
    # work#1908: the park facets judge on the poll record, not the
    # terminal json — the park has no terminal verdict, and the shapes it
    # must NOT take (failed/deadlock, workflow_error, succeeded, or the
    # legacy terminal human_needed of pre-flip servers) all land as
    # `parked: false` with the observed kind in the detail.
    if $expect == 'parked' {
        if $waited.exit_code == 0 and $waited.parked {
            retire-park $run_id
            return {facet: $name, ok: true, detail: $"park shape blocked-parked | kind=($waited.kind) reason=($waited.reason)"}
        }
        return {facet: $name, ok: false, detail: $"expected the blocked-parked park, got kind=($waited.kind) reason=($waited.reason)"}
    }
    let info = (try { $waited.stdout | from json } catch { null })
    if $info == null { return {facet: $name, ok: false, detail: 'no terminal json'} }
    let status = ($info | get -o status | default '?')
    let secs = ((((date now) - $t0) | into int) / 1_000_000_000)

    let ok = if $expect == 'succeeded' { $status == 'succeeded' } else if $expect == 'human_needed' { $status == 'human_needed' } else { $status == 'failed' }
    let detail = if $ok { $"($status) in ($secs)s" } else { $"expected ($expect), got ($status)" }

    # The teardown hooks (probe-61/62/64): the probe's own scratch
    # targets (the writer run's children) leave the board at once; the
    # g4 fixture item closes so the next drive's p1 grant stays
    # deterministic. Residue that must stay for evidence is documented
    # on the FACETS row instead (the probe-61 hygiene note precedent).
    if $name in ['probe-61-verdict-transition' 'probe-62-merger-worklist-fold' 'probe-64-same-pass-release'] {
        let td = (sweep-probe-children $run_id)
        let extra = (if $name == 'probe-64-same-pass-release' { g4-close-fixtures $bench_id } else { '' })
        return {facet: $name, ok: $ok, detail: $"($detail) | teardown: ($td) ($extra)"}
    }

    if $ok and $name == 'probe-04-runtools' {
        let children = (http get --headers (auth-header) $"((server))/api/v1/runs?limit=50" | get data | where {|r| (($r | get -o parent_id | default '') == $run_id)})
        let child_ok = ($children | length) > 0
        # The board's expectation vocabulary (operator rule 2026-11-21):
        # a spawned child of the run-tools probe is expected to succeed,
        # so its tile carries the must-succeed prefix — same contract as
        # the mini loop's title (workbench.nu's mini title patch). The
        # title patch is legal on terminal runs (probed live).
        for child in $children {
            let child_id = ($child | get id)
            http patch --headers (auth-header) -t 'application/json' $"((server))/api/v1/runs/($child_id)" {title: $"must-succeed: ($child | get -o title | default 'Probe04Child child run')"}
        }
        return {facet: $name, ok: $child_ok, detail: ($detail + $" | children=($children | length)") }
    }
    if $ok and $name == 'probe-07-artifacts' {
        let evs = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)/events?limit=1000" | get -o data | default [])
        let collected = ($evs | where {|e| (($e | get -o item.record.kind | default '') == 'artifact.collected')} | length)
        return {facet: $name, ok: ($collected > 0), detail: ($detail + $" | artifact.collected=($collected)") }
    }
    if $ok and $name == 'probe-33-observation-contract' {
        # The stage must fail FOR THE CONTRACT (ADR-0038): a failure of
        # another cause (a sandbox, a model error) must not pass as the
        # presence rule. The engine's message names the missing call.
        let evs = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)/events?limit=2000" | get -o data | default [])
        let raw = ($evs | to json -r)
        let named = ($raw | str contains 'but never called fabro_observation_record')
        return {facet: $name, ok: $named, detail: ($detail + $" | contract error named=($named)")}
    }
    if $ok and $name == 'probe-53-client-regen' {
        # The stage's verdict rides its own lines: the three commands
        # exited 0 (the run is green), and the comparison says whether
        # the generator reproduced the committed client byte for byte or
        # met the ONE named stale file (FACETS row 53, KNOWN_STALE in
        # the graph). A green run that names neither is a stage that
        # printed nothing of the kind — never a silent pass.
        let evs = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)/events?limit=2000" | get -o data | default [])
        let raw = ($evs | to json -r)
        let clean = ($raw | str contains 'probe-53: ok — the generator reproduces the committed client')
        let stale = ($raw | str contains 'KNOWN-STALE')
        return {facet: $name, ok: ($clean or $stale), detail: ($detail + $" | client clean=($clean) known_stale=($stale)")}
    }
    if $ok and $name == 'probe-44-guard-stop' {
        # work#1277: the guard's red must STOP the run — the run ends
        # failed (the expect facet above) AND the downstream stage never
        # started. Under the pre-fix `route` policy the red guard took
        # its unconditional edge and the downstream stage ran (the
        # sprint-85 develop misfire); the stage table is the proof
        # surface: a downstream row means the misroute is back.
        let state = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)/state")
        let keys = ($state | get -o stages | default {} | columns)
        let guard_ran = ($keys | any {|k| $k | str starts-with 'guard'})
        let downstream_ran = ($keys | any {|k| $k | str starts-with 'downstream'})
        let ok44 = ($guard_ran and (not $downstream_ran))
        return {facet: $name, ok: $ok44, detail: ($detail + $" | guard=($guard_ran) downstream=($downstream_ran)") }
    }
    if $ok and $name == 'probe-32-observation-record' {
        # ADR-0038 stage 1: the tool call, the platform record, AND the
        # live fold must all hold — the pebble ToolCallCompleted for
        # fabro_observation_record, the observation.recorded record with
        # the exact category and text on the stream, and the projection
        # folding the entry onto the recorder stage's observations.
        let evs = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)/events?limit=2000" | get -o data | default [])
        let raw = ($evs | to json -r)
        let called = ($raw | str contains '"tool_name":"fabro_observation_record"')
        let records = ($evs | where {|e| (($e | get -o item.record.kind | default '') == 'observation.recorded')})
        let record_ok = ($records | length) > 0
        let entry = ($records | first | get -o item.record | default {})
        let payload_ok = (($entry | get -o category | default '') == 'note') and (($entry | get -o text | default '') == 'probe-32 recorded an observation')
        let state = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)/state")
        let stages = ($state | get -o stages | default {})
        let stage_key = ($stages | columns | where {|k| $k | str starts-with 'recorder'} | first)
        let stage = ($stages | get -o $stage_key | default {})
        let folded = ($stage | get -o observations | default [])
        let fold_ok = (($folded | length) == 1) and (($folded | first | get -o category | default '') == 'note') and (($folded | first | get -o text | default '') == 'probe-32 recorded an observation')
        let ok32 = ($called and $record_ok and $payload_ok and $fold_ok)
        return {facet: $name, ok: $ok32, detail: ($detail + $" | tool_call=($called) records=(($records | length)) payload=($payload_ok) fold=($fold_ok)") }
    }
    if $ok and $name == 'probe-33-observation-contract' {
        # ADR-0038 stage 1: the violation's failure must TEACH — the run
        # went red (the expect facet), and the events carry the presence
        # contract's reason: the tool name and the explicit empty entry.
        let evs = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)/events?limit=2000" | get -o data | default [])
        let raw = ($evs | to json -r)
        let names_tool = ($raw | str contains 'fabro_observation_record')
        let teaches_empty = ($raw | str contains 'nothing durable to record')
        let bad_output = ($raw | str contains 'bad_output')
        let ok33 = ($names_tool and $teaches_empty and $bad_output)
        return {facet: $name, ok: $ok33, detail: ($detail + $" | names_tool=($names_tool) empty_entry=($teaches_empty) class=($bad_output)") }
    }
    if $ok and $name == 'probe-34-close-gate' {
        # ADR-0038 stage 3: the whole chain in one facet — the run's own
        # observation (the (run, seq) identity off the folded stage
        # view), a user claim of the closer item for THIS run (the
        # claims-history edge), the user link of a blocker item to that
        # observation, then BOTH close arms: unforced -> 409 naming the
        # blocker, forced -> 200 with overriddenRadius echoing exactly
        # the blocker. Pure HTTP against the stack.
        let state = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)/state")
        let stages = ($state | get -o stages | default {})
        let stage_key = ($stages | columns | where {|k| $k | str starts-with 'recorder'} | first)
        let observations = ($stages | get -o $stage_key | default {} | get -o observations | default [])
        let seq = ($observations | first | get -o seq | default 0)
        let text_ok = (($observations | first | get -o text | default '') == 'probe-34 radius blocker observation')
        let project = 'fabro-proof'
        let tag = (date now | format date '%m%d-%H%M%S')
        let items_url = $"((server))/api/v1/projects/($project)/work-items"
        let closer = (http post --headers (auth-header) -t 'application/json' $items_url {
            title: $"probe-34 closer ($tag)",
            body: $"probe-34 closer body ($tag)",
            labels: [$"bench=($tag)", "prio:p1", "type:task"]
        })
        let blocker = (http post --headers (auth-header) -t 'application/json' $items_url {
            title: $"probe-34 blocker ($tag)",
            body: $"probe-34 blocker body ($tag)",
            labels: [$"bench=($tag)", "prio:p1", "type:task"]
        })
        let closer_key = ($closer | get -o itemKey | default '')
        let blocker_key = ($blocker | get -o itemKey | default '')
        let setup_ok = ($text_ok and ($seq > 0) and (not ($closer_key | is-empty)) and (not ($blocker_key | is-empty)))
        if not $setup_ok {
            return {facet: $name, ok: false, detail: ($detail + $" | setup: text=($text_ok) seq=($seq) closer=($closer_key) blocker=($blocker_key)") }
        }
        # The claims-history edge: THIS run claimed the closer item.
        let grant = (http post --headers (auth-header) -t 'application/json' $"((server))/api/v1/projects/($project)/claims" {
            itemKey: $closer_key,
            runId: $run_id,
            lane: 'loop'
        })
        let granted = (($grant | get -o outcome | default '') in ['granted' 'already_held'])
        # The link edge: the blocker item is linked to the observation.
        let link = (http post --headers (auth-header) -t 'application/json' $"($items_url)/link" {
            itemKey: $blocker_key,
            runId: $run_id,
            seq: $seq
        })
        let linked = (($link | get -o outcome | default '') == 'linked')
        # Arm 1 — unforced close: 409, the listing names the blocker.
        # Status discrimination by body SHAPE, not `metadata`: the -e
        # error-response value carries no http_response metadata here, a
        # 200 body has item/overriddenRadius keys, the refusal has
        # errors[0].detail.
        let refusal = (http post -e --headers (auth-header) -t 'application/json' $"($items_url)/close" {
            itemKey: $closer_key,
            reason: $"probe-34 ($tag): unforced close must refuse over the open radius"
        })
        let refusal_detail = ($refusal | get -o errors | default [] | first | get -o detail | default '')
        let refused = (($refusal | get -o errors) != null) and ($refusal_detail | str contains $blocker_key) and ($refusal_detail | str contains 'force')
        # Arm 2 — forced close: 200, the echo names exactly the blocker.
        let forced = (http post --headers (auth-header) -t 'application/json' $"($items_url)/close" {
            itemKey: $closer_key,
            reason: $"probe-34 ($tag): forced over the open radius",
            force: true
        })
        let overridden = ($forced | get -o overriddenRadius | default [])
        let forced_ok = (($forced | get -o item | get -o state | default '') == 'closed') and (($overridden | length) == 1) and (($overridden | first | get -o itemKey | default '') == $blocker_key)
        # Cleanup: the blocker closes with an empty radius of its own.
        let _ = (http post -e --headers (auth-header) -t 'application/json' $"($items_url)/close" {
            itemKey: $blocker_key,
            reason: $"probe-34 ($tag): bench cleanup"
        })
        let ok34 = ($granted and $linked and $refused and $forced_ok)
        return {facet: $name, ok: $ok34, detail: ($detail + $" | granted=($granted) linked=($linked) refused=($refused) refusal_detail=($refusal_detail | str substring 0..80) forced=($forced_ok) seq=($seq)") }
        # work#1029: engine conclusion, terminal event, and platform
        # record must agree, and the publish path must follow the
        # record. The fixed shape asserts succeeded + PR; the catch-all
        # twin asserts workflow_error + NO PR (the downgraded control).
        let api = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)")
        let reason = ($api | get -o lifecycle | get -o status | get -o reason | default '' | str lowercase)
        let evs = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)/events?limit=1000" | get -o data | default [])
        let terminal = ($evs | where {|e| (($e | get -o item.record.kind | default '') == 'run.lifecycle')} | last)
        let transition = ($terminal | get -o item.record.transition | default '?')
        # The local stack has no engine publish step yet (fabro-ac40):
        # the bench bridges it manually (publish-bridge.nu, docker cp the
        # snapshot + push + PR) — driven for the fixed shape ONLY, exactly
        # as the mini facet drives it; the catch-all twin must stay
        # UNPUBLISHED (nothing bridges it and nothing auto-publishes: its
        # downgraded record refuses the publish path — the #1029 symptom:
        # the branch was never pushed, the work had to be salvaged by
        # hand). The assert sits on the BRANCH PUSH (the deterministic,
        # exact-#1029 signal); the PR leg is the bridge's own
        # known-flaky surface (server-PR title generation, the mini
        # facet owns it).
        if $name == 'probe-26-gate-bounce' {
            let bridge = (do { ^timeout --kill-after=15s 240s nu scripts/publish-bridge.nu $run_id } | complete)
            let pushed = (do { ^timeout --kill-after=15s 240s git ls-remote origin $"refs/heads/fabro/run/($run_id)" } | complete)
            let branch_sha = ($pushed.stdout | str trim)
            let agree = ($transition == 'succeeded')
            let published = ($branch_sha | is-not-empty)
            let ok26 = ($agree and $published)
            let short = (if $published { $branch_sha | str substring 0..12 } else { 'none' })
            return {facet: $name, ok: $ok26, detail: ($detail + $" | terminal=($transition) branch=($short) bridge=($bridge.exit_code) reason=($reason)")}
        }
        let pushed_c = (do { ^timeout --kill-after=15s 240s git ls-remote origin $"refs/heads/fabro/run/($run_id)" } | complete)
        let split = ($reason | str contains 'workflow_error')
        let unpublished = (($pushed_c.stdout | str trim) | is-empty)
        let ok26c = ($split and $unpublished and ($transition == 'succeeded'))
        let branch_state = (if $unpublished { 'none' } else { 'pushed' })
        return {facet: $name, ok: $ok26c, detail: ($detail + $" | terminal=($transition) branch=($branch_state) reason=($reason)")}
    }
    if $ok and $name == 'probe-09-envelope-deny' {
        # ADR-0051 (work#1624): the denied write no longer fails the run
        # — the checkpoint QUARANTINES it and names it. The facet's
        # substance: the run succeeded AND the run's records name the
        # quarantined paths (stage_envelope_quarantined). A succeeded
        # run without the naming is a silent quarantine — red.
        let walked = (events-page $run_id)
        let notice_named = (($walked.events | to json) | str contains 'stage_envelope_quarantined')
        if not $notice_named {
            return {facet: $name, ok: false, detail: ($detail + " | the run succeeded but NO quarantine notice was recorded — a silent quarantine defeats the deferral visibility")}
        }
        return {facet: $name, ok: true, detail: ($detail + " | the denied write quarantined and named (ADR-0051)")}
    }
    if $ok and $name == 'probe-42-observation-links' {
        # ADR-0038 stage 3, the fork.32 batch's uncovered half: the link
        # LIFECYCLE. probe-34 proves link+close-gate; here the REVERSE
        # JOIN serves the link on the observation list (item_key and the
        # live item_state), the second link of the same pair DEDUPES
        # (already_linked, still one row), and after UNLINK the wire is
        # empty and the unforced close goes through — the radius reads
        # the live table, not a snapshot. Pure HTTP against the stack.
        let state = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)/state")
        let stages = ($state | get -o stages | default {})
        let stage_key = ($stages | columns | where {|k| $k | str starts-with 'recorder'} | first)
        let observations = ($stages | get -o $stage_key | default {} | get -o observations | default [])
        let seq = ($observations | first | get -o seq | default 0)
        let text_ok = (($observations | first | get -o text | default '') == 'probe-42 link lifecycle observation')
        let project = 'fabro-proof'
        let tag = (date now | format date '%m%d-%H%M%S')
        let items_url = $"((server))/api/v1/projects/($project)/work-items"
        let closer = (http post --headers (auth-header) -t 'application/json' $items_url {
            title: $"probe-42 closer ($tag)",
            body: $"probe-42 closer body ($tag)",
            labels: [$"bench=($tag)", "prio:p1", "type:task"]
        })
        let blocker = (http post --headers (auth-header) -t 'application/json' $items_url {
            title: $"probe-42 blocker ($tag)",
            body: $"probe-42 blocker body ($tag)",
            labels: [$"bench=($tag)", "prio:p1", "type:task"]
        })
        let closer_key = ($closer | get -o itemKey | default '')
        let blocker_key = ($blocker | get -o itemKey | default '')
        let setup_ok = ($text_ok and ($seq > 0) and (not ($closer_key | is-empty)) and (not ($blocker_key | is-empty)))
        if not $setup_ok {
            return {facet: $name, ok: false, detail: ($detail + $" | setup: text=($text_ok) seq=($seq) closer=($closer_key) blocker=($blocker_key)") }
        }
        # the claims-history edge: the close verb works a claimed item
        let grant = (http post --headers (auth-header) -t 'application/json' $"((server))/api/v1/projects/($project)/claims" {
            itemKey: $closer_key,
            runId: $run_id,
            lane: 'loop'
        })
        let granted = (($grant | get -o outcome | default '') in ['granted' 'already_held'])
        # arm 1 — link, then the reverse join serves exactly the blocker
        let list_url = $"((server))/api/v1/runs/($run_id)/observations"
        let link1 = (http post --headers (auth-header) -t 'application/json' $"($items_url)/link" {
            itemKey: $blocker_key,
            runId: $run_id,
            seq: $seq
        })
        let linked = (($link1 | get -o outcome | default '') == 'linked')
        let joined = (http get --headers (auth-header) $list_url
            | get -o observations | default []
            | where {|o| $o.seq == $seq}
            | first | get -o linked_work_items | default [])
        let wire_ok = ((($joined | length) == 1) and (($joined | first | get -o item_key | default '') == $blocker_key) and (($joined | first | get -o item_state | default '') == 'open'))
        # arm 2 — the same pair dedupes: already_linked, still one row
        let link2 = (http post --headers (auth-header) -t 'application/json' $"($items_url)/link" {
            itemKey: $blocker_key,
            runId: $run_id,
            seq: $seq
        })
        let deduped = (($link2 | get -o outcome | default '') == 'already_linked')
        let still_one = (((http get --headers (auth-header) $list_url
            | get -o observations | default []
            | where {|o| $o.seq == $seq}
            | first | get -o linked_work_items | default []) | length) == 1)
        # arm 3 — the live link blocks the unforced close
        let refusal = (http post -e --headers (auth-header) -t 'application/json' $"($items_url)/close" {
            itemKey: $closer_key,
            reason: $"probe-42 ($tag): the live link must block the unforced close"
        })
        let refused = ((($refusal | get -o errors) != null) and (($refusal | get -o errors | default [] | first | get -o detail | default '') | str contains $blocker_key))
        # arm 4 — unlink: the wire empties, the unforced close goes through
        let unlink = (http post --headers (auth-header) -t 'application/json' $"($items_url)/unlink" {
            itemKey: $blocker_key,
            runId: $run_id,
            seq: $seq
        })
        let unlinked = ($unlink | get -o removed | default false)
        let wire_empty = (((http get --headers (auth-header) $list_url
            | get -o observations | default []
            | where {|o| $o.seq == $seq}
            | first | get -o linked_work_items | default []) | length) == 0)
        let free_close = (http post --headers (auth-header) -t 'application/json' $"($items_url)/close" {
            itemKey: $closer_key,
            reason: $"probe-42 ($tag): unlinked radius closes unforced"
        })
        let closed_ok = (($free_close | get -o item | get -o state | default '') == 'closed')
        # cleanup: the blocker closes on its empty radius
        let _ = (http post -e --headers (auth-header) -t 'application/json' $"($items_url)/close" {
            itemKey: $blocker_key,
            reason: $"probe-42 ($tag): bench cleanup"
        })
        let ok42 = ($granted and $linked and $wire_ok and $deduped and $still_one and $refused and $unlinked and $wire_empty and $closed_ok)
        return {facet: $name, ok: $ok42, detail: ($detail + $" | granted=($granted) linked=($linked) wire=($wire_ok) dedupe=($deduped and $still_one) refused=($refused) unlinked=($unlinked) wire_empty=($wire_empty) unforced_close=($closed_ok) seq=($seq)") }
    }

    if $ok and $name == 'probe-37-observation-cli' {
        # ADR-0039 stage C: the script-stage door's landing — the record
        # on the stream with the exact payload, and the FOLD onto the
        # recorder stage's card. The fold is the position proof: it only
        # holds when the env-bound (execution, firing) pair the CLI sent
        # IS the stage's real position (a wrong pair leaves the record
        # stream-only, an unknown firing).
        let evs = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)/events?limit=2000" | get -o data | default [])
        let records = ($evs | where {|e| (($e | get -o item.record.kind | default '') == 'observation.recorded')})
        let entry = ($records | first | get -o item.record | default {})
        let payload_ok = (($entry | get -o category | default '') == 'note') and (($entry | get -o text | default '') == 'probe-37 recorded from a script stage')
        let state = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)/state")
        let stages = ($state | get -o stages | default {})
        let stage_key = ($stages | columns | where {|k| $k | str starts-with 'recorder'} | first)
        let folded = ($stages | get -o $stage_key | default {} | get -o observations | default [])
        let fold_ok = (($folded | length) == 1) and (($folded | first | get -o text | default '') == 'probe-37 recorded from a script stage')
        let ok37 = (($records | length) == 1) and $payload_ok and $fold_ok
        return {facet: $name, ok: $ok37, detail: ($detail + $" | records=(($records | length)) payload=($payload_ok) fold=($fold_ok)") }
    }
    if $ok and $name == 'probe-48-observation-categories' {
        # The per-category counts on the wire (fabro PR #730, the runs list
        # columns): the run recorded one painpoint, one note and one
        # deferred record; the run's counts must say so per category. A
        # category the count does not know reads as a missing column —
        # the script cannot read these through the CLI, so the wire read
        # lives here.
        # The per-category counts travel on the runs LIST row (fabro PR
        # #730, the runs list columns); the run detail carries no
        # observation_counts at all — read the list, never the detail.
        let row = (http get --headers (auth-header) $"((server))/api/v1/runs?limit=100" | get -o data | default [] | where {|r| (($r | get -o id | default '') == $run_id) } | get -o 0 | default {})
        let counts = ($row | get -o observation_counts | default {})
        let per = {|category|
            $counts | get -o $category | default {} | get -o total | default (-1)
        }
        let want = {painpoints: 1, notes: 1, deferred: 1}
        let got = {painpoints: (do $per painpoints), notes: (do $per notes), deferred: (do $per deferred)}
        let total = ($counts | get -o total | default (-1))
        let ok48 = ($got == $want) and ($total == 3)
        return {facet: $name, ok: $ok48, detail: ($detail + $" | counts=($got | to json -r) total=($total), wanted ($want | to json -r) total=3") }
    }
    if $ok and $name == 'probe-16-hosthook' {
        # The host hook (sandbox = false) must have read a context file with
        # a non-empty run id. Its exit code shows up in the run's hook notes
        # as a failed hook; a green probe means the file contract holds
        # (petri 5bdb90c, fabro-b714) - the judgment-shadow hook on mirtuell
        # still shows the failure this check names.
        let evs = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)/events?limit=2000" | get -o data | default [])
        let notes = ($evs | where {|e| (($e | get item | to json -r) | str contains 'probe-hosthook')})
        let failed = ($notes | where {|e| ((($e | get item | to json -r) | str contains 'hook exited with code'))})
        let ran = ($notes | where {|e| ((($e | get item | to json -r) | str contains '"state":"executed"'))})
        return {
            facet:  $name
            ok:     ((($failed | length) == 0) and (($ran | length) > 0))
            detail: ($detail + $" | hook notes=($notes | length) ran=($ran | length) failed=($failed | length)")
        }
    }
    if $ok and $name == 'probe-23-work-claim-release' {
        # Work-line roundtrip evidence (fabro-6041): the run stream must
        # carry BOTH platform records — work.claimed (the atomic grant) and
        # work.released (the escape hatch). Empty lane or a failed release
        # (fabro-9166 class) is RED, never green-vacuous.
        let evs = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)/events?limit=1000" | get -o data | default [])
        let claimed = ($evs | where {|e| (($e | get -o item.record.kind | default '') == 'work.claimed')} | length)
        let released = ($evs | where {|e| (($e | get -o item.record.kind | default '') == 'work.released')} | length)
        let roundtrip = ($claimed > 0) and ($released > 0)
        return {facet: $name, ok: $roundtrip, detail: ($detail + $" | work.claimed=($claimed) work.released=($released)") }
    }
    if $ok and $name == 'probe-55-run-self-diff' {
        # work#1760: the run-self read scope on the diff doors. Counted
        # on REAL pebble ToolCallCompleted events, never a string grep
        # across the stream (the prompt names the teaching words
        # itself). Three surfaces must agree: the own-run
        # fabro_run_diffs call granted (not an error, its answer names
        # the seed checkpoint), the foreign-run call refused with the
        # supervisor-capability teaching (the cross-run refusal; the
        # retired worker_supervisor_scope_required text says "this door
        # requires" and must not come back; a stage backend carries no
        # client-side run-scope pin, so that bail is a shape change
        # too), and the observation record. The foreign call stops at
        # the FIRST of its three reads (the platform-records door,
        # RequireWorkerRunScoped), so the asserted text is that door's
        # "reading another run needs the supervisor capability".
        let evs = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)/events?limit=2000" | get -o data | default [])
        let diffs = ($evs | where {|e|
            let pe = (pebble-event $e)
            (($pe | describe | str starts-with 'record') and ($pe.ToolCallCompleted? != null)
                and (((($pe | get -o ToolCallCompleted) | to json -r) | str contains 'fabro_run_diffs')))
        } | each {|e| pebble-event $e | get -o ToolCallCompleted })
        let granted = ($diffs | where {|c| not ($c.is_error? | default false) })
        let refused = ($diffs | where {|c| ($c.is_error? | default false) })
        let grant_ok = ($granted | any {|c|
            let out = ($c | get -o output | default '')
            (($out | str contains 'diff record(s) on run') and ($out | str contains 'checkpoint seed'))
        })
        let refusal_ok = ($refused | any {|c|
            let out = ($c | to json -r)
            (($out | str contains 'supervisor capability') and (not ($out | str contains 'this door requires')) and (not ($out | str contains 'outside this tool session')))
        })
        let records = ($evs | where {|e| (($e | get -o item.record.kind | default '') == 'observation.recorded')})
        let entry = ($records | first | get -o item.record | default {})
        let record_ok = (($records | length) > 0) and (($entry | get -o category | default '') == 'note') and (($entry | get -o text | default '') == 'probe-55 own diff granted, foreign diff refused')
        let ok55 = $grant_ok and $refusal_ok and $record_ok
        return {facet: $name, ok: $ok55, detail: ($detail + $" | granted=($grant_ok) refused=($refusal_ok) record=($record_ok) diffs_calls=(($diffs | length))")}
    }
    if $ok and $name == 'probe-24-tool-error-wrap' {
        # c98c seam (fabro-6041): the agent forced two failing run-tool
        # calls; every follow-up request must RENDER the error flag into
        # content for openai-wire profiles — so the provider wire never
        # drops it and the unsupported_control warning never fires.
        # Count the REAL pebble events, never raw string matches: the
        # probe prompt itself names 'unsupported_control', so a
        # contains-grep counts the UserInput echo (the first bench round
        # read green runs as red through exactly that artifact). The fix
        # landed 2026-10-24 (pebble 47a036fd: the marker replaces the
        # flag); this row is the regression net for the deployed path.
        let evs = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)/events?limit=2000" | get -o data | default [])
        let errors = ($evs | where {|e|
            let pe = (pebble-event $e)
            (($pe | describe | str starts-with 'record') and ($pe.ToolCallCompleted?.is_error? | default false))
        } | length)
        let warns = ($evs | where {|e|
            let pe = (pebble-event $e)
            (($pe | describe | str starts-with 'record') and (($pe.Warning?.kind? | default '') == 'unsupported_control'))
        } | length)
        let wire_ok = ($errors >= 2) and ($warns == 0)
        return {facet: $name, ok: $wire_ok, detail: ($detail + $" | tool_errors=($errors) unsupported_control=($warns)") }
    }
    if $ok and $name == 'probe-25-work-roundtrip' {
        # Work-item lifecycle roundtrip on a CLAIMED item (fabro-6041,
        # user direction 2026-10-25; rescued 2026-10-27 for the
        # claim-binding core: update refuses without a live claim held
        # by the run). Since the close authority moved to the adjudicator
        # alone (ADR-0039 stage E), a worker run's `fabro_work_close`
        # MUST answer with the teaching refusal `close_not_adjudicator`
        # — the bench=1110-143327 round reworked the probe for that
        # contract (the old expectation asserted the retired worker
        # self-close and read the platform's correct refusal as red).
        # Counted on REAL pebble ToolCallCompleted events, never string
        # greps across the whole stream; the item is the one the run was
        # GRANTED (read off the fabro_work_next call), never a title
        # search: the picker decides, the check follows (bench=1128-210708
        # read the fresh target while the agent held a retired one).
        let evs = (http get --headers (auth-header) $"((server))/api/v1/runs/($run_id)/events?limit=2000" | get -o data | default [])
        let completed = ($evs | where {|e|
            let pe = (pebble-event $e)
            (($pe | describe | str starts-with 'record') and ($pe.ToolCallCompleted? != null))
        })
        let calls = ($completed | where {|e| (not ((pebble-event $e) | get -o ToolCallCompleted | get -o is_error | default false))})
        let tools_ok = (['fabro_work_next' 'fabro_work_show' 'fabro_work_update'] | all {|t|
            ($calls | where {|e| (((pebble-event $e) | get -o ToolCallCompleted | to json -r) | str contains $t)} | length) > 0
        })
        let close_refusal = ($completed | where {|e|
            (((pebble-event $e) | get -o ToolCallCompleted | to json -r) | str contains 'fabro_work_close')
        } | first)
        let refusal_ok = (if ($close_refusal | is-not-empty) {
            ((pebble-event $close_refusal) | get -o ToolCallCompleted | to json -r | str contains 'close_not_adjudicator')
        } else {
            false
        })
        let grant = ($calls | where {|e| (((pebble-event $e) | get -o ToolCallCompleted | to json -r) | str contains 'fabro_work_next')} | first)
        let granted_key = (if ($grant | is-not-empty) {
            ((pebble-event $grant) | get -o ToolCallCompleted | get -o output | lines | first | str trim | split row ' ' | get 1)
        } else {
            ''
        })
        # The granted item's body through the facade — tracker-agnostic:
        # the key is opaque, the tracker behind the project is deployment
        # detail (user directive 2026-11-28).
        let granted_body = (if ($granted_key | is-empty) {
            ''
        } else {
            let shown = (do { ^$FABRO work --server (server) show --project fabro-proof $granted_key --json } | complete)
            if $shown.exit_code != 0 { '' } else { ($shown.stdout | from json | get -o body | default '') }
        })
        let state_ok = ($granted_body | str contains 'marker-create') and ($granted_body | str contains 'marker-update')
        let roundtrip = $tools_ok and $refusal_ok and $state_ok
        return {facet: $name, ok: $roundtrip, detail: ($detail + $" | lifecycle_calls=($calls | length) close_refused=($refusal_ok) item=($granted_key) markers=($state_ok)") }
    }
    {facet: $name, ok: $ok, detail: $detail}
}

# The mini loop runs THE canonical bench seed: fixed wording, fixed prestate.
# Before every bench: reset bench/canonical.nu + tests to the tracked stub,
# then ensure the seed row is open with the exact same text — runs stay
# comparable across benches and upstream merges (user directive).
# ALL tracker mutations go through the seeds app, never manual JSON edits.
# Work-line prestate (fabro-6041): the central tracker policy holds — ALL
# items live on denkhaus/work, including proof items. Idempotent, no seeds:
# (1) register project fabro-proof on the server (PUT upsert; targetRepo
#     denkhaus/fabro-test is the manual-run resolution fallback),
# (2) ensure the proof pool holds open items (through `fabro work`; filed
#     fresh when a bench run left the pool short — tracker-agnostic),
# (3) report live claims — a stuck claim from a crashed run shrinks the
#     claimable pool; released by the 30-min orphan arm if the API path
#     cannot (fabro-9166). Logged, never fatal: the pool has two items.
# The bench's work project (fabro-proof on the central tracker). MUST run
# before anything creates an automation: since f1a9 (fork.25) an automation
# create refuses without a REGISTERED work_project
# (automation_work_project_required) — the platform checks create a scratch
# automation, so the project has to exist first.
def project-ensure []: nothing -> nothing {
    let body = {
        displayName: 'Fabro Proof'
        trackerProvider: 'github'
        trackerRepo: 'denkhaus/work'
        targetRepo: 'denkhaus/fabro-test'
        projectLabel: 'project:fabro-proof'
        laneLabels: {proof: 'lane:proof'}
        claimLabelPrefix: 'fabro:run:'
        claimCommentEnabled: false
        backpressureOpenPrCap: 1
    }
    let put = (try { http put --headers (auth-header) $"(server)/api/v1/projects/fabro-proof" --content-type application/json ($body | to json -r) } catch {|err| null })
    if $put == null {
        print 'project-ensure: fabro-proof upsert failed — automation creates will refuse (automation_work_project_required)'
    }
}

# Facet 10 (slack notification) needs a PLATFORM-side route: the engine has
# ignored workflow-declared [run.notifications] by contract since 2026-09-06
# (explicit exclusion, warn at admission), and the local stack settings never
# carried one — the facet went red the moment a bench asserted the record
# without provisioning the route (2026-10-24, bench 1024-224941). The server
# folds settings [run.*] into every run spec (manifest run settings), so the
# route rides the stack's settings.toml. Idempotent: a present block is a
# no-op; a merge restarts the container once and waits for health.
def route-ensure []: nothing -> nothing {
    let container = 'fabro-lokal'
    let settings = '/storage/.home/settings.toml'
    let has = (do { ^docker exec $container grep -c 'run.notifications.terminal' $settings } | complete)
    let count = ($has.stdout | str trim)
    if $has.exit_code == 0 and ($count | is-not-empty) and ($count != '0') {
        return
    }
    let block = '
cat >> /storage/.home/settings.toml <<EOF

[run.notifications.terminal]
enabled = true
provider = "slack"
events = ["run.completed", "run.failed"]

[run.notifications.terminal.slack]
channel = "#dev-fabro"
EOF'
    let merge = (do { ^docker exec $container sh -c $block } | complete)
    if $merge.exit_code != 0 {
        print $"route-ensure: settings merge failed — facet 10 will go red: ($merge.stderr | str trim | str substring 0..120)"
        return
    }
    let _ = (do { ^docker restart $container } | complete)
    # poll health up to 60s; a bench against a half-started stack fails
    # everywhere, so wait it out loudly
    mut healthy = false
    for _ in 1..30 {
        let h = (try { http get $"(server)/health" } catch {|err| null })
        if ($h | get -o status | default '') == 'ok' { $healthy = true; break }
        sleep 2sec
    }
    if not $healthy {
        print 'route-ensure: container did not return healthy after restart — the bench will surface it'
    } else {
        print '== workbench: route-ensure added the slack notification route (container restarted)'
    }
}

def proof-ensure []: nothing -> nothing {
    project-ensure
    # TRACKER-AGNOSTIC (user directive 2026-11-28): the bench touches work
    # items ONLY through `fabro work` against the bench's own server,
    # never through a tracker's native CLI. That the tracker is a GitHub
    # repository is deployment detail; another provider must run the same
    # bench. Side effect worth having: every write is the server's own,
    # so the materialized view (ADR-0050) invalidates itself and the
    # per-item refresh the gh edits needed is gone.
    # The claim probes need open items in the proof lane. The facade has
    # no reopen verb, so a short pool is topped up with fresh marked
    # items instead of reopening spent ones. Idempotent on the open list.
    const PROOF_POOL = 2
    const PROOF_TITLE = '[proof] bench claim-release item'
    const PROOF_BODY = 'Proof item: a free claim target of the proof lane, maintained by the bench (workbench.nu proof-ensure).'
    mut open = 0
    let listed = (do { ^$FABRO work --server (server) list --project 'fabro-proof' --lane proof --json --limit 100 } | complete)
    if $listed.exit_code != 0 {
        fail $"proof-ensure: the open proof list failed: ($listed.stderr | str trim | str substring 0..200)"
    }
    mut keys = []
    for item in ($listed.stdout | from json | get -o data | default []) {
        if (($item | get -o title | default '') | str starts-with $PROOF_TITLE) {
            $open = ($open + 1)
            $keys = ($keys | append ($item | get -o itemKey | default ''))
        }
    }
    mut filed = 0
    while $open < $PROOF_POOL {
        let n = ($open + 1)
        let created = (do { ^$FABRO work --server (server) create --project 'fabro-proof' --title $PROOF_TITLE --body $PROOF_BODY --lane proof --priority 2 --type task --json } | complete)
        if $created.exit_code != 0 {
            fail $"proof-ensure: filing proof item ($n) failed: ($created.stderr | str trim | str substring 0..200)"
        }
        $keys = ($keys | append ($created.stdout | from json | get -o itemKey | default ''))
        $open = ($open + 1)
        $filed = ($filed + 1)
        # The immediate fetch right after a create can answer before the
        # tracker lists the new issue (measured on the central tracker):
        # the create's own answer is the key, nothing re-reads here.
    }
    print $"proof-ensure: ($open) open proof item\(s\) in the pool, ($filed) filed: ($keys | str join ', ')"
    let claims = (try { http get --headers (auth-header) $"(server)/api/v1/projects/fabro-proof/claims" } catch {|err| {data: []} })
    let live = ($claims | get -o data | default [] | length)
    if $live > 0 {
        print $"proof-ensure: ($live) live claims on fabro-proof — orphan arm heals in 30m or less if stuck"
    }
}

# probe-64's claim target: a fresh prio:p1 item of the proof lane,
# filed right before the run (probe25-target-ensure's determinism —
# fabro_work_next grants the highest-priority free item, so the fresh
# p1 is the one the claim scratch gets). The item stays open: the claim
# releases around it. Uniquely titled per bench id, so a rerun never
# grants a stale specimen.
def g4-target-ensure [bench_id: string]: nothing -> nothing {
    project-ensure
    let created = (do { ^$FABRO work --server (server) create --project 'fabro-proof' --title $"[proof] probe-64 g4 release target ($bench_id)" --body "G4 release-poll target: claimed by the probe-64 claim scratch, refused by the writer, released by the reconciler (work#2167/#2168)." --lane proof --priority 1 --type task --json } | complete)
    if $created.exit_code != 0 {
        fail $"g4-target-ensure: filing the p1 target failed: ($created.stderr | str trim | str substring 0..200)"
    }
    let key = ($created.stdout | from json | get -o itemKey | default '')
    print $"g4-target-ensure: the p1 target is ($key)"
}

# probe-25's claim target (rescue 2026-10-27, denkhaus/work#991): the
# lifecycle agent works on a CLAIMED item, and a claim only comes through
# fabro_work_next — which grants the highest-priority FREE item of the
# lane. Ensuring a fresh p1 item of the exact fixed title (body carries
# marker-create) right before the run makes the grant deterministic:
# it is the only free prio:p1 item in project fabro-proof / lane proof.
# A new item per run keeps the assertion simple (newest closed match);
# facet 23 runs EARLIER and releases whatever it claimed, so the grant
# does not race the sibling probe.
def probe25-target-ensure []: nothing -> nothing {
    project-ensure
    # TRACKER-AGNOSTIC (user directive 2026-11-28): every tracker access
    # rides `fabro work` against the bench server. The gh edits this
    # function used to make were FOREIGN edits at the forge (ADR-0050):
    # the materialized view kept answering "open" for a retired item and
    # the picker granted it instead of the fresh target (bench=1128-210708:
    # the agent held a retired item, the marker check read the fresh one).
    # Own writes through the server invalidate themselves — no refresh.
    const TITLE = 'probe-25 roundtrip item'
    const BODY = 'Roundtrip body: created by the bench probe. marker-create'
    const REASON = 'bench hygiene: retiring the roundtrip target before refiling (the agent-side close retired with the adjudicator close authority)'
    # Retire the previous rounds' open items first: the probe agent cannot
    # close what it claimed (ADR-0039 stage E), so open roundtrip items
    # would accumulate and the picker would grant a stale one.
    let stale = (do { ^$FABRO work --server (server) list --project fabro-proof --lane proof --json --limit 100 --query roundtrip } | complete)
    if $stale.exit_code != 0 {
        fail $"probe25-target-ensure: the open roundtrip list failed: ($stale.stderr | str trim | str substring 0..200)"
    }
    for item in ($stale.stdout | from json | get -o data | default []) {
        let key = ($item | get -o itemKey | default '')
        if ($key | is-empty) or (($item | get -o state | default '') != 'open') or (($item | get -o title | default '') != $TITLE) { continue }
        let closed = (do { ^$FABRO work --server (server) close --project fabro-proof --reason $REASON $key --force } | complete)
        if $closed.exit_code != 0 {
            fail $"probe25-target-ensure: retiring ($key) failed: ($closed.stderr | str trim | str substring 0..200)"
        }
    }
    # A new p1 item per run: the only free prio:p1 item of the lane, so
    # the grant is deterministic (facet 23 released its claim earlier).
    let created = (do { ^$FABRO work --server (server) create --project fabro-proof --title $TITLE --body $BODY --lane proof --priority 1 --type task --json } | complete)
    if $created.exit_code != 0 {
        fail $"probe25-target-ensure: filing the roundtrip target failed: ($created.stderr | str trim | str substring 0..200)"
    }
    let target_key = ($created.stdout | from json | get -o itemKey | default '')
    if ($target_key | is-empty) {
        fail $"probe25-target-ensure: the create answer carries no item key: ($created.stdout | str trim | str substring 0..200)"
    }
    print $"probe25-target-ensure: filed ($target_key) — p1 claim target"
}

def seed-ensure []: nothing -> nothing {
    # (0) deterministic base: whatever a half-failed prior dance left behind
    #     (unpushed commit, stale bench branch), start from origin/main.
    #     The reset is destructive, so a dirty tree REFUSES to run — an
    #     uncommitted workbench edit was wiped exactly this way once.
    let dirty0 = (do { git status --porcelain } | complete | get stdout | str trim)
    if ($dirty0 | is-not-empty) { fail $"seed-ensure: workbench tree is dirty — commit or stash first: ($dirty0 | lines | first)" }
    let fetch = (do { git fetch --prune origin --quiet } | complete)
    if $fetch.exit_code != 0 { fail $"seed-ensure: git fetch: ($fetch.stderr | str trim | str substring 0..200)" }
    let co = (do { git checkout main --quiet } | complete)
    if $co.exit_code != 0 { fail $"seed-ensure: checkout main: ($co.stderr | str trim | str substring 0..200)" }
    let reset = (do { git reset --hard origin/main --quiet } | complete)
    if $reset.exit_code != 0 { fail $"seed-ensure: reset to origin/main: ($reset.stderr | str trim | str substring 0..200)" }
    # (a) reset the canonical files to the prestate copies
    cp .fabro/workbench/prestate/canonical.nu bench/canonical.nu
    cp .fabro/workbench/prestate/test-canonical.nu tests/test-canonical.nu
    # (b) canonical-seed exclusivity + re-pin via the seeds app.
    #     Manual .seeds JSON edits are discouraged — the hand-rolled join
    #     collapsed the tracker to one literal-\n line once (bench 0926-080715).
    let open_ids = (^mise exec -- seeds list --status open --format ids | lines | where {|l| ($l | str trim) != ''})
    let others = ($open_ids | where {|id| $id != 'fabro-test-9001'})
    if ($others | is-not-empty) {
        let _ = (do { ^mise exec -- seeds close ...$others --reason 'bench: canonical-seed exclusivity (one bench seed per run)' } | complete)
    }
    let desc = 'Replace the error-make stub in bench/canonical.nu so it prints the exact string canonical-ok-9001 (tracked acceptance: tests/test-canonical.nu). Acceptance: nu tests/test-canonical.nu is green and the stub is gone.'
    # idempotent re-pin: `seeds update` always rewrites updatedAt, which would
    # dirty the tree on every bench run and force a pointless prestate PR —
    # update only when title or status actually deviate
    let cur = (do { ^mise exec -- seeds show fabro-test-9001 --format json } | complete)
    let issue = if $cur.exit_code == 0 { $cur.stdout | from json | get -o issue | default {} } else { {} }
    let pinned = (($issue | get -o title | default '') == 'Implement canonical_mark in bench/canonical.nu') and (($issue | get -o status | default '') == 'open')
    if not $pinned {
        let upd = (do { ^mise exec -- seeds update fabro-test-9001 --status open --title 'Implement canonical_mark in bench/canonical.nu' --set-description $desc } | complete)
        if $upd.exit_code != 0 {
            fail $"seed-ensure: cannot re-pin fabro-test-9001: ($upd.stderr | str trim | str substring 0..200) — restore the row from git history, fixed id; seeds create cannot mint it"
        }
    }
    # (c) land the prestate on the PROTECTED main through the landing
    #     (land-pr in the adapter library): branch -> PR -> squash --admin
    #     -> local main resynced. `fabro create` refuses a HEAD that is
    #     not on origin (clone-based target derivation) and direct pushes
    #     are rejected by branch protection — so the commit rides the PR.
    let dirty = (do { git status --porcelain } | complete | get stdout | str trim)
    if ($dirty | is-empty) {
        print '== workbench: canonical seed ensured (fabro-test-9001, fixed wording) — prestate already on origin/main'
        return
    }
    land-pr 'bench: reset canonical prestate + reopen seed fabro-test-9001' --branch 'bench/prestate' --paths ['bench/canonical.nu' 'tests/test-canonical.nu' '.seeds/issues.jsonl'] --pr-title 'bench: reset canonical prestate + reopen seed fabro-test-9001' --pr-body 'Deterministic mini-loop prestate: canonical stub reset + fabro-test-9001 re-pinned. Red `tests` by design until the mini run lands the fix. Squash-merge; the workbench resyncs local main afterwards.' --tag 'WORKBENCH'
    print '== workbench: canonical seed ensured — fabro-test-9001 re-pinned, landed via the PR above'
}

# Teardown hooks (the operator refinement, 2026-12-12): a probe removes
# its OWN scratch artifacts at its end, so the board stays an overview
# without a mid-drive sweep (a sweep between arms would destroy the
# intra-drive dependencies — probe-61/62 read their targets in later
# stages, probe-04 waits on its child). The runs delete door is
# USER-only, so the teardown rides the workbench host side: the probe
# run's CHILDREN are exactly its scratch targets (probe-04's children
# query precedent).
def sweep-probe-children [run_id: string]: nothing -> string {
    let kids = (http get --headers (auth-header) $"((server))/api/v1/runs?limit=50" | get -o data | default [] | where {|r| (($r | get -o parent_id | default '') == $run_id) } | get id)
    if ($kids | is-empty) { return 'no scratch children' }
    let res = (board-clean-ids $kids)
    if (($res | get stuck) | is-not-empty) {
        print -e $"workbench: TEARDOWN stuck on ($res | get stuck | str join ', ' | str substring 0..200) — the board accumulates them (the clean-runs sweep catches them next drive)"
        return $"teardown-stuck ($res | get stuck | length)"
    }
    print $"workbench: teardown — ($res | get deleted) scratch child\(ren\) deleted, ($res | get cancelled) cancelled of ($run_id)"
    $"swept ($res | get deleted) cancelled ($res | get cancelled)"
}

# probe-64's p1 fixture item closes after the drive: the claim released
# around it, and an OPEN p1 would make the NEXT drive's
# highest-priority grant non-deterministic (two free p1 items). The
# close is the host user door (the worker close authority stays the
# adjudicator's — probe-25's teaching).
def g4-close-fixtures [bench_id: string]: nothing -> string {
    let fabro = ($env.FABRO_BIN? | default ('~/.fabro/bin/fabro' | path expand))
    let listed = (do { ^$fabro work --server (server) list --project 'fabro-proof' --lane proof --json --limit 100 } | complete)
    if $listed.exit_code != 0 { return 'fixture close failed: the proof list refused' }
    let keys = ($listed.stdout | from json | get -o data | default []
        | where {|i| (($i | get -o title | default '') | str contains $"probe-64 g4 release target ($bench_id)") }
        | get itemKey)
    if ($keys | is-empty) { return 'no open fixture' }
    mut closed = 0
    for k in $keys {
        let c = (do { ^$fabro work --server (server) close --project 'fabro-proof' $k --reason 'bench hygiene: the g4 fixture closes after the release poll' } | complete)
        if $c.exit_code == 0 { $closed = ($closed + 1) }
    }
    print $"workbench: teardown — ($closed) g4 fixture item\(s\) closed"
    $"closed ($closed)"
}

# Single probe run — no board clean, no mini integration.
#   nu scripts/workbench.nu probe probe-06-guards
#   nu scripts/workbench.nu probe probe-01-schema --expect succeeded
# Default expect comes from PROBES (unknown names default to 'succeeded',
# so `probe mini` runs the seed loop WITHOUT publish). Exit 1 on red.
# Known-red regressions (seed filed): probe-03-tools (fabro-1a41),
# probe-06-guards (fabro-51ad) — a red exit there is the expected finding.
def "main probe" [name: string, --expect: string]: nothing -> nothing {
    assert-local-server
    refresh-git-credential
    # The sweep-at-start: ONCE per drive invocation, before the single
    # target — never between probes or arms (probes legitimately chain
    # state across their own runs: probe-61/62 read their scratch
    # targets in later arms, probe-04 waits on its child, the mini legs
    # chain). Targeted drives MUST stay serialized — the sweep deletes
    # in-flight runs of a parallel drive (the caveat lives on
    # clean-runs and in the justfile).
    clean-runs
    let known = ($PROBES | where name == $name)
    let exp = if $expect != null { $expect } else if ($known | is-empty) { 'succeeded' } else { $known | first | get expect }
    let bench_id = ('single-' + (date now | format date '%m%d-%H%M%S'))
    print $"== probe: ($name) expect=($exp) label bench=($bench_id)"
    let row = (probe-run $name $exp $bench_id)
    print ($row | table --index false)
    if not $row.ok {
        if $name in ['probe-03-tools' 'probe-06-guards'] {
            print -e 'probe red — KNOWN regression (fabro-1a41 / fabro-51ad), see FACETS.md'
        }
        exit 1
    }
}

# COMPOSITIONAL GATE GUARD (user decision 2026-11-14, after the tenth
# reflex violation): the full bench is a WINDOW GATE, never a
# verification tool. A rerun within 60 minutes of the last full round
# is refused unless the caller names the exception (FULL_BENCH=1, the
# just bench-full recipe) — the teaching text names the facet drivers.
def compositional-guard []: nothing -> nothing {
    if ($env.FULL_BENCH? | default '') == '1' { return }
    let log = '.workbench-last.log'
    if not ($log | path exists) { return }
    let age = ((date now) - (ls $log | get 0.modified))
    if ($age < 60min) {
        print -e $"╔══ COMPOSITIONAL GATE ══╗"
        print -e $"The last full bench ran ($age | format duration min) ago. The full bench is a"
        print -e $"window gate, never a verification tool — after a targeted fix, drive THE"
        print -e "facet:  just probe NAME            (table probes)"
        print -e "        nu scripts/drive-facet.nu   (facet drivers)"
        print -e $"This window's evidence table stays valid for every untouched facet."
        print -e $"A deliberate full round: just bench-full"
        exit 3
    }
}

# The git credential refresh (the 2026-11-22 probe-26 freeze, user
# directive: the bench refreshes the store itself). The post-run checks
# (git ls-remote, the publish bridge) resolve github credentials through
# the gopass helper; a locked store hangs the helper non-interactively —
# the bench froze 31 minutes at probe-26 on exactly this. Refresh the
# chain under a hard timeout: a locked store fails the invocation NOW
# with the teaching line, never mid-run.
def refresh-git-credential []: nothing -> nothing {
    print 'workbench: refreshing the git credential chain (gopass helper)...'
    let filled = (do {
        "protocol=https\nhost=github.com\nusername=denkhaus\n\n" | ^timeout --kill-after=10s 30s git credential fill
    } | complete)
    # The username hint is part of the query (sprint-103): the gopass
    # store holds several github.com entries and the helper answers
    # "too many entries" without it — the fill then returns no password
    # and the bench refuses to start (2026-11-27). The machine-side
    # git config hint (credential.https://github.com.username) is the
    # other half; this query carries its own so a fresh checkout works.
    if $filled.exit_code == 124 {
        print -e 'workbench: the gopass store is LOCKED — the credential fill timed out. Run a blocking `gopass show` on any secret (the store unlocks for its TTL), then re-run the bench. The post-run git checks hang on a locked store; the bench refuses to start into that freeze.'
        exit 1
    }
    if $filled.exit_code != 0 or not ($filled.stdout | str contains 'password=') {
        print -e $"workbench: the git credential chain answered no password, rc=($filled.exit_code) — the post-run git checks would hang or fail. Fix the helper — credential.helper=gopass — and re-run."
        exit 1
    }
}

def main [] {
    # WORKBENCH_ONLY="facet-a,facet-b": drive ONLY the named probe facets
    # (the compositional gate's targeted-drive arm — a red fixed by a
    # targeted change is proven by its single-probe drive, never by a
    # full re-table; operator rule 2026-11-21: never rerun the whole
    # bench to re-see rows). Targeted drives skip the 60-minute guard —
    # they ARE the compositional arm, not a rerun.
    let only = (if ($env.WORKBENCH_ONLY? | default '') != '' {
        $env.WORKBENCH_ONLY | split row ',' | str trim
    } else {
        null
    })
    if $only == null {
        compositional-guard
    }
    # The mini run id hoisted to main scope: the full round assigns it in
    # the mini section; a targeted drive never runs the mini, and the
    # red-exit hygiene's mini-PR lookup reads the sentinel harmlessly.
    mut mini_id = 'targeted-no-mini'

    assert-local-server
    refresh-git-credential
    clean-runs
    let bench_id = (date now | format date '%m%d-%H%M%S')
    print $"== workbench: bench=($bench_id)"
    # f1a9 world: the scratch automation create needs a registered project
    project-ensure
    # facet 10's notification route must exist BEFORE any run completes
    route-ensure
    print '== workbench: platform checks'
    let prows = (platform-checks)
    print ($prows | table --index false)

    # The retry-latest facet (work#1320's closes-when proof): faulty
    # version -> failed specimen -> fixed version -> retry-latest ->
    # green successor with carried work.
    print '== workbench: retry-latest facet'
    let facet_row = (retry-latest-facet $bench_id)
    print ($facet_row | table --index false)
    let prows = ($prows | append $facet_row)

    # a targeted drive names the probe it wants proven — exact-name match.
    # Recovered VERBATIM from the opencode snapshot store (2026-11-21):
    # the arm's original was wiped in the #199 landing; by the original
    # design platform checks and the retry facet run UNGUARDED — only
    # the probe loop and the mini leg answer WORKBENCH_ONLY.
    let probes = (if $only == null {
        $PROBES
    } else {
        $PROBES | where {|p| $p.name in $only}
    })
    print $"== workbench: ($probes | length) probes — label bench=($bench_id)"
    mut rows = []
    for p in $probes {
        print $"-- ($p.name)"
        let row = (probe-run $p.name $p.expect $bench_id)
        $rows = ($rows | append $row)
        # FAIL-FAST (user directive 2026-11-22, after the probe-39 red
        # ran four more probes and the mini: continuing past a red
        # facet wastes the round — the compositional arm re-drives the
        # red facets after the fix). The known-red regressions
        # (fabro-1a41 / fabro-51ad) are expected findings, not stops.
        if not $row.ok and not ($p.name in ['probe-03-tools' 'probe-06-guards']) {
            print -e $"workbench: SUITE ABORT — ($p.name) red: ($row.detail | str substring 0..160)"
            print -e "fix the facet, then re-drive ONLY the red ones: WORKBENCH_ONLY=($p.name) just probe ($p.name) — the green table stays valid evidence"
            exit 1
        }
    }

    print '== workbench: mini integration (seed loop + publish)'
    if $only == null or 'mini' in $only {
    seed-ensure
    # mini needs the toolchain env since the loop assets are nu and the
    # closeout is fail-closed on the seeds CLI (seeds-e160): test-local's
    # buildpack image ships neither.
    ensure-sync
    # The readiness refusal rides --force ONLY on request
    # (FABRO_BENCH_FORCE=1): by default the bench shows a closed
    # provider window / missing credential as the red it is. A
    # bench-heavy evening's rate-limit circuit (a 429 reset window —
    # the provider is fine, the quota is spent) would otherwise kill
    # the run BEFORE the rows print, erasing the whole table's result.
    let force_args = (if ($env.FABRO_BENCH_FORCE? | default '') == '1' { ['--force'] } else { [] })
    let mini = (run-create (['create' 'mini'] | append $force_args | append [
        '--label' $"bench=($bench_id)"
        '--environment' 'toolchain'
        '--json' '--server' (server)
    ]) --what 'mini seed loop')
    if $mini.exit_code != 0 { fail $"mini create: ($mini.stderr)" }
    $mini_id = $mini.run_id
    # an immutable alias: the do {} closures below cannot capture a mut
    let mid = $mini_id
    # The integration run carries the same board marker (user directive
    # 2026-10-31): a red mini is always an unexpected failure.
    let _ = (try {
        http patch --headers (auth-header) -t 'application/json' $"((server))/api/v1/runs/($mid)" {title: "must-succeed: mini seed loop"}
    } catch {|err| print -e $"workbench: mini title patch failed: ($err.msg | str substring 0..120)" })
    let _ = (run-start $mid)
    let mw = (run-wait $mid)
    let mini_ok = ($mw.stdout | from json | get -o status | default 'failed') == 'succeeded'
    $rows = ($rows | append {facet: '09 mini seed loop', ok: $mini_ok, detail: $"run ($mid)"})
    if $mini_ok {
        # the mini stream exceeds 1000 events — walk pages (the notification
        # rides at the very end, after the stage journals; bench 0928-205934
        # counted 0 against a real notification.sent at event ~2900)
        let walked = (events-page $mid)
        mut evs = $walked.events
        mut after = $walked.after
        # The notification append rides a sub-second race past the
        # walk's window (observed bench 1031: terminal seq 353 walked,
        # notification.sent seq 354 landed milliseconds later — the
        # event IS in the stream, the count raced it). Poll briefly
        # before declaring the facet red; the durable property is the
        # record, not the instant.
        mut notif = ($evs | where {|e| (($e | get -o item.record.kind | default '') == 'notification.sent')} | length)
        mut polls = 0
        while $notif == 0 and $polls < 5 {
            sleep 2sec
            $polls = ($polls + 1)
            let tail = (http get --headers (auth-header) $"((server))/api/v1/runs/($mid)/events?limit=1000&after=($after)" | get -o data | default [])
            if ($tail | is-not-empty) {
                $after = ($tail | last | get stream_seq)
                $evs = ($evs | append $tail)
            }
            $notif = ($evs | where {|e| (($e | get -o item.record.kind | default '') == 'notification.sent')} | length)
        }
        $rows = ($rows | append {facet: '10 slack notification', ok: ($notif > 0), detail: $"notification.sent=($notif) polls=($polls)"})
        # 09 publish (work#1049 rework): the ENGINE publish is live — the
        # platform creates the run PR itself (author app/fabro-the-factory,
        # e.g. PR #97 on the mini run 01M61ZKPX). The facet asserts the
        # engine PR directly: exists, app-authored, body is generated prose
        # (the fabro-4c11 line — a skeleton body fails the bench). The
        # manual publish-bridge.nu is the FALLBACK only: driven when no
        # engine PR appears (incident repair, fabro-ac40 legacy), asserting
        # the branch push. Never both — the bridge double-creates and
        # alarms against an existing engine PR (the stale-expectation red
        # this rework replaces; the bridge exiting 1 over "Pull request
        # already exists" was the bench's bug, not the platform's).
        let branch = $"fabro/run/($mini_id)"
        # nu 0.116 tightened mut type inference: a bare null init types the
        # variable nothing and a later record assignment is a type error
        # (the first mini leg under the 0.116.1 pin died here). The any
        # annotation keeps the null-sentinel pattern.
        mut engine_pr: any = null
        for _ in 1..6 {
            let hits = (gh-pr-list --head $branch --state all --fields [number author] --limit 1)
            if ($hits | length) > 0 {
                $engine_pr = ($hits | first)
                break
            }
            sleep 5sec
        }
        if $engine_pr != null {
            let num = ($engine_pr | get -o number | default 0)
            let author = ($engine_pr | get -o author | get -o login | default '?')
            let view = (do { ^gh pr view $num -R denkhaus/fabro-test --json body --jq '.body' } | complete)
            let body_len = ($view.stdout | str trim | str length)
            # gh returns GitHub-App author logins with the `app/` prefix
            # in some builds (`app/fabro-the-factory`) and bare in others
            # — normalize before the equality (the round-2 red of
            # bench=1110-143327: the engine PR was healthy, the author
            # string was not).
            let app_ok = (($author | str replace -r '^app/' '') == 'fabro-the-factory')
            let prose_ok = ($body_len >= 120)
            $rows = ($rows | append {facet: '09 publish (engine)', ok: ($app_ok and $prose_ok), detail: $"PR #($num) by ($author), body=($body_len) chars"})
        } else {
            # fallback: no engine PR — the bridge repairs (push the exact
            # final commit as the run branch); assert the branch push
            let bridged = (do { ^timeout --kill-after=15s 240s nu scripts/publish-bridge.nu $mid } | complete)
            let pushed = (do { ^timeout --kill-after=15s 240s git ls-remote origin $"refs/heads/($branch)" } | complete)
            let sha = ($pushed.stdout | str trim)
            $rows = ($rows | append {facet: '09 publish (bridge fallback)', ok: (($sha | is-not-empty)), detail: $"no engine PR; bridge exit=($bridged.exit_code), branch=($sha | str substring 0..12 | default 'none')"})
        }
    }
    }

    print ''
    print $"== workbench: FACET TABLE bench=($bench_id)"
    let all = ($prows | append $rows)
    print ($all | table --index false)
    let red = ($all | where not ok)
    # Known-red facets: tracked regressions (seed filed) — visible, but they
    # do not fail the bench exit until their seeds land.
    #   P1 automation replace keeps on_overlap -> fabro-2093 (web PUT drops it)
    #   probe-15-skills-two-tokens            -> fabro-3fce (skill expansion kills sessions)
    # The publish bridge left this list 2026-10-27: fabro-4c11's fix is live
    # (bench 1027-162117: engine PR #87 body is generated prose, not the
    # skeleton) and its last red was the create-then-read index race the
    # bridge now polls through (publish-bridge.nu). The body assertion is
    # re-armed: a skeleton bridge fails the bench again.
    let known_red: list<string> = ['P1 automation replace keeps on_overlap' 'probe-15-skills-two-tokens']
    let fresh = ($red | where {|r| ($r.facet not-in $known_red)} | length)
    if ($fresh > 0) {
        print -e $"WORKBENCH RED: ($fresh) NEW facet failures"
        # Red-exit hygiene (work#1049): a red bench must not poison the
        # next one — the mini's run PR stays open and
        # backpressureOpenPrCap=1 refuses the next publish (observed:
        # PRs #95/#96 cascading). Close the mini's open PR on the way
        # out; the branch stays as evidence.
        if $only == null {
        let hygiene_branch = (if $only == null { $"fabro/run/($mini_id)" } else { 'targeted-no-mini' })
        let hits = (gh-pr-list --head $hygiene_branch --fields [number] --limit 1)
        if ($hits | length) > 0 {
            let num = ($hits | first | get number)
            let _ = (do { ^gh pr close $num -R denkhaus/fabro-test --comment 'bench hygiene: red bench closes its mini PR so backpressureOpenPrCap does not refuse the next publish (work#1049)' } | complete)
            print $"== hygiene: closed mini PR #($num) — red-exit"
        }
        }
        exit 1
    }
    if ($red | is-not-empty) {
        print -e $"WORKBENCH YELLOW: ($red | length) known-red facets — tracked seeds: fabro-2093 on_overlap, fabro-3fce probe-15"
    }
    print 'WORKBENCH done — no new failures'
}