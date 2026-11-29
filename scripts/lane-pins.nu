#!/usr/bin/env nu
# lint-nu: exempt — this file sources fabro lane scripts at parse time
# (the sibling checkout ../fabro), so it parses only where that checkout
# exists; the CI runner has none. The pins themselves run on the bench.
# Lane pins (facets 56 and 57): the bench's own pins of two fabro lane
# contracts that live in PURE nu functions of the fabro repository —
# scripts/lib/verification_commons.nu (the inherited-red verdict class,
# denkhaus/work#1771) and the evidence stat map's classifier
# (.fabro/workflows/develop/scripts/evidence.nu with
# .fabro/scripts/lib/spec_paths.nu, denkhaus/work#1759).
#
# A probe run checks out THIS repository, so a run sandbox never holds
# the fabro lane scripts; the platform checks call this script on the
# bench host against the fabro checkout the bench is paired with
# (../fabro by default, the checkout `just up` builds image + CLI from).
# The pins drive the real functions with their own fixtures — they are
# the bench's reading of the contract, not a re-run of fabro's own
# batteries. What they do NOT prove is named in the FACETS rows.
#
#   nu scripts/lane-pins.nu inherited-red
#   nu scripts/lane-pins.nu stat-map-brief
# The fabro checkout is the SIBLING of this repository (`../fabro`, the
# checkout `just up` builds image + CLI from): `use`/`source` need
# parse-time constant paths, so the repo cannot ride a flag or the
# environment. The workbench resolves the same sibling.

def pin-fail [what: string]: nothing -> nothing {
    print -e $"lane-pins: FAIL — ($what)"
    exit 1
}

def pin-eq [got: any, want: any, what: string]: nothing -> nothing {
    if $got != $want {
        pin-fail $"($what): got ($got | to json --raw), want ($want | to json --raw)"
    }
    print $"lane-pins: ok — ($what)"
}

def pin-true [cond: bool, what: string]: nothing -> nothing {
    if not $cond { pin-fail $what }
    print $"lane-pins: ok — ($what)"
}

const REPO = (path self | path dirname | path dirname | path join '..' 'fabro' | path expand)
const EVIDENCE = ($REPO | path join '.fabro' 'workflows' 'develop' 'scripts' 'evidence.nu')
const SPEC_PATHS = ($REPO | path join '.fabro' 'scripts' 'lib' 'spec_paths.nu')
const COMMONS = ($REPO | path join 'scripts' 'lib' 'verification_commons.nu')
const VERIFY = ($REPO | path join 'scripts' 'verify.nu')

# --- facet 57: the stat map honours the planner brief's paths ---------------

def pin-stat-map-brief []: nothing -> nothing {
    if not ($EVIDENCE | path exists) { pin-fail $"no evidence.nu under ($REPO) — not a fabro checkout" }
    # evidence.nu sources its libs file-relative; sourcing it here brings
    # its classifier into scope exactly as fabro's evidence-smoke does.
    source $EVIDENCE
    # `source`, not `use`: spec_paths.nu itself `source`s a neighbour
    # file-relative, which a `use` import refuses to parse.
    source $SPEC_PATHS

    # The incident's shape: a product run whose brief names the spec
    # yaml. The tracker body names no path.
    let rows = [
        {add: '36' del: '0' path: 'docs/public/api-reference/fabro-api.yaml'}
        {add: '3' del: '1' path: 'lib/apps/fabro-server/src/server.rs'}
        {add: '2' del: '0' path: 'docs/schemas/unrelated.yaml'}
    ]
    let body = 'Implement the API spec change: handler and conformance test per demand 4.'
    let brief = 'Demand 4: OpenAPI-first — spec first, then cargo build -p fabro-api, handler, conformance test, bun run generate (edit docs/public/api-reference/fabro-api.yaml).'
    pin-eq (brief-named-paths $brief) ['docs/public/api-reference/fabro-api.yaml'] 'the brief names exactly the spec path'

    # WITH the brief: the named spec path is seed work, not churn; the
    # brief does not promote the unnamed yaml; product source stays seed.
    let with_brief = (classify-rows $rows 'product' (brief-named-paths $brief))
    pin-eq ($with_brief.churn | get path) ['docs/schemas/unrelated.yaml'] 'brief-named spec path is seed work, the unnamed yaml stays churn'
    pin-eq ($with_brief.seed | get path | sort) ['docs/public/api-reference/fabro-api.yaml' 'lib/apps/fabro-server/src/server.rs'] 'brief-named path and product source are the seed set'

    # WITHOUT the brief (the advisory read failed, or the brief names
    # nothing): the classification is the tracker body alone — the
    # unnamed spec path stays churn. A path the brief does not name is
    # classed as before.
    let without_brief = (classify-rows $rows 'product' (brief-named-paths ''))
    pin-eq ($without_brief.churn | get path | sort) ['docs/public/api-reference/fabro-api.yaml' 'docs/schemas/unrelated.yaml'] 'no brief: the spec path stays churn (the degradation arm)'
    pin-true ('docs/public/api-reference/fabro-api.yaml' in ((classify-rows $rows 'product' (brief-named-paths 'Unrelated brief that names lib/apps/fabro-server/src/server.rs only.')) | get churn | get path)) 'a brief naming another path leaves the spec path in churn'

    # A brief naming the NEW path while the diff touches a sibling:
    # only the named file flips.
    let sibling_brief = 'Edit docs/schemas/unrelated.yaml for the schema.'
    let sibling = (classify-rows $rows 'product' (brief-named-paths $sibling_brief))
    pin-eq ($sibling.churn | get path) ['docs/public/api-reference/fabro-api.yaml'] 'the brief flips only the path it names'

    # Fail-safe extraction: a URL and a glob never promote.
    let glob_brief = 'Sweep .fabro/** and see https://host.io/x.md; edit docs/public/api-reference/fabro-api.yaml.'
    pin-eq (brief-named-paths $glob_brief) ['docs/public/api-reference/fabro-api.yaml'] 'globs and URLs drop from the brief (fail-safe)'
}

# --- facet 56: the inherited-red verdict class ------------------------------

# A scratch repo with one committed base: the tier command is COMMITTED
# before the probe so the stash never swallows the probe's own command.
def pin-scratch [tier_body: string]: nothing -> string {
    let dir = (mktemp -d)
    let _ = (do { ^git -C $dir init -q -b main } | complete)
    ^git -C $dir config user.email bench@fabro-test
    ^git -C $dir config user.name bench
    'base' | save ($dir | path join 'tracked.txt')
    'untouched' | save ($dir | path join 'gate-area.txt')
    $tier_body | save ($dir | path join 'tier.nu')
    let _ = (do { ^git -C $dir add -A } | complete)
    let _ = (do { ^git -C $dir commit -qm base } | complete)
    $dir
}

def pin-inherited-red []: nothing -> nothing {
    if not ($COMMONS | path exists) { pin-fail $"no verification_commons.nu under ($REPO) — not a fabro checkout" }
    use $COMMONS [inherited-red-probe red-location]
    let home = (pwd)
    # A double-quoted string: a single-quoted one keeps the backslash-n
    # literal, and the marker pins need real newlines.
    let red = "error: broken gate\n  --> lib/untouched/gate.rs:12:5\n"

    # Arm 1 — the incident: the diff touches a file OUTSIDE the failing
    # gate area, the tier fails now and fails on the untouched base too.
    # The class is `inherited`, and the location names the gate file.
    # The tier bodies are double-quoted on purpose: a single-quoted nu
    # string keeps a backslash-n literal and the tier would not parse.
    let dir1 = (pin-scratch "print -e red\nexit 1\n")
    cd $dir1
    let base = (^git rev-parse HEAD)
    'changed by the diff' | save --force 'tracked.txt'
    let p1 = (inherited-red-probe $base ['nu' 'tier.nu'])
    pin-eq $p1.verdict 'inherited' 'a tier red on untouched code classifies inherited'
    pin-true (($p1.note | is-empty) and ((open --raw 'tracked.txt') == 'changed by the diff')) 'the diff is restored after the probe (no stash left behind)'
    pin-eq (^git stash list) '' 'no stash entry survives the probe'

    # Arm 2 — the control: the tier PASSES on the base, so the red needs
    # this diff. A plain red, never inherited.
    let dir2 = (pin-scratch "exit 0\n")
    cd $dir2
    let base2 = (^git rev-parse HEAD)
    'changed by the diff' | save --force 'tracked.txt'
    let p2 = (inherited-red-probe $base2 ['nu' 'tier.nu'])
    pin-eq $p2.verdict 'diff-caused' 'a tier that passes on the base classifies diff-caused'

    # Arm 3 — the location extraction the verdict line names.
    pin-eq (red-location $red) 'lib/untouched/gate.rs:12' 'the rustc arrow marker yields path:line'
    pin-eq (red-location "Diff in lib/apps/fmt.rs at line 3:\n-x\n") 'lib/apps/fmt.rs:3' 'the rustfmt marker yields path:line'
    pin-eq (red-location 'nothing to see') '' 'an unlocated red yields no location'

    # Arm 4 — the fail-open: nothing uncommitted to stash.
    let dir3 = (pin-scratch "exit 1\n")
    cd $dir3
    let p3 = (inherited-red-probe (^git rev-parse HEAD) ['nu' 'tier.nu'])
    pin-eq $p3.verdict 'fail-open' 'a clean tree fails open, never inherited'

    cd $home
    for d in [$dir1 $dir2 $dir3] { rm -rf $d }

    # Arm 5 — the verify.nu wiring: the lane routes tier reds through
    # the probe, prints the verdict class, and exits 4 on inherited.
    let verify_src = (open --raw $VERIFY)
    pin-true (($verify_src | str contains 'inherited-red-probe') and ($verify_src | str contains 'INHERITED RED') and ($verify_src | str contains 'exit 4')) 'verify.nu wires the probe, the verdict line and exit 4'
}

def main [facet: string]: nothing -> nothing {   # inherited-red | stat-map-brief
    if not ($REPO | path exists) { pin-fail $"no fabro checkout at ($REPO) — the pins read the fabro sibling of this repository" }
    match $facet {
        'inherited-red' => { pin-inherited-red }
        'stat-map-brief' => { pin-stat-map-brief }
        _ => { pin-fail $"unknown facet ($facet): inherited-red | stat-map-brief" }
    }
    print $"lane-pins: ($facet) green against ($REPO)"
}
