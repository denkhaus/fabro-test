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
}
