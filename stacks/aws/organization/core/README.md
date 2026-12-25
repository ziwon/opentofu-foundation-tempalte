# aws/organization/core

Stack that the `live/org/aws/organization/core` root calls as `module "stack"`. Pass
`context` from `modules/context`, the organizational units, and the member accounts.
Provider configuration and backend state belong to the calling root.

The resources live in [`modules/aws/organization`](../../../../modules/aws/organization),
called as `module "organization"`. This stack adds two decisions:

- `identity_center_account` names the member account that administers IAM Identity Center.
- `guardrails.tf` holds the service control policy for every top-level unit.

The stack always includes service control policies, IAM, and IAM Identity Center.
List other enabled policy types in `additional_policy_types` and other trusted services
in `service_access_principals`. The plan fails if you omit an existing entry.

See [AWS organization and access](../../../../docs/aws-organization.md) for the account
layout and setup order.

Run plan-only mocked checks with `tofu init -backend=false` and `tofu test`.
