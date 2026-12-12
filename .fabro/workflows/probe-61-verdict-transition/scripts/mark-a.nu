#!/usr/bin/env nu
# probe-61 leg A (denkhaus/work#2172): the mark door's transition table
# on a PENDING scratch target, driven by THIS run's writer grants over
# the channel — the declaration is the allowlist ([run.grants]
# verdict_fields = ["closable"], probe-46's pattern; the writer is the
# worker token's run, the target is the path).
#   (a) the FIRST mark on a pending field succeeds (pending is the
#       absence of a verdict record).
#   (b) THE CORE PIN: the SAME-VALUE re-mark is refused 409
#       `verdict_settled` — a settled field accepts no further write,
#       the same value included (the pre-#2172 door was
#       last-write-wins: a failed adjudicator lap re-verdicted one run
#       ELEVEN times inside a lap).
#   (d) grammar legs, the probe-40 precedent: `verified` on `closable`
#       is the grammar teaching (the verified park is a MERGE verdict);
#       `merge` is not this writer's declared field (the 403
#       declaration teaching); an unknown target run is refused (the
#       toolchain CLI's client-side resolution or the door's projection
#       404 — the sandbox pin decides the surface).
# stdin: the pending scratch target run id (the targets stage's
# context_updates.target_a).

def fail [what: string]: nothing -> nothing {
    print -e $"probe-61 mark-a: ($what)"
    exit 1
}

# One door call, complete-wrapped (probe-39's shape). A clap reject of
# the mark verb is the version-skew class: fail loudly naming it.
def door [argv: list<string>]: nothing -> any {
    let bin = ($env.FABRO_BIN? | default 'fabro')
    let res = (do { ^$bin ...$argv } | complete)
    let err = ($res.stderr | str trim)
    let skew = ($err | str contains 'unrecognized subcommand') or ($err | str contains 'unexpected argument')
    if $skew and $res.exit_code != 0 {
        fail $"the pinned CLI predates the mark verb — pin the toolchain \(the probe-35/37 skew class\): ($err | str substring 0..240)"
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

    # (a) the first mark on a pending field
    let a = (door ['run' 'mark' $target 'closable=enabled' '--json' '--server' $sock])
    if $a.exit_code != 0 {
        fail $"leg a: the first mark on a pending target refused: ($a.stderr | str trim | str substring 0..240)"
    }
    let a_rec = (try { $a.stdout | from json } catch { null })
    if ($a_rec | get -o verdict) != 'enabled' {
        fail $"leg a: the mark answer lost its verdict: ($a.stdout | str trim | str substring 0..240)"
    }
    print $"leg a: first mark ok — ($target) closable=enabled by ($a_rec | get -o by_run | default 'writer')"

    # (b) THE CORE PIN: the same-value re-mark is 409 verdict_settled
    let b = (door ['run' 'mark' $target 'closable=enabled' '--json' '--server' $sock])
    if $b.exit_code == 0 {
        fail 'leg b: the SAME-VALUE re-mark SUCCEEDED — a settled field accepted a write (the pre-#2172 last-write-wins door is back)'
    }
    let b_err = (($b.stderr | str trim) + ' ' + ($b.stdout | str trim))
    if not (($b_err | str contains 'verdict_settled') or ($b_err | str contains 'settled at')) {
        fail $"leg b: the re-mark refused, but NOT by the transition table: ($b_err | str substring 0..240)"
    }
    print 'leg b: the same-value re-mark is refused 409 verdict_settled'

    # (d1) `verified` on `closable`: the grammar refusal. Two surfaces
    # carry it — the toolchain CLI's own validated-mark teaching
    # ("verified is not a verdict — the verdicts are enabled, refused,
    # and parked"; the sandbox pin's binary) and the door's 400
    # teaching ("... a merge-field verdict ... closable takes enabled,
    # refused, or parked"). Either refusal pins the grammar; accept
    # both, require the refusal itself.
    let d1 = (door ['run' 'mark' $target 'closable=verified' '--json' '--server' $sock])
    if $d1.exit_code == 0 {
        fail 'leg d1: `verified` accepted on `closable` — the merge-verdict grammar is gone'
    }
    let d1_err = (($d1.stderr | str trim) + ' ' + ($d1.stdout | str trim))
    if not (($d1_err | str contains 'is not a verdict') or ($d1_err | str contains 'merge-field verdict') or ($d1_err | str contains 'takes enabled, refused, or parked')) {
        fail $"leg d1: the refusal is not the verified teaching: ($d1_err | str substring 0..240)"
    }
    print 'leg d1: verified-on-closable is the grammar teaching'

    # (d2) `merge` is not this writer's declared field (the declaration
    # names closable only); the grant check fires before the transition
    # read.
    let d2 = (door ['run' 'mark' $target 'merge=enabled' '--json' '--server' $sock])
    if $d2.exit_code == 0 {
        fail 'leg d2: an UNDECLARED field was accepted — the writer declaration is not the allowlist'
    }
    let d2_err = (($d2.stderr | str trim) + ' ' + ($d2.stdout | str trim))
    if not (($d2_err | str contains 'verdict_fields') or ($d2_err | str contains 'field_not_owned')) {
        fail $"leg d2: the refusal is not the declaration teaching: ($d2_err | str substring 0..240)"
    }
    print 'leg d2: the undeclared field is the 403 declaration teaching'

    # (d3) an unknown target run: the refusal. Two surfaces — the
    # toolchain CLI resolves the selector client-side ("No run found
    # matching ... tried run ID prefix and workflow name"; the sandbox
    # pin's binary) and the door's own projection 404. Either pins the
    # unknown-target refusal; require the refusal itself.
    let d3 = (door ['run' 'mark' '01M0000000000000000000000' 'closable=enabled' '--json' '--server' $sock])
    if $d3.exit_code == 0 {
        fail 'leg d3: a mark on an unknown run SUCCEEDED'
    }
    let d3_err = (($d3.stderr | str trim) + ' ' + ($d3.stdout | str trim))
    if not (($d3_err | str contains 'No run found') or ($d3_err | str contains 'not found') or ($d3_err | str contains '404')) {
        fail $"leg d3: the refusal is not the unknown-run teaching: ($d3_err | str substring 0..240)"
    }
    print 'leg d3: the unknown target is refused (client resolution or the door 404)'
    print 'probe-61 mark-a: legs a/b/d pinned'
}
