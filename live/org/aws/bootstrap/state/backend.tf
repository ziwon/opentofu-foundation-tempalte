terraform {
  backend "local" {
    path = "../../../../../.infra/state/org/aws/bootstrap/state/terraform.tfstate"
  }
}
