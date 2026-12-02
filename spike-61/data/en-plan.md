---
title: Migration plan for the billing service
status: draft
owner: platform team
---

# Migration plan

This plan moves the **billing service** from the old queue to the new event bus. It was written by an AI agent and has *not* been reviewed yet.

> Read the rollback section before you approve anything.

## Steps

1. Freeze deploys with `make freeze` and tell the on-call engineer.
2. Run the migration script in **dry-run mode** and compare the row counts.
3. Switch the `BILLING_BUS` flag to `events` for 5% of traffic.
   - Watch the error rate on the [billing dashboard](https://example.com/dash) for ten minutes.
   - If it stays under 0.1%, go to 50%, then to 100%.
4. Delete the old queue after one week.

## Checklist

- [x] Back up the `invoices` table
- [ ] Update the runbook in `docs/runbook.md`
- [ ] Ask finance to check the totals for March

## Risks

| Risk | Likelihood | What we do about it |
| --- | :---: | --- |
| Duplicate invoices | Low | The consumer is idempotent; see `handle_invoice()` |
| Slow replay of old events | Medium | Replay at night, in batches of 500 |
| The flag is cached for too long | High | Restart the workers after each change |

## Rollback

Set the flag back and restart the workers:

```bash
# This comment must stay in English
export BILLING_BUS=queue
make restart-workers
```

Then post in the incident channel. Nothing is lost: events that arrived in the meantime are replayed from the bus when you switch again.
