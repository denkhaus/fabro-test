# fabro-test workbench — nu only, no bash scripts (user directive 2026-09-25)

default:
    @just --list

# One mini integration run (seed loop). Optional goal text names a seed.
run goal="":
    nu scripts/run-mini.nu {{goal}}

# Publish bridge for a finished run: snapshot push + PR + automerge + link.
publish rid:
    nu scripts/publish-bridge.nu {{rid}}

# Land dirty workbench script changes on protected main (PR dance, one command).
land subject:
    nu scripts/land.nu {{quote(subject)}}

# Validate every workflow graph (full admission incl. @-file refs).
validate target="":
    @nu scripts/validate_workflows.nu {{target}}

# Parse-check every nu script (the CI gate's local mirror — the sprint-89
# facet burned five drive rounds on parse errors a pre-drive check catches).
lint-nu:
    nu scripts/lint-nu.nu

# ONE probe without the full bench (no board clean, no mini/publish).
#   just probe probe-03-tools           # default expect from the workbench table
#   just probe probe-09-envelope-deny   # expects failed (envelope violation)
#   just probe mini                     # seed loop WITHOUT publish bridge
#   just probe probe-01-schema failed   # override expect
# Exit 1 on red. Known-red: probe-03-tools (fabro-1a41), probe-06-guards (fabro-51ad).
# CAVEAT: targeted drives are SERIALIZED — one drive at a time. Every
# drive sweeps the board at start (workbench.nu clean-runs), and that
# sweep deletes in-flight runs: a parallel drive's live runs would be
# swept out from under it (the 2026-12-12 sweep-at-start wiring).
probe name expect="":
    nu scripts/workbench.nu probe {{name}} {{ if expect != "" { "--expect " + expect } else { "" } }}

# Targeted multi-probe drive (no board clean between probes; sweeps at
# start, exactly once — the WORKBENCH_ONLY wiring, one executor).
#   just probes probe-61-verdict-transition,probe-62-merger-worklist-fold
# Same serialization caveat as `probe`: one drive at a time.
probes names:
    WORKBENCH_ONLY={{names}} nu scripts/workbench.nu

# List available probe workflows.
probes:
    @nu -c 'ls .fabro/workflows | get name | to text'

# THE workbench: after every upstream merge. All probes + platform checks
# + mini integration with publish. Red/green table; red -> exit 1.
# Self-logging (2026-11-10, the recurring tail-capture lesson): the full
# table and every probe line land in .workbench-last.log regardless of how
# the caller captured stdout — a lost table cost a full 15-minute rerun
# twice (fork.31, fork.33). Red rounds KEEP their table (5098a6c
# semantics, restored 2026-11-21: the &&/|| rm deleted exactly the
# captured red table); the guard's exit-3 refusal moves nothing.
# Refusal exits (2 server guard, 3 compositional gate) rotate NOTHING —
# the compositional guard reads .workbench-last.log's mtime, so a
# refusing round must never rewrite that file (work#1602: a refusal
# round faked a fresh full bench and wedged the next window's gate).
workbench:
    @bash -c 'set -o pipefail; nu scripts/workbench.nu | tee .workbench-current.log'; rc=$?; if [ $rc -eq 1 ]; then mv -f .workbench-current.log .workbench-red-$(date +'%m%d-%H%M%S').log; elif [ $rc -eq 0 ]; then mv -f .workbench-current.log .workbench-last.log; fi; exit $rc

# The deliberate full bench (the compositional guard's explicit door).
bench-full:
    FULL_BENCH=1 nu scripts/workbench.nu | tee .workbench-last.log
