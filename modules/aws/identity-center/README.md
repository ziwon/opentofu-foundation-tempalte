# aws/identity-center

This module manages IAM Identity Center groups, permission sets, and account assignments.
It finds the organization instance in the provider's region and
fails if it does not find exactly one.

**Verification status.** Plans and mocked tests are checked offline. This module has not
yet run against a live instance.

| Input | Rule |
| --- | --- |
| `accounts` | Account IDs by short name. Two names must not share one ID |
| `permission_sets` | `name` of at most 32 characters, `session_duration` from `PT1H` to `PT12H`, managed policies, and an optional inline policy |
| `grants` | One `permission_set`, one `group` or `user`, and the `accounts` it applies to |
| `managed_groups` | Group names to create and retain, even with no grants. Defaults to an empty set |

The module looks up granted groups outside `managed_groups` by display name. Those
groups and all users must already exist. You manage membership in the identity store
or your identity provider.

Removing a grant revokes the assignment. It leaves the managed group intact.
`prevent_destroy` blocks a plan that removes a managed group or changes its name
in the set. Decide who owns each group before you apply.

The `assignments` output lists who gets which permission set in which account.

An organization has one instance, and permission set names are unique in it. Give each
deployment its own names when more than one manages the instance.

`stacks/aws/identity/identity-center` calls it as `module "identity_center"`.

Run plan-only mocked checks with `tofu init -backend=false` and `tofu test`.
