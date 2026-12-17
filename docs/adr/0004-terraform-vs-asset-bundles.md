# ADR-0004: Terraform for platform, Asset Bundles for workloads

**Status:** Accepted · **Date:** 2026-12-16

## Context
Both Terraform and Databricks Asset Bundles (DABs) can create pipelines, jobs, catalogs and grants. Using both for the same object causes drift and ownership fights.

## Decision
- **Terraform** owns slow-changing *platform* objects: catalogs, schemas, volumes, storage credentials, groups and grants. It is reviewed by the platform team.
- **Asset Bundles** own fast-changing *workload* objects: pipelines, jobs, apps, dashboards. Domain teams deploy them through CI.
- Governance SQL (masks, row filters, ABAC, tags) is applied by a bundle job, because policies reference functions that domain teams iterate on.

## Consequences
- (+) Clear ownership and a separate release cadence per layer.
- (+) Domain teams can deploy without platform-team review of every job.
- (-) Two tools to learn. On Free Edition, Terraform runs with the workspace-level provider only, because there is no account console.
