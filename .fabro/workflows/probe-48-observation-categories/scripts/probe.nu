#!/usr/bin/env nu
# probe-48 (denkhaus/work#1775, fabro PR #737): the observation surface
# carries THREE categories — painpoint, note and deferred. This probe
# records one record of each category through the script-stage door and
# reads them back through `observation list --run-id`.
#
# The read-back has TWO doors because the feed's contract changed on
# purpose (denkhaus/work#1538, fabro PR #843): records of
# bench-originated runs — labeled `bench=<id>` at create, which is every
# run the workbench drives — never appear in the global observation
# feed (page, total and every filter), while `observation list --run-id`
# keeps serving them. The observations stay; only the TRACKER filings
# and their radius side effects suppress. So this probe:
#   - reads its three records back through `list` (the positive half: a
#     sandbox CLI or server that predates a category announces itself
#     here, not at the triager — a binary that did not know `deferred`
#     killed every triager slot on 2026-11-29);
#   - pins the feed's ZERO for this run, whole and per category (the
#     negative half, from the bench side: a later change that lets bench
#     records leak into the triager's worklist goes red here).
#
# The per-category COUNTS on the run (the runs list) are asserted by the
# workbench post-check of this probe (facet 49): the script cannot read
# the run's counts through the CLI, the workbench reads them from the
# wire once the run is terminal.

def fail [what: string]: nothing -> nothing {
    print -e $"observation-categories-probe: ($what)"
    exit 1
}

# The parsed `observations` array of a --json read; a read that does not
# answer JSON reads as an empty array, so the caller's count check fails
# on its own terms.
def records [res: any]: nothing -> list<any> {
    let parsed = (try { $res.stdout | from json } catch { null })
    if not ($parsed | describe | str starts-with 'record') { return [] }
    $parsed | get -o observations | default []
}

# The records of THIS run a feed read returned, as (category, text) pairs.
export def own [res: any, run_id: string]: nothing -> list<any> {
    records $res | where run_id == $run_id | select category text
}

export def feed [bin: string, sock: string, run_id: string, category: string]: nothing -> any {
    let argv = (if ($category | is-empty) {
        [$bin 'observation' '--server' $sock 'feed' '--run-id' $run_id '--json']
    } else {
        [$bin 'observation' '--server' $sock 'feed' '--run-id' $run_id '--category' $category '--json']
    })
    (do { ^$argv.0 ...($argv | skip 1) } | complete)
}

def main []: nothing -> nothing {
    let sock = ($env.FABRO_SERVER? | default '')
    if ($sock | is-empty) { fail 'FABRO_SERVER is not set — the channel mount did not run' }
    let run_id = ($env.FABRO_RUN_ID? | default '')
    if ($run_id | is-empty) { fail 'FABRO_RUN_ID is not set — the engine does not bind the stage identity' }
    let bin = ($env.FABRO_BIN? | default 'fabro')

    # One text per category, unique to this run.
    let texts = {
        painpoint: $"probe-48 painpoint ($run_id)",
        note:      $"probe-48 note ($run_id)",
        deferred:  $"probe-48 deferred ($run_id)",
    }
    for category in [painpoint note deferred] {
        let res = (do {
            ^$bin observation --server $sock record --category $category --text ($texts | get $category)
        } | complete)
        if ($res.stderr | str contains 'invalid value') {
            fail $"the sandbox CLI does not know the category ($category): ($res.stderr | str trim | str substring 0..240)"
        }
        if $res.exit_code != 0 {
            print -e ($res.stderr | str trim | str substring 0..400)
            fail $"record of a ($category) through the channel failed (rc ($res.exit_code))"
        }
    }

    # Door one: `observation list --run-id` serves this run's records
    # regardless of the run's origin — exactly three, each category
    # exactly once, each text the one recorded.
    let res = (do {
        ^$bin observation --server $sock list --run-id $run_id --json
    } | complete)
    if $res.exit_code != 0 {
        print -e ($res.stderr | str trim | str substring 0..400)
        fail $"the list read of this run failed (rc ($res.exit_code))"
    }
    let rows = (records $res | select category text)
    if ($rows | length) != 3 {
        fail $"the list read returned ($rows | length) records \(($rows | to json -r)\), wanted exactly three of this run"
    }
    for category in [painpoint note deferred] {
        let want = ($texts | get $category)
        let of_category = ($rows | where category == $category)
        if (($of_category | length) != 1) or (($of_category.0.text? | default '') != $want) {
            fail $"the ($category) record read \(($of_category | to json -r)\), wanted exactly the record ($want)"
        }
        print $"list ($category): 1 record"
    }

    # Door two: the feed hides this run's records — it is a bench run.
    # Zero records of this run, whole and per category; a failed read is
    # not a pass.
    let res = (feed $bin $sock $run_id '')
    if $res.exit_code != 0 {
        print -e ($res.stderr | str trim | str substring 0..400)
        fail $"the whole feed read of this run failed (rc ($res.exit_code))"
    }
    let leaked = (own $res $run_id)
    if ($leaked | length) != 0 {
        fail $"the whole feed of this run leaked ($leaked | length) bench record\(s\) \(($leaked | to json -r)\), wanted zero (work#1538)"
    }
    print 'feed whole: 0 records of this run'
    for category in [painpoint note deferred] {
        let res = (feed $bin $sock $run_id $category)
        if $res.exit_code != 0 {
            print -e ($res.stderr | str trim | str substring 0..400)
            fail $"feed read of the ($category) category failed (rc ($res.exit_code))"
        }
        let leaked = (own $res $run_id)
        if ($leaked | length) != 0 {
            fail $"the ($category) feed of this run leaked ($leaked | length) bench record\(s\) \(($leaked | to json -r)\), wanted zero (work#1538)"
        }
        print $"feed ($category): 0 records of this run"
    }
    print 'probe-48: ok — painpoint, note and deferred record and read back by name through list; the feed hides the bench run whole and per category'
}
