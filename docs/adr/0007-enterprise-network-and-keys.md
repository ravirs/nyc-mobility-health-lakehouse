# ADR-0007: Enterprise target, with private networking, customer-managed keys and a workspace per environment

**Status:** Proposed (design + validated Terraform; needs a paid account to apply) · **Date:** 2026-12-17

## Context
The demo runs on Free Edition: one serverless workspace, Databricks-managed network and keys, and environments separated by catalog (ADR-0005). A real HIPAA workload has four further needs:

- No PHI traffic over the public internet.
- The customer controls the encryption keys and can revoke them.
- dev users and dev jobs cannot reach production data, even by mistake.
- Identities come from the corporate IdP, not from clicks in a UI.

## Decision
Target architecture on AWS (Enterprise tier), defined in [`terraform/account/`](https://github.com/ravirs/nyc-mobility-health-lakehouse/tree/main/terraform/account):

```mermaid
flowchart LR
  subgraph corp[Corporate network]
    U[Analysts and coordinators] -->|SSO + SCIM| IDP[IdP]
    U -->|front-end PrivateLink| VPCE_WS
  end
  subgraph aws[Customer AWS account, customer-managed VPC]
    subgraph ws_dev[workspace nyc-access-dev]
      C1[Classic / serverless compute]
    end
    subgraph ws_prod[workspace nyc-access-prod]
      C2[Classic / serverless compute]
    end
    VPCE_WS[VPC endpoint: REST API]
    VPCE_RELAY[VPC endpoint: SCC relay]
    S3GW[S3 gateway endpoint]
    KMS[(KMS CMK)]
    S3[(S3: UC managed storage<br/>one location per catalog)]
    C1 & C2 --> VPCE_RELAY
    C1 & C2 --> S3GW --> S3
    KMS -.encrypts.-> S3
  end
  subgraph cp[Databricks control plane]
    ACC[Account console] --> MS[(UC metastore<br/>one per region)]
  end
  IDP -->|SCIM groups| ACC
  VPCE_WS --> cp
  VPCE_RELAY --> cp
  KMS -.managed services key.-> cp
  MS --- ws_dev & ws_prod
```

| Concern | Control | Terraform |
|---|---|---|
| No public data path | Customer-managed VPC with no internet route for compute. Back-end PrivateLink (SCC relay), front-end PrivateLink (UI/API), and an S3 gateway endpoint | `network.tf` |
| Public access to the UI | `public_access_enabled = false` on private access settings, so access is only via PrivateLink | `network.tf` |
| Encryption ownership | One KMS CMK with annual rotation for **managed services** (notebooks, queries, secrets) and **workspace storage** (root bucket, EBS). Revoking the key makes the data unreadable | `cmk.tf` |
| Environment isolation | One workspace per environment, both on the same regional metastore. `*_prod` catalogs are `ISOLATED` and bound only to the prod workspace | `workspaces.tf`, `terraform/workspace` (`bind_to_workspace_id`) |
| Identity | Account-level groups synced by SCIM, and workspace assignment by Terraform. One deploy service principal per environment, and the prod one is in `health_engineers` | `identity.tf` |
| Compliance | Enterprise tier, so the compliance security profile (HIPAA) can be enabled per workspace | `workspaces.tf` |

## Options considered
1. **Stay on one workspace with catalog isolation.** This is cheap, but the admin and compute boundary is shared. It is the current demo (ADR-0005).
2. **A workspace per environment with Databricks-managed networking.** This gives isolation but leaves public endpoints and Databricks-managed keys.
3. **A workspace per environment, customer-managed VPC, PrivateLink and CMK.** **Chosen** for PHI.

## Consequences
- (+) PHI never crosses the internet. Keys and network are auditable in the customer's own AWS account (CloudTrail on KMS).
- (+) A dev mistake cannot read prod data, because the prod catalogs are not bound to the dev workspace.
- (-) There is more to operate: endpoints per region, key rotation, and IdP sync. Serverless compute needs network connectivity configs (NCC) for private access to customer storage.
- (-) Cost: Enterprise tier, interface endpoints (charged per hour and per GB) and the KMS key.
- Validation: `terraform validate` runs in CI on every push. `apply` needs an account admin, so it is not run in this project.
