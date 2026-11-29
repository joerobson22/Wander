# Repeating activities are stored as rules, not copies

A repeating activity is kept once, as its rule (which days, until when), plus a list of days that were changed or removed on their own. Each day's chip is worked out from the rule when the timetable is drawn. We picked this over saving a copy per day because activities can repeat up to a year ahead, and "this and future days" edits become one change to the rule instead of hundreds of copies.

## Consequences

- Editing "this and future days" ends the old rule the day before and starts a new activity from that day, so past days keep what they were.
- Progress and "done" ticks are stored per activity per day, keyed by date, not on the activity itself.
