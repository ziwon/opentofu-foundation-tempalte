# Switch AWS accounts with Granted

[Granted](https://github.com/fwdcloudsec/granted) writes one AWS CLI profile for every
account and permission set you may use, and keeps the sign-in tokens encrypted. It is
optional. Any profile that `aws sts get-caller-identity` accepts works with this template.

**Verification status.** OpenTofu 1.12.5 with AWS provider 6.72.0 was checked to call a
profile's `credential_process` for both the provider and the S3 backend. A sign-in against
a live IAM Identity Center instance has not been run.

## Create the profiles

OpenTofu starts `granted` itself to get credentials, so install it on your global `PATH`:

```sh
mise use --global aqua:fwdcloudsec/granted@0.40.0
granted sso populate --sso-region us-east-1 https://YOUR_PORTAL.awsapps.com/start
```

Use the home region of IAM Identity Center for `--sso-region`. Profiles are named
`<account name>/<permission set>`, such as `dev/Operator`. Run the command again with
`--prune` when your access changes. On Linux, choose where Granted keeps its tokens as
described in its [documentation](https://docs.commonfate.io/granted/recipes/secretservice).

## Use them with contexts

Put one profile in each context. `just use` then switches the account:

| Context | `AWS_PROFILE` |
| --- | --- |
| `.env.aws.org` | `<management account name>/OrgOperator` |
| `.env.aws.identity` | `identity/Operator` |
| `.env.aws.dev` | `dev/Operator` |
| `.env.aws.prod` | `prod/Operator` |

```sh
just use aws.dev
just plan network core
```

You do not need `assume` for this. If you run `assume` for another profile in the same
shell, the recipes stop because `AWS_PROFILE` differs from the context. Run
`assume --unset` to return. To open an account in the browser, run
`assume -c dev/Viewer`, which leaves the shell unchanged.
