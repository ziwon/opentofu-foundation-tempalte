terraform {
  backend "local" {
    path = "../../../../../.infra/state/identity/aws/bootstrap/state/terraform.tfstate"
  }
}
