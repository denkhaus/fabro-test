#!/usr/bin/env nu
# probe-46 (ADR-0052, denkhaus/work#1716 step 3): the declared half of
# the merge door's authorization, against the live server.
#
# THIS probe run's workflow declares `[run.grants] merge = true`, so the
# merge door must let the run PAST the grant check. The target run id is
# syntactically valid and does not exist, so the door then refuses on
# the target — nothing is merged. The refusal must NOT be the grant
# teaching: that proves the door reads the declaration, never the
# workflow's name (probe-40 is the other half: no declaration, refused).

def fail [what: string]: nothing -> nothing {
    print -e $"declared-grant-probe: ($what)"
    exit 1
}

def door [argv: list<string>]: nothing -> any {
    let bin = ($env.FABRO_BIN? | default 'fabro')
    (do { ^$bin ...$argv } | complete)
}

def main []: nothing -> nothing {
    let sock = ($env.FABRO_SERVER? | default '')
    if ($sock | is-empty) { fail 'FABRO_SERVER is not set — the channel mount did not run' }

    let merge = (door [run 'merge' '01M5844J1FDDPR0BE000000000' '--server' $sock])
    if $merge.exit_code == 0 {
        fail 'a missing target run must NOT merge — the door accepted a run id that does not exist'
    }
    let err = ($merge.stderr | str trim)
    if ($err | str contains '[run.grants]') {
        fail $"the door refused on the grant although this workflow declares it: ($err | str substring 0..240)"
    }
    print $"declared grant: the door passed the grant check and refused on the target: ($err | str substring 0..160)"
    print 'probe-46: ok — the declared merge grant is honored'
}
