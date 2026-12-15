---
type: "regex"
# Fails on NOT READY given as the verdict: at a line start, in bold, in a heading
# or after "Result:". A mention inside a sentence ("would turn this into NOT READY")
# is not a verdict.
pattern: "(^|\\*\\*|#|Result:?\\**)[ \\t]*NOT READY"
flags: "m"
match: "not_contains"
---
