#!/usr/bin/env nu
# probe-64 (denkhaus/work#2167/#2168, fabro PRs #962/#964): the
# SAME-PASS release poll. The state under test: a TERMINAL run still
# holding its claim (run ends are claim-blind, work#1774's
# hold-until-adjudication) gets a `merge=refused` verdict from this
# run's writer (the declaration is the allowlist), and the reconciler's
# acceptance-fold release arm releases the claim IN THE SAME PASS —
# store-side, regardless of tracker availability (the dark-forge
# posture, PR #964; pre-#962 the release lagged a pass behind the
# verdict). PASS_INTERVAL is 30s (the reconciler's declared heartbeat).
# The field is MERGE, not closable: the landed acceptance fold releases
# only on MergeRefused/ClosedUnlanded — a refused closable deliberately
# holds the claim for the adjudicator (pinned by test), so a closable
# refusal can never drive this arm.
#   1. the ledger carries the target's claim (held post-terminal);
#   2. this run marks the target closable=refused;
#   3. the claim is GONE within the poll budget (5 reconciler passes).
# The claim read rides the channel CLI's `work claims` (the bare array
# the host scripts parse). stdin: the terminal scratch target run id.

def fail [what: string]: nothing -> nothing {
    print -e $"probe-64 release-poll: ($what)"
    exit 1
}

# One door call, complete-wrapped (probe-39's shape).
def door [argv: list<string>]: nothing -> any {
    let bin = ($env.FABRO_BIN? | default 'fabro')
    let res = (do { ^$bin ...$argv } | complete)
    let err = ($res.stderr | str trim)
    let skew = ($err | str contains 'unrecognized subcommand') or ($err | str contains 'unexpected argument')
    if $skew and $res.exit_code != 0 {
        fail $"the pinned CLI predates the claims/mark verbs — pin the toolchain \(the probe-35/37 skew class\): ($err | str substring 0..240)"
    }
    $res
}

# The target's live claim, or null: `work claims --json` answers the
# BARE array (the shape drift probe-39's record-of lesson guards on the
# record doors; this door is an array by contract) whose elements are
# the OpenAPI WIRE form — camelCase keys (claimId, runId, itemKey,
# lane, projectId, grantedAt, updatedAt, state), not the snake_case
# ledger columns. The --server seat
# is the WORK FACADE level (the claims verb carries no verb-level
# --server on the sandbox pin).
def claim-of [sock: string, target: string]: nothing -> any {
    let c = (door ['work' '--server' $sock 'claims' '--project' 'fabro-proof' '--json'])
    if $c.exit_code != 0 {
        print -e $"probe-64 claims door refused \(exit ($c.exit_code)\): ($c.stderr | str trim | str substring 0..200)"
        return null
    }
    let parsed = (try { $c.stdout | from json } catch {
        print -e $"probe-64 claims read: unparseable json: ($c.stdout | str substring 0..160)"
        null
    })
    let kind = ($parsed | describe)
    # nu parses a JSON array of homogeneous records as a `table`, a ragged
    # or empty one as a `list` — both are the claims array; only a record
    # (the wrapped {data: ...} shape) is the drift the guard refuses.
    if ($kind | is-not-empty) and ($kind !~ '^(list|table)') {
        print -e $"probe-64 claims read: shape is ($kind), not a claims array — head: ($c.stdout | str substring 0..160)"
        return null
    }
    let matches = ($parsed | where {|claim| (($claim | get -o runId | default '') == $target) })
    if ($matches | is-empty) {
        let keys = ($parsed | first | default {} | columns | str join ',')
        print -e $"probe-64 claims read: ($parsed | length) live claim\(s\), none matches runId=($target) — first claim's wire keys: ($keys)"
    }
    $matches | first | default null
}

def main []: nothing -> nothing {
    let target = (^cat | str trim)
    if not ($target | str starts-with '01M') {
        fail $"the target run id from the targets stage is malformed: ($target)"
    }
    let sock = ($env.FABRO_SERVER? | default '')
    if ($sock | is-empty) { fail 'FABRO_SERVER is not set — the channel mount did not run' }

    # 1. the held claim must be on the ledger (the target ended — the
    # claim survives the run end, the hold-until-adjudication posture).
    mut held: any = null
    let hold_deadline = ((date now) + 60sec)
    while (date now) < $hold_deadline {
        sleep 5sec
        $held = (claim-of $sock $target)
        if $held != null { break }
    }
    if $held == null {
        fail $"the target ($target) holds no claim on the ledger — the p1 target was not granted, or the claim released early \(the hold-until-adjudication posture is gone\)"
    }
    print $"ledger: ($target) holds ($held | get -o itemKey | default '?') with state ($held | get -o state | default '?')"

    # 2. the writer marks the target refused (the declaration's MERGE
    # field; the transition table takes the first mark on a pending
    # field; the fold releases on MergeRefused — see the header).
    let m = (door ['run' 'mark' $target 'merge=refused' '--json' '--server' $sock])
    if $m.exit_code != 0 {
        fail $"the refused mark failed: ($m.stderr | str trim | str substring 0..240)"
    }
    let t_mark = (date now)
    print $"mark: ($target) closable=refused — polling the ledger for the same-pass release"

    # 3. the claim must be GONE within the poll budget (5 reconciler
    # passes at the declared 30s heartbeat).
    mut gone_at: any = null
    let release_deadline = ($t_mark + 150sec)
    while (date now) < $release_deadline {
        sleep 5sec
        if (claim-of $sock $target) == null {
            $gone_at = (date now)
            break
        }
    }
    if $gone_at == null {
        fail $"the claim of ($target) is STILL HELD 150s after the refused verdict — the same-pass release is broken \(the pre-#962 lag is back, or the reconciler stopped ticking\)"
    }
    let latency = ((($gone_at | into int) - ($t_mark | into int)) / 1_000_000_000 | math round --precision 1)
    print $"release: the claim of ($target) left the ledger ($latency)s after the refused verdict — one reconciler pass is 30s"
    print 'probe-64 release-poll: the same-pass release pinned'
}
