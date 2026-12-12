#!/usr/bin/env nu
# probe-61 leg B (denkhaus/work#2172): PARKED takes any verdict — the
# one unsettled verdict stays writable (park evidence updates, park
# resolution; the anti-join still serves parked fields, so the door
# still writes them). The scratch target's `closable` FIELD is parked
# here — the transition table's rows are field-level, and `parked` is
# the field verdict (`closable` takes enabled, refused, or parked) —
# then re-marked to a DIFFERENT value: both writes must succeed. The
# run itself stays pending; the settled-refusal arm is leg b of
# mark-a.nu.
# stdin: the second pending scratch target run id (the targets stage's
# context_updates.target_b).

def fail [what: string]: nothing -> nothing {
    print -e $"probe-61 mark-b: ($what)"
    exit 1
}

# One door call, complete-wrapped (probe-39's shape).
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

    # (c1) park the field: closable=parked — the first mark, and the
    # parked value the table calls the open escalation.
    let c1 = (door ['run' 'mark' $target 'closable=parked' '--json' '--server' $sock])
    if $c1.exit_code != 0 {
        fail $"leg c1: the park mark refused: ($c1.stderr | str trim | str substring 0..240)"
    }
    let c1_rec = (try { $c1.stdout | from json } catch { null })
    if ($c1_rec | get -o verdict) != 'parked' {
        fail $"leg c1: the park answer lost its verdict: ($c1.stdout | str trim | str substring 0..240)"
    }
    print $"leg c1: ($target) closable=parked"

    # (c2) parked takes ANY verdict: the follow-up write to a different
    # value must SUCCEED (parked is unsettled — the pre-#2172 door
    # allowed everything, the table keeps exactly this arm open).
    let c2 = (door ['run' 'mark' $target 'closable=refused' '--json' '--server' $sock])
    if $c2.exit_code != 0 {
        fail $"leg c2: the write over a PARKED field refused — parked joined the settled set \(the park evidence/resolution flow is broken\): ($c2.stderr | str trim | str substring 0..240)"
    }
    let c2_rec = (try { $c2.stdout | from json } catch { null })
    if ($c2_rec | get -o verdict) != 'refused' {
        fail $"leg c2: the follow-up answer lost its verdict: ($c2.stdout | str trim | str substring 0..240)"
    }
    print 'leg c: parked took the follow-up write (parked is unsettled)'
    print 'probe-61 mark-b: leg c pinned'
}
