#!/usr/bin/env nu
# probe-48 (denkhaus/work#1775, fabro PR #737): the observation surface
# carries THREE categories — painpoint, note and deferred. This probe
# records one record of each category through the script-stage door and
# reads them back through the feed, once per category and once whole.
#
# The triager's sweep reads the feed once per category and fails its
# stage on a failed read; a binary that does not know `deferred` killed
# every triager slot on 2026-11-29. A sandbox CLI that predates the
# category announces itself here instead of at the triager.
#
# The per-category COUNTS on the run (the runs list) are asserted by the
# workbench post-check of this probe (facet 49): the script cannot read
# the run's counts through the CLI, the workbench reads them from the
# wire once the run is terminal.

def fail [what: string]: nothing -> nothing {
    print -e $"observation-categories-probe: ($what)"
    exit 1
}

export def feed [bin: string, sock: string, run_id: string, category: string]: nothing -> any {
    let argv = (if ($category | is-empty) {
        [$bin 'observation' '--server' $sock 'feed' '--run-id' $run_id '--json']
    } else {
        [$bin 'observation' '--server' $sock 'feed' '--run-id' $run_id '--category' $category '--json']
    })
    (do { ^$argv.0 ...($argv | skip 1) } | complete)
}

# The records of THIS run the feed returned, as (category, text) pairs.
export def own [res: any, run_id: string]: nothing -> list<any> {
    let parsed = (try { $res.stdout | from json } catch { null })
    if not ($parsed | describe | str starts-with 'record') { return [] }
    $parsed | get -o observations | default [] | where run_id == $run_id | select category text
}

def main []: nothing -> nothing {
    let sock = ($env.FABRO_SERVER? | default '')
    if ($sock | is-empty) { fail 'FABRO_SERVER is not set — the channel mount did not run' }
    let run_id = ($env.FABRO_RUN_ID? | default '')
    if ($run_id | is-empty) { fail 'FABRO_RUN_ID is not set — the engine does not bind the stage identity' }
    let bin = ($env.FABRO_BIN? | default 'fabro')

    # One text per category, unique to this run: the feed is global, the
    # filter on the run id is what makes the read exact.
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

    # The feed serves each category by name: exactly this run's record.
    for category in [painpoint note deferred] {
        let res = (feed $bin $sock $run_id $category)
        if $res.exit_code != 0 {
            print -e ($res.stderr | str trim | str substring 0..400)
            fail $"feed read of the ($category) category failed (rc ($res.exit_code))"
        }
        let rows = (own $res $run_id)
        let want = ($texts | get $category)
        if (($rows | length) != 1) or (($rows.0.text? | default '') != $want) or (($rows.0.category? | default '') != $category) {
            fail $"the ($category) read returned ($rows | to json -r), wanted exactly the record ($want)"
        }
        print $"feed ($category): ($rows | length) record"
    }

    # The whole feed of this run carries the three, each under its name.
    let res = (feed $bin $sock $run_id '')
    let rows = (own $res $run_id)
    let categories = ($rows | get category | sort)
    if $res.exit_code != 0 or (($rows | length) != 3) or ($categories != [deferred note painpoint]) {
        fail $"the whole feed of this run read ($rows | to json -r), wanted one record per category"
    }
    print 'probe-48: ok — painpoint, note and deferred record and read back by name'
}
