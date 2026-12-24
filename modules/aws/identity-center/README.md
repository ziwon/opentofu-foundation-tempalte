# aws/identity-center

Core module that turns a list of grants into IAM Identity Center permission sets, groups,
and account assignments. It finds the organization instance in the provider's region and
fails if it does not find exactly one.

**Verification status.** Plans and mocked tests are checked offline. This module has not
yet run against a live instance.

| Input | Rule |
| --- | --- |
| `accounts` | Account IDs by short name. Two names must not share one ID |
| `permission_sets` | `name` of at most 32 characters, `session_duration` from `PT1H` to `PT12H`, managed policies, and an optional inline policy |
| `grants` | One `permission_set`, one `group` or `user`, and the `accounts` it applies to |
| `create_groups` | `true` creates the granted groups. `false` looks up groups that SCIM syncs |

Users must already exist. The module manages neither users nor group membership.
The `assignments` output lists who gets which permission set in which account.

An organization has one instance, and permission set names are unique in it. Give each
deployment its own names when more than one manages the instance.

`stacks/aws/identity/identity-center` calls it as `module "identity_center"`.

Run plan-only mocked checks with `tofu init -backend=false` and `tofu test`.
