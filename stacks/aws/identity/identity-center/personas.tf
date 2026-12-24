locals {
  # EC2 instances, S3 buckets, and KMS keys tagged access=developer are open to developers.
  developer_tag = "developer"

  personas = {
    # Resource names and settings, without stored contents. ReadOnlyAccess would also
    # read S3 objects and DynamoDB items.
    viewer = {
      description         = "See resources and settings but no stored data"
      session_duration    = "PT8H"
      managed_policy_arns = ["arn:aws:iam::aws:policy/job-function/ViewOnlyAccess"]
      statements          = []
    }

    # Developers connect to marked EC2 instances, RDS databases, and S3 buckets. VPCs
    # stay view-only through ViewOnlyAccess.
    developer = {
      description         = "Viewer plus marked EC2 instances and S3 buckets, and RDS login as developer"
      session_duration    = "PT4H"
      managed_policy_arns = ["arn:aws:iam::aws:policy/job-function/ViewOnlyAccess"]
      statements = [
        {
          Sid      = "ConnectToMarkedInstances"
          Effect   = "Allow"
          Action   = "ssm:StartSession"
          Resource = "arn:aws:ec2:*:*:instance/*"
          Condition = {
            StringEquals = { "ssm:resourceTag/access" = local.developer_tag }
            # Require permission for the session document too, listed below.
            BoolIfExists = { "ssm:SessionDocumentAccessCheck" = "true" }
          }
        },
        {
          Sid    = "ShellAndTunnels"
          Effect = "Allow"
          Action = "ssm:StartSession"
          Resource = [
            "arn:aws:ssm:*:*:document/SSM-SessionManagerRunShell",
            "arn:aws:ssm:*:*:document/AWS-StartPortForwardingSession",
            "arn:aws:ssm:*:*:document/AWS-StartPortForwardingSessionToRemoteHost",
          ]
        },
        {
          Sid       = "OwnSessions"
          Effect    = "Allow"
          Action    = ["ssm:ResumeSession", "ssm:TerminateSession", "ssmmessages:OpenDataChannel"]
          Resource  = "arn:aws:ssm:*:*:session/*"
          Condition = { StringEquals = { "ssm:resourceTag/aws:ssmmessages:session-id" = "$${aws:userid}" } }
        },
        {
          Sid      = "DatabaseLogin"
          Effect   = "Allow"
          Action   = "rds-db:connect"
          Resource = "arn:aws:rds-db:*:*:dbuser:*/developer"
        },
        {
          # Without s3:DeleteObjectVersion, a versioned bucket keeps what developers delete.
          Sid       = "MarkedBuckets"
          Effect    = "Allow"
          Action    = ["s3:DeleteObject", "s3:GetObject", "s3:ListBucket", "s3:PutObject"]
          Resource  = "arn:aws:s3:::*"
          Condition = { StringEquals = { "aws:ResourceTag/access" = local.developer_tag } }
        },
        {
          Sid      = "MarkedBucketKeys"
          Effect   = "Allow"
          Action   = ["kms:Decrypt", "kms:GenerateDataKey"]
          Resource = "arn:aws:kms:*:*:key/*"
          Condition = {
            StringEquals = { "aws:ResourceTag/access" = local.developer_tag }
            StringLike   = { "kms:ViaService" = "s3.*.amazonaws.com" }
          }
        },
      ]
    }

    # Full administrator access is deliberate. OpenTofu creates IAM roles, and whoever can
    # create a role and its policies can already reach administrator access. The account
    # list, session length, and service control policies limit operators instead.
    operator = {
      description         = "Run OpenTofu with administrator access"
      session_duration    = "PT1H"
      managed_policy_arns = ["arn:aws:iam::aws:policy/AdministratorAccess"]
      statements          = []
    }

    billing = {
      description         = "Costs, budgets, invoices, and payment methods"
      session_duration    = "PT1H"
      managed_policy_arns = ["arn:aws:iam::aws:policy/job-function/Billing"]
      statements          = []
    }
  }
}
