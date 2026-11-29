#!/usr/bin/env nu
# probe-55 (denkhaus/work#1760): the seed stage of the run-self diff
# facet. It writes a payload file so the stage checkpoint carries a
# NON-EMPTY diff — the diff door the reader stage asks about must have
# something to return. The foreign run selector rides a file, never the
# prompt: prompts carry no run ids (the prompt-lint rule).

def main []: nothing -> nothing {
    'probe-55 checkpoint payload' | save 'probe-55-payload.txt'
    mkdir .probe-55
    # A syntactically valid run id that names no run of this server: the
    # reader asks for ITS diffs and must be refused on the scope.
    '01M5844J1FDDPR0BE000000000' | save '.probe-55/foreign-run-id'
    print 'probe-55 seed: payload written, foreign selector staged'
}
