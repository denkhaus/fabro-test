#!/usr/bin/env nu
# probe-52 (denkhaus/work#1778, the adjudicator batch): the CREATE half
# of the facet — this run's graph carries `x.batch_size=2` on its own
# stage node, so a started run proves the engine admitted the attribute
# (an unknown x.* name refuses the create, fabro-70af; probe-11 pins that
# refusal). The stage then reads the declared value back off the graph
# in the workspace: the number the adjudicator's fast path would cut a
# queue by is the number in the graph, nothing else.
#
# NOT driven here: the cut itself (at most x.batch_size packets, the
# queue keeps the rest) — fabro's battery-registered fast-path smoke
# pins it on the pure function; the refusal of a zero value is the
# workbench platform check `P1 the engine vocabulary accepts x.batch_size`
# (workbench.nu), run through the bench SERVER's own binary.

def fail [what: string]: nothing -> nothing {
    print -e $"batch-size-probe: ($what)"
    exit 1
}

def main []: nothing -> nothing {
    const GRAPH = '.fabro/workflows/probe-52-batch-size/workflow.fabro'
    if not ($GRAPH | path exists) { fail $"($GRAPH) is not in the workspace" }
    let text = (open --raw $GRAPH)
    let hits = ($text | parse --regex 'x\.batch_size=(?<size>\d+)')
    if ($hits | is-empty) { fail 'the graph declares no x.batch_size' }
    let size = ($hits.0.size | into int)
    if $size != 2 { fail $"expected x.batch_size=2 in the graph, read ($size)" }
    print $"batch size: the admitted graph carries x.batch_size=($size)"
    print 'probe-52: ok — the engine admitted a graph with x.batch_size'
}
