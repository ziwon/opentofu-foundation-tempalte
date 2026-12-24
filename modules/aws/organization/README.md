# aws/organization

Core module that owns an AWS organization: its organizational units, member accounts,
trusted services, delegated administrators, and service control policies. Use credentials
for the management account. Create the organization with all features and import it
before the first plan.

**Verification status.** Plans and mocked tests are checked offline. This module has not
yet run against a live organization.

| Input | Rule |
| --- | --- |
| `organizational_units` | `<name>` or `<parent>/<name>`. List every parent too |
| `accounts` | A distinct `email` per account and a listed `organizational_unit`. `name` defaults to the key |
| `delegated_administrators` | Optional. Maps a service principal to an `accounts` key |
| `additional_policy_types` | Policy types to keep or enable. The module always enables `SERVICE_CONTROL_POLICY` |
| `service_access_principals` | Optional further trusted services. IAM and delegated services are always included |
| `service_control_policies` | Optional policies and the unit paths they attach to |

The module reads the organization's enabled policy types and trusted services at plan
time. The plan fails if the configuration omits any of them. For an intentional removal,
first disable the policy type in AWS Organizations or turn off trusted access through
the integrated service. Remove the entry from the input and run a fresh plan.

The module centralizes root access, which leaves new member accounts without root
credentials.

The organization and its accounts use `prevent_destroy`. Without it, removing an account
from `accounts` would detach the account from the organization but would not close it.

`stacks/aws/organization/core` calls it as `module "organization"`.

Run plan-only mocked checks with `tofu init -backend=false` and `tofu test`.
