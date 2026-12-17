# ADR-0002: Catalog per domain per environment

**Status:** Accepted · **Date:** 2026-12-16

## Context
Unity Catalog offers a three-level namespace (catalog.schema.table). We must decide which level separates **domains** (mobility, health, exchange, ops) and **environments** (dev, prod).

## Options
1. One catalog per environment, with a schema per domain (`dev.health_silver`).
2. One catalog per domain, with a schema per environment (`health.dev_silver`).
3. **One catalog per domain per environment** (`health_dev.silver`).

## Decision
Option 3. The catalog is the strongest isolation unit in UC: it carries ownership, managed storage location, workspace bindings and (with ABAC) policies. Health needs a different owner, storage and policy set from mobility, and prod needs to be bindable to a prod-only workspace.

## Consequences
- (+) Ownership and blast radius are clear. `health_prod` can be bound to a single workspace and its own storage account.
- (+) Promotion is a variable change (`catalog_suffix`), not a code change.
- (-) More catalogs to manage. This is mitigated by Terraform modules.
- (-) Cross-domain queries need fully qualified names, which is deliberate friction.
