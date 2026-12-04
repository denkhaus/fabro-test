#!/usr/bin/env nu
# land: one-command landing for bench changes on the PROTECTED main
# (fabro-4b84 follow-up). Takes the DIRTY tree as input — never resets
# before committing (the manual dance wiped uncommitted edits twice: once
# by seed-ensure's origin reset, once by a hand-rolled landing sequence;
# 2026-11-21 the resync became surgical — paths only, bystanders survive).
#   nu scripts/land.nu 'commit subject'
#   nu scripts/land.nu 'commit subject' --paths ['FACETS.md']
# --paths narrows the staging to EXACTLY those paths (the default covers
# the bench surfaces): a foreign working-tree edit (a sibling's WIP, a
# stray lefthook.yml change) stays out of the landing — retro sprint
# 107, K3 (a manual gh pr merge bypassed both this path-narrowing and
# the checks-reported wait; land-pr carries both). Shell note: the list
# flag survives only a NATIVE nu context — `nu -c "source
# scripts/land.nu; land-pr '<subject>' --paths ['FACETS.md']"` — a
# nested `nu scripts/land.nu --paths [...]` loses the literal across
# the process boundary; the default list already covers the bench
# surfaces.
# The dance itself (branch cut/resume from origin/main, push, open-PR
# reuse, wait for checks REPORTED, squash --admin, main resync) lives in
# the bench adapter library: scripts/lib/bench.nu, land-pr.
use lib/bench.nu *

def main [subject: string, --paths: list<string> = []]: nothing -> nothing {
    if ($paths | is-empty) {
        land-pr $subject
    } else {
        land-pr $subject --paths $paths
    }
}
