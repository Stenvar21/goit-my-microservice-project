terraform {
  backend "s3" {
    bucket         = "devops-training-bucket-071226"
    key            = "lesson-8-9/terraform.tfstate"
    region         = "us-west-2"
    dynamodb_table = "terraform-locks"
    encrypt        = true
  }
}
