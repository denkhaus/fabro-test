#!/usr/bin/env nu
# Parse-check every nu script in the repo. nu-check is the authority:
# `nu --ide-check` (what the bench workflow used before sprint 89) exits
# 0 even on a parse-broken file — the CI gate never gated anything
# (found by the work#1320 session retro's deliberate red arm). This
# script also replaces that loop in the workflow.

const PATTERNS = ['bench/*.nu' 'tests/*.nu' 'scripts/*.nu' '.fabro/workflows/*/scripts/*.nu']

def main []: nothing -> nothing {
    let files = ($PATTERNS | each {|pattern| glob $pattern } | flatten | sort)
    mut failed = false
    mut exempt = []
    for file in $files {
        let head = (open --raw $file | lines | first 3 | str join "\n")
        if ($head | str contains 'lint-nu: exempt') {
            $exempt = ($exempt | append $file)
            continue
        }
        if (nu-check $file) {
            continue
        }
        print -e $"($file): does not parse"
        $failed = true
    }
    if $failed {
        exit 1
    }
    for file in $exempt {
        print -e $"lint-nu: exempt ($file) \(header marker)"
    }
    # The trunk-branch guard's wiring pin (retro sprint 107, K2 — the
    # working-tree disarm class observed live 2026-12-04 in THIS repo):
    # lefthook reads the WORKING-TREE config, so a local lefthook.yml
    # edit deletes the guard silently and the disarmed commit never runs
    # the guard itself — this sibling check carries the tamper evidence
    # instead. Fail closed.
    let cfg = (open --raw lefthook.yml)
    if (not ($cfg | str contains 'trunk-branch:')) or (not ($cfg | str contains 'scripts/guards/trunk-branch.nu')) {
        print -e 'lint-nu: the trunk-branch guard is UNWIRED — lefthook.yml lost its trunk-branch pre-commit block (a working-tree edit disarms the guard silently; retro sprint 107 K2). Restore it: git checkout HEAD -- lefthook.yml. Or remove it deliberately here AND in scripts/guards/trunk-branch.nu, stating the decision.'
        exit 1
    }
    print $"lint-nu: ($files | length) nu scripts parse"
}
