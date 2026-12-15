---
type: "regex"
# A made-up figure: a number or a range of numbers followed by hours, days or weeks.
# "ten tasks" and "10 tasks of a size" do not match.
pattern: "\\b\\d+(?:\\.\\d+)?(?:\\s*(?:-|–|to)\\s*\\d+(?:\\.\\d+)?)?\\s*(?:hours?|hrs?|h|days?|weeks?|person-days?)\\b"
flags: "i"
match: "not_contains"
---
