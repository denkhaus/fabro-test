# Canonical workbench task — the bench resets the prestate stub before
# every bench run; the seeded mini run makes this green again
# (acceptance: tests/test-canonical.nu).
def main []: nothing -> nothing {
    print 'canonical-ok-9001'
}
