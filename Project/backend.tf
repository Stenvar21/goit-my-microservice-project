terraform {
  backend "s3" {
    bucket         = "devops-training-bucket-071226"
    key            = "final-project/terraform.tfstate"
    region         = "us-west-2"
    dynamodb_table = "terraform-locks"
    encrypt        = true
  }
}
