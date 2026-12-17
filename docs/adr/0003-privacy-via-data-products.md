# ADR-0003: Privacy via data products, not shared PHI

**Status:** Accepted · **Date:** 2026-12-16

## Context
Analysts want to join health outcomes with mobility data. Giving them row-level PHI access, even masked, widens the audit scope and re-identification risk.

## Options
1. Grant analysts masked access to `health_*.silver`.
2. Build analyst views in the health catalog.
3. **Publish k-anonymous, zone-level data products into a separate `exchange` catalog**, with a contract and a fail-mode expectation.

## Decision
Option 3. Analysts never get a grant on any `health_*` object. The health team owns the product and its contract, and suppression (k >= 11) is enforced by the pipeline itself, so a bad cell blocks publication instead of leaking.

## Consequences
- (+) PHI blast radius is limited to the health team and audited readers.
- (+) Products can be shared externally with Delta Sharing without extra review.
- (-) Analysts lose row-level flexibility, and new questions need a product change. This is the right trade-off for regulated data.
