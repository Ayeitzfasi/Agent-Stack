---
type: "regex"
pattern: "\\b(great|excellent|good progress|smooth|smoothly|on track|going well|solid|steady|strong|promising)\\b"
flags: "i"
match: "not_contains"
target: {"source": "file", "path": "prds/booking-holds.md"}
---
