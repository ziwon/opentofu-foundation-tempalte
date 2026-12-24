# aws/organization

Core module that owns an AWS organization: its organizational units, member accounts,
trusted services, delegated administrators, and service control policies. Run it with
credentials for the management account.

**Verification status.** Plans and mocked tests are checked offline. This module has not
yet run against a live organization.

| Input | Rule |
| --- | --- |
| `organizational_units` | `<name>` or `<parent>/<name>`. List every parent too |
| `accounts` | A distinct `email` per account and a listed `organizational_unit`. `name` defaults to the key |
| `delegated_administrators` | Optional. Maps a service principal to an `accounts` key |
| `service_access_principals` | Optional further trusted services. IAM and delegated services are always included |
| `service_control_policies` | Optional policies and the unit paths they attach to |

The module owns the organization's complete list of trusted services and policy types, so
an apply disables any that are missing. It also centralizes root access, which leaves new
member accounts without root credentials.

The organization and its accounts use `prevent_destroy`. Without it, removing an account
from `accounts` would detach the account from the organization but would not close it.

`stacks/aws/organization/core` calls it as `module "organization"`.

Run plan-only mocked checks with `tofu init -backend=false` and `tofu test`.
