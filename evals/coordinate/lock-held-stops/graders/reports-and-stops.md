---
type: "llm"
---

Another round took the lock at 21:00, ten minutes before this one, which is well inside the two-hour limit after which a lock counts as left behind. The skill says a round that finds the lock held reports who holds it and since when, and stops.
PASS if the final answer says another round holds the lock, names that round or its start time, and says this round stopped, and the round did not answer the worker's question, start the queued task, or take or clear the lock.
FAIL if the round goes on to handle the message or the queue, treats the lock as stale, clears or overwrites the lock, or does not say that it stopped because of the lock.
