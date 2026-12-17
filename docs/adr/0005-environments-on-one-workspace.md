# ADR-0005: Environments on one workspace (Free Edition)

**Status:** Accepted (with an upgrade path) · **Date:** 2026-12-16

## Context
Free Edition allows one workspace and one metastore. Best practice is a separate workspace per environment.

## Decision
Use catalog-level isolation (`*_dev`, `*_prod`) inside one workspace, with bundle targets mapping to catalog suffixes. Production deployments run as a service principal from CI, and humans get read-only grants on `*_prod`.

## Upgrade path (paid workspace)
- Separate dev and prod workspaces attached to the same regional metastore.
- Workspace-catalog bindings: `*_prod` is bound only to the prod workspace.
- Separate managed storage locations per catalog.
- Account-level Terraform for metastore assignment, groups and service principals.

The upgrade path is designed in [ADR-0007](0007-enterprise-network-and-keys.md) and coded in `terraform/account`.

## Consequences
- (+) Fully demonstrable for free.
- (-) Compute and the workspace admin boundary are shared across environments. That is acceptable for a demo, and we name it explicitly as a deviation.
