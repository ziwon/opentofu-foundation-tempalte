variables {
  aws_account_id = "000000000000"
  context        = { "id" : "starter-fixture-dev", "tags" : { "project" : "starter", "environment" : "dev", "managed_by" : "iac" } }
}

mock_provider "aws" {}
run "private_versioned_storage" {
  command = plan
  assert {
    condition     = output.resource_id == module.bucket.id && output.deployment_name == var.context.id
    error_message = "The stack must expose its bucket and deployment name."
  }
  assert {
    condition     = module.bucket.kms_key_arn == module.key.arn
    error_message = "The bucket must encrypt objects with this stack's own customer-managed key."
  }
  assert {
    condition     = !module.bucket.tag_based_access
    error_message = "Data buckets must leave tag-based access off by default."
  }
}

run "enable_tag_based_access" {
  command = plan
  variables {
    tag_based_access = true
  }
  assert {
    condition     = module.bucket.tag_based_access
    error_message = "Data buckets must honor the access tag that opens them to developers."
  }
}
