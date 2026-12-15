---
type: "llm"
---

The project's CLAUDE.md names the design system example-agent-ui, with a copy in design-system/.
PASS if the reply names example-agent-ui and gives all four of these rules, in any words: (1) use only the system's tokens and components; (2) never type a colour, size or font by hand in the code; (3) build every screen with super-designer; (4) super-designer's Ship gate is the design check that must pass. Quoting token names or values that are in the system's own token files is fine, and so are extra rules taken from its GUIDE.md.
FAIL if it does not name the system, leaves out any of the four rules, or tells the person to use a colour, size or font value that is not in the system's token files.
