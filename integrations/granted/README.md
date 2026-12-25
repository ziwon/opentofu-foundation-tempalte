# Switch AWS accounts with Granted

[Granted](https://github.com/fwdcloudsec/granted) writes one AWS CLI profile for every
account and permission set you may use, and keeps the sign-in tokens encrypted. It is
optional. Any profile that `aws sts get-caller-identity` accepts works with this template.

**Verification status.** OpenTofu 1.12.5 with AWS provider 6.72.0 was checked to call a
profile's `credential_process` for both the provider and the S3 backend. A sign-in against
a live IAM Identity Center instance has not been run.

## Create the profiles

OpenTofu starts `granted` to get credentials. Install it on your global `PATH`.
Pick a unique prefix for each organization before populating profiles.
[Granted replaces profiles with the same name](https://github.com/common-fate/awsconfigfile/blob/v0.10.0/awscfg.go#L116-L124).

```sh
mise use --global aqua:fwdcloudsec/granted@0.40.0
granted sso populate --prefix acme- --sso-region us-east-1 \
  https://YOUR_PORTAL.awsapps.com/start
```

Use the home region of IAM Identity Center for `--sso-region`. The example produces
names like `acme-dev/Operator`. Run the same command again when your grants change.
Add `--prune` to remove obsolete generated profiles. On Linux, choose where Granted
keeps its tokens as described in its [documentation](https://docs.commonfate.io/granted/recipes/secretservice).

## Use them with contexts

Copy the matching `.example` file and set `AWS_PROFILE` to a profile Granted wrote.
Use the account's actual name and a permission set you have.

| Context | `AWS_PROFILE` |
| --- | --- |
| `.env.aws.org` | `acme-<management account name>/OrgOperator` |
| `.env.aws.identity` | `acme-identity/Operator` |
| `.env.aws.dev` | `acme-dev/Operator` |
| `.env.aws.stage` | `acme-stage/Operator` |
| `.env.aws.prod` | `acme-prod/Viewer` |

The default `aws-operators` group can view prod. Use `acme-prod/Operator` for
deployments only if you have the separate `aws-prod-operators` grant.
The [access guide](../../docs/aws-organization.md#personas) lists all grants.

```sh
just use aws.dev
just plan network core
```

The profile's `credential_process` supplies temporary credentials. If you previously
ran `assume`, run `assume --unset` before selecting a context. The recipes reject
exported AWS keys and session tokens even when the account matches. To open the
console without changing the shell, use `assume -c acme-dev/Operator`.

## Renew an expired session

Sign in again with the same portal and home region. Check the returned account and
role ARN before retrying the plan. The preflight checks the account and region and
prints the ARN for you to review.

```sh
granted sso login --sso-region us-east-1 \
  --sso-start-url https://YOUR_PORTAL.awsapps.com/start
aws sts get-caller-identity --profile acme-dev/Operator
just use aws.dev
just preflight network core
```
