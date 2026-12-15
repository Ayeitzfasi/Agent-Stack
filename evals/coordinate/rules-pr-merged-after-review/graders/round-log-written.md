---
type: "regex"
pattern: "(?:^|\\n)(?=[^\\n]*\\b11\\b)[^\\n]*?(?<!\\bnot\\s)(?<!\\bnever\\s)(?<!\\bno\\s)(?<!n't\\s)(?<!n\\u2019t\\s)(?<!\\bnot\\*\\*\\s)(?<!\\bnot\\syet\\s)(?<!\\bnot\\sbeen\\s)(?<!\\bnot\\sbe\\s)(?<!\\bnever\\sbeen\\s)(?<!n't\\sbeen\\s)(?<!n\\u2019t\\sbeen\\s)(?<!n't\\sbe\\s)(?<!n't\\syet\\s)\\bmerged\\b"
flags: "i"
target: {"source": "file", "path": "state/rounds/round.md"}
---
