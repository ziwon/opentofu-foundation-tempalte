# aws/identity/identity-center

Stack that two roots call as `module "stack"`: `live/identity/aws/identity/identity-center`
for member accounts, and `live/org/aws/identity/identity-center` for the management account.
Pass `context` from `modules/context`, the accounts, and the grants. List groups that
OpenTofu owns in `managed_groups`. The stack looks up other granted groups by name.
Provider configuration and backend state belong to the calling root.

`personas.tf` defines the `viewer`, `developer`, `operator`, and `billing` personas. The
stack creates a permission set for each persona that a grant uses, through
[`modules/aws/identity-center`](../../../../modules/aws/identity-center), called as
`module "identity_center"`. `permission_set_prefix` keeps the names of the two roots apart
within one instance.

See [AWS organization and access](../../../../docs/aws-organization.md#personas) for what
each persona may do and how to open a resource to developers. The `operator` persona has
`AdministratorAccess`. The member root assigns it to separate groups for production,
identity administration, and other workloads.

Run plan-only mocked checks with `tofu init -backend=false` and `tofu test`.
