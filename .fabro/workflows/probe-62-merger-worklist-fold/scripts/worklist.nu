#!/usr/bin/env nu
# probe-62 (denkhaus/work#2167): the merger's worklist serves the run
# the writer settled. This run's writer (declared verdict_fields =
# ["merge"], the declaration-is-the-allowlist pattern) marks the
# TERMINAL scratch target merge=enabled over the channel and reads the
# queue the merger/closing pass drives:
#   1. the mark succeeds and the answer carries the verdict;
#   2. the same-value re-mark is 409 verdict_settled (probe-61's core
#      pin, on the merge field);
#   3. THE WORKLIST: `run queue --field merge --verdict enabled
#      --workflow probe-62-scratch` lists the target (the settled
#      read — exactly the runs settled on the named verdict);
#   4. the requires-narrowed worklist, `run queue --field closable
#      --requires merge=enabled --workflow probe-62-scratch`, correctly
#      EXCLUDES this PR-less target — the PR-presence invariant
#      (denkhaus/work#1485, the fold as the PR source of truth,
#      work#2167's fix): the merger is never handed an unmergeable
#      packet. A PR-carrying run listing here is the live merger lap's
#      proof (the rows-58/59 convention).
#   5. grammar: `--requires` naming the queue's OWN field is the
#      teaching refusal (same field — a run settled on it has already
#      left the anti-join).
# The PR-decoration half (the open-PR fold vs the stale summary copy —
# the change this facet is named for) is fabro-side unit-tested in
# run_summary_store; the bench asserts the LISTING and never
# fabricates a PR. stdin: the terminal scratch target run id.

def fail [what: string]: nothing -> nothing {
    print -e $"probe-62 worklist: ($what)"
    exit 1
}

# One door call, complete-wrapped (probe-39's shape).
def door [argv: list<string>]: nothing -> any {
    let bin = ($env.FABRO_BIN? | default 'fabro')
    let res = (do { ^$bin ...$argv } | complete)
    let err = ($res.stderr | str trim)
    let skew = ($err | str contains 'unrecognized subcommand') or ($err | str contains 'unexpected argument')
    if $skew and $res.exit_code != 0 {
        fail $"the pinned CLI predates the mark/queue verbs — pin the toolchain \(the probe-35/37 skew class\): ($err | str substring 0..240)"
    }
    $res
}

def main []: nothing -> nothing {
    let target = (^cat | str trim)
    if not ($target | str starts-with '01M') {
        fail $"the target run id from the targets stage is malformed: ($target)"
    }
    let sock = ($env.FABRO_SERVER? | default '')
    if ($sock | is-empty) { fail 'FABRO_SERVER is not set — the channel mount did not run' }

    # 1. the writer marks merge=enabled on the terminal target
    let m = (door ['run' 'mark' $target 'merge=enabled' '--json' '--server' $sock])
    if $m.exit_code != 0 {
        fail $"the merge mark refused: ($m.stderr | str trim | str substring 0..240)"
    }
    let m_rec = (try { $m.stdout | from json } catch { null })
    if ($m_rec | get -o verdict) != 'enabled' {
        fail $"the mark answer lost its verdict: ($m.stdout | str trim | str substring 0..240)"
    }
    print $"mark: ($target) merge=enabled by ($m_rec | get -o by_run | default 'writer')"

    # 2. the same-value re-mark is the settled refusal (the table on
    # the merge field)
    let r = (door ['run' 'mark' $target 'merge=enabled' '--json' '--server' $sock])
    if $r.exit_code == 0 {
        fail 'the same-value re-mark SUCCEEDED — a settled field accepted a write (the pre-#2172 last-write-wins door is back)'
    }
    let r_err = (($r.stderr | str trim) + ' ' + ($r.stdout | str trim))
    if not (($r_err | str contains 'verdict_settled') or ($r_err | str contains 'settled at')) {
        fail $"the re-mark refused, but NOT by the transition table: ($r_err | str substring 0..240)"
    }
    print 're-mark: refused 409 verdict_settled'

    # 3. THE WORKLIST: the settled read lists the target
    let q1 = (door ['run' 'queue' '--field' 'merge' '--verdict' 'enabled' '--workflow' 'probe-62-scratch' '--json' '--server' $sock])
    if $q1.exit_code != 0 {
        fail $"the settled worklist read failed: ($q1.stderr | str trim | str substring 0..240)"
    }
    let q1_rec = (try { $q1.stdout | from json } catch { null })
    let hits = ($q1_rec | get -o data | default [] | where {|e| (($e | get -o run | get -o id | default '') == $target) })
    if ($hits | is-empty) {
        fail $"the settled worklist does NOT serve the marked run ($target): ($q1.stdout | str trim | str substring 0..300)"
    }
    let hit = ($hits | first)
    if ($hit | get -o verdict) != 'enabled' {
        fail $"the worklist entry lost its verdict: ($hit | to json -r | str substring 0..240)"
    }
    print $"worklist: the settled read serves ($target) at verdict enabled"

    # 4. the requires-narrowed worklist (the closing pass's shape):
    #    closable open AND merge settled enabled. The PR-PRESENCE
    #    INVARIANT (denkhaus/work#1485, the fold as the PR source of
    #    truth — work#2167's fix) excludes runs WITHOUT a pull request
    #    from this worklist: the merger's resolve pass is never handed
    #    an unmergeable packet. This scratch target deliberately
    #    carries no PR, so the CORRECT answer is the EMPTY page — the
    #    invariant working. A PR-carrying run listing here is the live
    #    merger lap's proof (the rows-58/59 convention); the fold-vs-
    #    summary copy half is fabro-side unit-tested in run_summary_store.
    let q2 = (door ['run' 'queue' '--field' 'closable' '--requires' 'merge=enabled' '--workflow' 'probe-62-scratch' '--json' '--server' $sock])
    if $q2.exit_code != 0 {
        fail $"the requires-narrowed worklist read failed: ($q2.stderr | str trim | str substring 0..240)"
    }
    let q2_rec = (try { $q2.stdout | from json } catch { null })
    let hits2 = ($q2_rec | get -o data | default [] | where {|e| (($e | get -o run | get -o id | default '') == $target) })
    if ($hits2 | is-not-empty) {
        fail $"the PR-LESS target was SERVED by the closable worklist — the PR-presence invariant is gone \(the merger would be handed an unmergeable packet\): ($q2.stdout | str trim | str substring 0..300)"
    }
    print 'worklist: the requires-narrowed read correctly EXCLUDES the PR-less run (the PR-presence invariant)'

    # 5. grammar: --requires on the queue's OWN field is the teaching
    # refusal
    let q3 = (door ['run' 'queue' '--field' 'merge' '--requires' 'merge=enabled' '--json' '--server' $sock])
    if $q3.exit_code == 0 {
        fail 'the same-field --requires was ACCEPTED — the queue grammar lost its other-field rule'
    }
    let q3_err = (($q3.stderr | str trim) + ' ' + ($q3.stdout | str trim))
    if not (($q3_err | str contains 'same_field') or ($q3_err | str contains 'OTHER field')) {
        fail $"the refusal is not the same-field teaching: ($q3_err | str substring 0..240)"
    }
    print 'grammar: the same-field --requires is the teaching refusal'
    print 'probe-62 worklist: the merger worklist serves the settled run'
}
