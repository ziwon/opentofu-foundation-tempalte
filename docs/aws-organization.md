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
| `aws-operators` | `operator` in shared, dev, and stage, `viewer` in prod | `identity` |
| `aws-prod-operators` | `operator` in prod | `identity` |
| `aws-identity-admins` | `operator` in identity | `identity` |
| Named users | `operator` or `billing` in the management account | `org` |

Management account access has its own root and `Org` permission sets because a delegated
administrator cannot manage them. It names users, not groups, because the delegated
administrator can change the members of any group.
[AWS recommends both](https://docs.aws.amazon.com/singlesignon/latest/userguide/delegated-admin.html).

**The `Operator` permission set grants one hour of administrator access.** Separate
groups receive it in prod and identity. Keep their membership small. If trusted
automation takes over prod, remove the prod operator grant.

The identity root rejects grants that give the same group or named user access to both
identity and another member account. Review group membership in IAM Identity Center
or your identity provider too. OpenTofu cannot detect a person in several groups.

### Open a resource to developers

Developers can view every service. Beyond viewing, they reach three, and only where you
allow it:

| Service | What developers can do | How you allow it |
| --- | --- | --- |
| EC2 | Open a shell or a port-forwarding tunnel through Session Manager | Tag the instance `access = "developer"` |
| RDS | Log in with IAM authentication | Create a database user named `developer` |
| S3 | List, read, write, and delete objects | Enable bucket tag authorization and tag the bucket and its KMS key `access = "developer"` |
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

**S3.** Bucket tag authorization is off by default. To grant developer access,
merge these fields into the `terraform.tfvars.json` of the intended `storage/bucket`
root. The tag reaches both the bucket and its KMS key.

```json
{
  "tag_based_access": true,
  "tags": { "access": "developer" }
}
```

Before you enable [S3 attribute-based access control](https://docs.aws.amazon.com/AmazonS3/latest/userguide/buckets-tagging-enable-abac.html),
review policies that already match bucket tags. The deploying role needs
`s3:PutBucketAbac`. Move tagging tools to `TagResource`, `UntagResource`, and
`ListTagsForResource`. S3 stops accepting `PutBucketTagging` and `DeleteBucketTagging`
on the bucket. State buckets leave this feature off. The developer policy does not
allow deleting old object versions.

To cover another service, add a statement to the `developer` persona.

## Guardrails

`stacks/aws/organization/core/guardrails.tf` attaches one service control policy to every
top-level organizational unit. Member accounts cannot:

- leave the organization,
- act as the root user, except in `sts:AssumeRoot` sessions from the management account,
- create IAM users, access keys, or console passwords.

OpenTofu enables [centralized root access](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_root-enable-root-access.html)
before creating member accounts. New members start without root credentials. Review
existing accounts separately because enabling the feature leaves their credentials in place.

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
5. Set the account emails in `organization/core`. Check the
   [organization settings](#adopt-an-existing-organization) before importing, even for
   a new organization. The example needs room for seven members plus the management
   account. Check your [account quotas](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_reference_limits.html).
   AWS allows five account creations at a time. Limit the first apply to three parallel
   operations and review the saved plan before running it.

   ```sh
   just use aws.org
   just init organization core
   AWS_PROFILE=YOUR_PROFILE tofu -chdir=live/org/aws/organization/core import \
     module.stack.module.organization.aws_organizations_organization.this ORGANIZATION_ID
   just plan organization core
   TF_CLI_ARGS_apply='-parallelism=3' just apply org/aws/organization/core
   just output organization core
   ```

6. Create the billing user in IAM Identity Center, set the usernames in
   `live/org/aws/identity/identity-center`, and review its plan. Run
   `just apply org/aws/identity/identity-center`. Sign in with `OrgOperator` and
   confirm access before deleting the temporary permission set from step 2.
7. Use the `account_ids` output to set `aws_account_id` to the identity account ID in
   both `live/identity` roots. Copy the member IDs into `accounts` in
   `identity/identity-center`. Set `account_names` for any names that differ from the
   keys, for example `"account_names": { "prod": "production" }`.

   The plan checks that `accounts.identity` equals `aws_account_id`, that AWS lists it
   as the [delegated administrator](https://docs.aws.amazon.com/organizations/latest/APIReference/API_ListDelegatedAdministrators.html)
   for `sso.amazonaws.com`, and that each name identifies
   exactly one active member with the expected ID. The role needs the Organizations
   actions `DescribeOrganization`, `ListAccounts`, `ListRoots`,
   `ListAWSServiceAccessForOrganization`, and `ListDelegatedAdministrators`.
   Protect the plan and state because the account list includes email addresses.

   For the first apply, enter the account through the role that AWS Organizations
   created in it.

   ```ini
   [profile identity-first-apply]
   role_arn = arn:aws:iam::IDENTITY_ACCOUNT_ID:role/OrganizationAccountAccessRole
   source_profile = YOUR_ORG_OPERATOR_PROFILE
   region = us-east-1
   ```

   Set `AWS_PROFILE=identity-first-apply` in `.env.aws.identity` and run
   `just use aws.identity`. Bootstrap `identity/aws/bootstrap/state` and configure
   the identity backend. Choose [how to manage groups](#use-an-identity-provider)
   before planning. After review, run `just apply identity/aws/identity/identity-center`.
8. Add people to the new groups. Switch `.env.aws.identity` to the `Operator` permission
   set of the identity account, and remove the profile from step 7.
9. Set each environment's `aws_account_id`, create a context per environment, and continue
   with [cloud setup](cloud-setup.md#aws). [Granted](../integrations/granted/README.md)
   can write the profiles for you.

### Adopt an existing organization

Use the management profile from step 4 to inventory the organization before import.

```sh
aws organizations list-roots --profile YOUR_PROFILE
aws organizations list-aws-service-access-for-organization --profile YOUR_PROFILE
```

In `live/org/aws/organization/core/terraform.tfvars.json`, include every enabled
policy type in `additional_policy_types` and every trusted service in
`service_access_principals`. The stack already includes `SERVICE_CONTROL_POLICY`,
`iam.amazonaws.com`, and `sso.amazonaws.com`. For example, an organization with tag
policies and GuardDuty also needs these entries.

```json
{
  "additional_policy_types": ["TAG_POLICY"],
  "service_access_principals": ["guardduty.amazonaws.com"]
}
```

The plan stops and lists missing settings. [Disabling a policy type](https://docs.aws.amazon.com/organizations/latest/userguide/disable-policy-type.html)
detaches its policies across the organization. For an intentional removal, review and
approve it separately, then disable the policy type in Organizations or
[turn off trusted access through the integrated service](https://docs.aws.amazon.com/organizations/latest/APIReference/API_DisableAWSServiceAccess.html).
Update the inputs and create a fresh plan. Discard saved plans when the organization's
settings change.

Import existing resources at their intended addresses before applying the plan.

- Import each account with
  `'module.stack.module.organization.aws_organizations_account.this["dev"]' ACCOUNT_ID`.
  Its name, email, and unit must match, or the plan changes or moves it.
- Import existing organizational units, policy attachments, and delegations too.
  Review any create, replacement, or account move before applying.
- The guardrails stop IAM users from getting new access keys. Move accounts that still
  depend on IAM users into the managed units after you have replaced those users.

### Use an identity provider

The identity root creates every group listed in `managed_groups`. It looks up other
groups in `grants` by display name. For SCIM, sync the groups from your identity
provider first. Leave those names out of `managed_groups`, or set it to `[]` if the
provider owns all groups.

Removing the last grant leaves the group and its members intact. If a persona has
no grants left, the stack removes its unused permission set and policy attachments.
`prevent_destroy` blocks a plan that drops or renames a managed group. Plan any
ownership transfer separately and verify membership before changing grants.

The template never manages users or group membership, which keeps names and emails out of
Git. The exception is the short list of management account usernames in `live/org`.

## Day-to-day changes

| Change | Where |
| --- | --- |
| Give someone access | Add them to a group in IAM Identity Center or your identity provider |
| Create an empty group | Add its name to `managed_groups` in the identity root |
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
