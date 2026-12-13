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

    let checks = [
        ($array_norm == [{number: 7, url: "https://example/pr/7"}])
        ($record_norm == [{number: 7, url: "https://example/pr/7"}])
        ($empty_norm == [])
        ($garbage_norm == [])
    ]
    if ($checks | any {|c| not $c}) {
        print -e $"test-bench-lib: normalization fixture mismatch — array=($array_norm | to json -r) record=($record_norm | to json -r) empty=($empty_norm | to json -r) garbage=($garbage_norm | to json -r)"
        exit 1
    }
    print 'test-bench-lib: gh-pr-normalize fixtures ok (record wrapped, array passed, empty and garbage tolerated)'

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
