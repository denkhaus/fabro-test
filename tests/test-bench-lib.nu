#!/usr/bin/env nu
# Bench adapter library interface test: the gh pr-list shape normalization
# against recorded fixtures. The drift class it pins: some gh builds answer
# a bare record for limit 1, others an array — three copies normalized it,
# the fourth (land.nu:80) parsed raw until the adapter library claimed it.
# Pure helpers only: no network, no fabro server, no gh binary.
use ../scripts/lib/bench.nu

def main [] {
    let array_form = "[{\"number\": 7, \"url\": \"https://example/pr/7\"}]"
    let record_form = '{"number": 7, "url": "https://example/pr/7"}'
    let empty_form = ''
    let garbage_form = 'not json at all'

    let array_norm = (bench gh-pr-normalize $array_form)
    let record_norm = (bench gh-pr-normalize $record_form)
    let empty_norm = (bench gh-pr-normalize $empty_form)
    let garbage_norm = (bench gh-pr-normalize $garbage_form)

    # is-cold-create-timeout fixtures (work#1988): ONLY the fabro client's
    # request-budget bail opens the cold-cook tolerance door — real create
    # failures (the warning banner the 200-char window used to show, an
    # auth refusal, empty stderr) never carry the phrase.
    let cold_bare = 'server request timed out after 30s'
    let cold_wrapped = "Error: server request timed out after 30s\n\nRun with --help"
    let banner_form = "2026-12-06 WARNING: project.toml admission warning\nError: run create failed"
    let auth_form = 'error: Authentication required'
    let connect_form = 'error: connect refused 127.0.0.1:32276'

    let cold_bare_hit = (bench is-cold-create-timeout $cold_bare)
    let cold_wrapped_hit = (bench is-cold-create-timeout $cold_wrapped)
    let banner_miss = (bench is-cold-create-timeout $banner_form)
    let auth_miss = (bench is-cold-create-timeout $auth_form)
    let connect_miss = (bench is-cold-create-timeout $connect_form)
    let empty_miss = (bench is-cold-create-timeout '')

    let checks = [
        ($array_norm == [{number: 7, url: "https://example/pr/7"}])
        ($record_norm == [{number: 7, url: "https://example/pr/7"}])
        ($empty_norm == [])
        ($garbage_norm == [])
        $cold_bare_hit
        $cold_wrapped_hit
        (not $banner_miss)
        (not $auth_miss)
        (not $connect_miss)
        (not $empty_miss)
    ]
    if ($checks | any {|c| not $c}) {
        print -e $"test-bench-lib: normalization fixture mismatch — array=($array_norm | to json -r) record=($record_norm | to json -r) empty=($empty_norm | to json -r) garbage=($garbage_norm | to json -r) cold=($cold_bare_hit)/($cold_wrapped_hit) banner=($banner_miss) auth=($auth_miss) connect=($connect_miss) empty=($empty_miss)"
        exit 1
    }
    print 'test-bench-lib: gh-pr-normalize fixtures ok (record wrapped, array passed, empty and garbage tolerated); is-cold-create-timeout fixtures ok (bail phrase hits bare and wrapped, banner/auth/connect/empty stay loud)'

    # stream-tail (work#1988): the failure window prefers the LAST stderr
    # lines — an early banner (the project.toml admission WARNING class) must
    # not hide the late error line (the fork.49 window's 30s timeout verdict).
    let banner = ('WARNING: project.toml admission note, the long banner the old head window showed — ' + (0..239 | each {|_| 'x' } | str join ''))
    let banner_then_error = ($banner + "\nerror: server request timed out after 30s")
    let tail = (bench stream-tail $banner_then_error)
    let short = (bench stream-tail '  error: small failure  ')
    let tail_checks = [
        ($tail | str contains 'server request timed out after 30s')
        # the old head window of the same input misses the error — the
        # property whose loss cost the diagnosis round
        (not (($banner_then_error | str substring 0..200) | str contains 'server request timed out'))
        (($tail | str length) <= 200)
        ($short == 'error: small failure')
    ]
    if ($tail_checks | any {|c| not $c}) {
        print -e $"test-bench-lib: stream-tail fixture mismatch — tail=($tail | to json -r) short=($short | to json -r)"
        exit 1
    }
    print 'test-bench-lib: stream-tail fixtures ok (error line shown over the banner, 200-char budget kept, short input trimmed)'
}
