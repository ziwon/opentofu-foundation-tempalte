# AWS organization and access

This guide sets up one AWS account per environment and decides who can reach each one.
Skip it if you deploy to a single account.

**Verification status.** Plans, mocked tests, and rendered policies are checked offline,
and policy actions and condition keys were compared with the AWS service reference.
Nothing here has run against a live organization yet. Creating accounts is slow to undo,
so try it with a test organization first.

## Accounts and environments

An environment under `live/` maps to one account, one CLI profile, and one state bucket.

| Environment | Account | What it owns |
| --- | --- | --- |
| `org` | Management account | The organization, organizational units, member accounts, guardrails, and access to the management account itself |
| `identity` | Member, `Infrastructure` | Groups, permission sets, and access to every member account |
| `shared` | Member, `Infrastructure` | What several environments use: CI runners, Atlantis, VPN, image registries, the parent DNS zone |
| `dev`, `stage` | Members, `Workloads/NonProd` | One environment's workloads |
| `prod` | Member, `Workloads/Prod` | Production workloads |
| none | `security`, `log-archive` in `Security` | Empty accounts reserved for security tooling and central logs |

`org` and `identity` have roots. `shared` is an account without roots until you
[copy one](adding-stacks.md#add-an-environment). Remove the accounts you do not want from
`live/org/aws/organization/core/terraform.tfvars.json` before the first apply.

### Keep `org` apart from shared services

Service control policies never apply to the management account, and its administrators can
enter every member account. A CI server or VPN there would expose the whole organization,
so shared services get their own account. The environment is called `shared` and not `mgmt`
because AWS already calls the `org` account the management account.

`identity` is separate from `shared` for a similar reason. Whoever administers IAM Identity
Center can grant themselves access to any member account. If it lived in `shared`, every
operator who maintains Atlantis could do that. Treat `identity` as sensitively as `org`.

### There is no `global` environment

IAM, Route 53, and CloudFront are global services, but each resource still belongs to one
account. Ask who owns the resource:

- One environment uses it, such as its GitHub OIDC provider: that environment.
- Several environments use it, such as the parent DNS zone: `shared`.
- It decides who can enter accounts: `identity`, or `org` for the management account.

A `global` environment is useful only when several environments share one account. In that
case let one root own the account-wide resource, as `create_oidc_provider` does.

For several regions or countries, name environments `prod-kr` and `prod-us`, and give each
its own entry in `accounts`.

## Personas

`stacks/aws/identity/identity-center/personas.tf` defines what each kind of user may do.

| Persona | For | Permissions | Session |
| --- | --- | --- | --- |
| `viewer` | Onboarding, support, audit | `ViewOnlyAccess`: names and settings, including S3 object names, but no contents | 8 hours |
| `developer` | Engineers who work with EC2, RDS, and S3 | `viewer`, plus the instances, databases, and buckets that you open to developers | 4 hours |
| `operator` | People who run OpenTofu | `AdministratorAccess` | 1 hour |
| `billing` | Finance | `Billing`: costs, budgets, invoices, payment methods | 1 hour |

`grants` in each identity root maps personas to people and accounts:

| Who | Access | Root |
| --- | --- | --- |
| `aws-viewers` | `viewer` in dev and stage | `identity` |
| `aws-developers` | `developer` in dev and stage, `viewer` in prod | `identity` |
| `aws-operators` | `operator` in shared, dev, stage, and prod | `identity` |
| `aws-identity-admins` | `operator` in identity | `identity` |
| Named users | `operator` or `billing` in the management account | `org` |

Management account access has its own root and `Org` permission sets because a delegated
administrator cannot manage them. It names users, not groups, because the delegated
administrator can change the members of any group.
[AWS recommends both](https://docs.aws.amazon.com/singlesignon/latest/userguide/delegated-admin.html).

> **Operators are administrators.** The `operator` persona has `AdministratorAccess` in
> every account that `grants` gives it, including prod by default. OpenTofu creates IAM
> roles, and anyone who can create a role with any policy can already become an
> administrator, so a narrower policy would only look safer.

What limits operators is the account list, the one-hour session, and the guardrails. Keep
the group small. Once trusted automation applies prod, change the prod grant from `operator`
to `viewer`.

### Open a resource to developers

Developers can view every service. Beyond viewing, they reach three, and only where you
allow it:

| Service | What developers can do | How you allow it |
| --- | --- | --- |
| EC2 | Open a shell or a port-forwarding tunnel through Session Manager | Tag the instance `access = "developer"` |
| RDS | Log in with IAM authentication | Create a database user named `developer` |
| S3 | List, read, write, and delete objects | Tag the bucket and its KMS key `access = "developer"` |
| VPC | View only. Private addresses are reached through an EC2 tunnel | Nothing to do |

**EC2.** The instance needs the SSM agent. A shell can use everything the instance's role
allows, and a tunnel can reach everything its security group allows, so keep both small on
marked instances.

**RDS.** Turn on IAM database authentication, then give the user only the privileges you
want, for example with `GRANT rds_iam TO developer` in PostgreSQL. A private database
also needs a marked instance to tunnel through:

```sh
aws ssm start-session --target INSTANCE_ID \
  --document-name AWS-StartPortForwardingSessionToRemoteHost \
  --parameters '{"host":["DB_ENDPOINT"],"portNumber":["5432"],"localPortNumber":["5432"]}'
aws rds generate-db-auth-token --hostname DB_ENDPOINT --port 5432 --username developer
```

**S3.** Add the tag in the `terraform.tfvars.json` of a `storage/bucket` root. It reaches
both the bucket and its key:

```json
"tags": { "access": "developer" }
```

S3 matches bucket tags only when attribute-based access control is on. The `storage/bucket`
stack turns it on, and the state bucket leaves it off, so a tag cannot open state.
Developers cannot remove old object versions.

To cover another service, add a statement to the `developer` persona.

## Guardrails

`stacks/aws/organization/core/guardrails.tf` attaches one service control policy to every
top-level organizational unit. Member accounts cannot:

- leave the organization,
- act as the root user, except in `sts:AssumeRoot` sessions from the management account,
- create IAM users, access keys, or console passwords.

The organization also centralizes root access, so new member accounts have no root password.

## Set it up

Steps 1 to 3 happen once in the AWS console. IAM Identity Center cannot be enabled for an
organization through its API, and only the root user can turn on billing access.

1. In the management account, create the organization with all features. Then enable
   IAM Identity Center for the organization in the region you want to keep. Changing that
   region later means deleting the instance.
2. Create your own user there, register MFA, and give it a temporary permission set with
   `AdministratorAccess` in the management account.
3. As the root user, turn on **IAM user and role access to Billing information** on the
   Account page. Without it the `billing` persona sees nothing. Register MFA for root.
4. Create state storage for `org`. Set `aws_account_id` in the three `live/org` roots, copy
   `.env.aws.org.example` to `.env.aws.org`, set its profile, and follow
   [bootstrap](bootstrap.md) for `org/aws/bootstrap/state`. Copy the `backend_config`
   values into the `backend.tf` of the other two roots.
5. Set the account emails in `organization/core`, import the organization, and apply:

   ```sh
   just use aws.org
   just init organization core
   AWS_PROFILE=YOUR_PROFILE tofu -chdir=live/org/aws/organization/core import \
     module.stack.module.organization.aws_organizations_organization.this ORGANIZATION_ID
   just plan organization core
   just apply organization core
   just output organization core
   ```

6. Create the billing user in IAM Identity Center, set the usernames in
   `live/org/aws/identity/identity-center`, and apply it. Sign in with `OrgOperator`,
   then delete the temporary permission set from step 2.
7. Set the account IDs from step 5 in the two `live/identity` roots. For the first apply,
   enter the account through the role that AWS Organizations created in it:

   ```ini
   [profile identity-first-apply]
   role_arn = arn:aws:iam::IDENTITY_ACCOUNT_ID:role/OrganizationAccountAccessRole
   source_profile = YOUR_ORG_OPERATOR_PROFILE
   region = us-east-1
   ```

   Use it in `.env.aws.identity`, bootstrap `identity/aws/bootstrap/state`, then apply
   `identity/aws/identity/identity-center`.
8. Add people to the new groups. Switch `.env.aws.identity` to the `Operator` permission
   set of the identity account, and remove the profile from step 7.
9. Set each environment's `aws_account_id`, create a context per environment, and continue
   with [cloud setup](cloud-setup.md#aws). [Granted](../integrations/granted/README.md)
   can write the profiles for you.

### Adopt an existing organization

Import instead of creating, and read the first plan closely:

- Import each account with
  `'module.stack.module.organization.aws_organizations_account.this["dev"]' ACCOUNT_ID`.
  Its name, email, and unit must match, or the plan changes or moves it.
- List every service with trusted access in `service_access_principals`. The root owns the
  complete list, so an apply turns off services that are missing.
- The root enables only service control policies. Add other policy types you use to
  `modules/aws/organization` first.
- The guardrails stop IAM users from getting new access keys. Move accounts that still
  depend on IAM users into the managed units after you have replaced those users.

### Use an identity provider

With SCIM from Google Workspace, Entra ID, or Okta, set `create_groups` to `false` and put
the synced group names in `grants`. Decide before the first apply. Switching later deletes
the groups this root created, along with their members.

The template never manages users or group membership, which keeps names and emails out of
Git. The exception is the short list of management account usernames in `live/org`.

## Day-to-day changes

| Change | Where |
| --- | --- |
| Give someone access | Add them to a group in IAM Identity Center or your identity provider |
| Give a group access to an account | `grants` in `live/identity/aws/identity/identity-center` |
| Change what a persona may do | `personas.tf` |
| Add an account | `accounts` in `live/org/aws/organization/core`, then `accounts` in the identity root |
| Close an account | Remove `prevent_destroy` in a reviewed change. Removal detaches the account and does not close it |

Atlantis leaves out `org` and `identity` unless you name them, because it runs plan-stage
code from pull requests. Apply them from a workstation after review.
`.github/CODEOWNERS` covers their paths.

## What you still need to add

- **Emergency access.** If IAM Identity Center is unavailable, nobody can sign in. The root
  user cannot assume roles. Keep one IAM user with hardware MFA in the management account
  that may assume `OrganizationAccountAccessRole`, and alert on every use.
- **Central logging and detection.** An organization CloudTrail, AWS Config, GuardDuty, and
  Security Hub belong in `log-archive` and `security`.
- **Region limits and stricter prod policies.** Add statements to the guardrails, or a
  second policy for `Workloads/Prod`.
