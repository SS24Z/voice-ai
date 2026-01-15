terraform {
  required_version = ">= 1.8.0"
  required_providers {
    google      = { source = "hashicorp/google",      version = "~> 5.40" }
    google-beta = { source = "hashicorp/google-beta", version = "~> 5.40" }
    random      = { source = "hashicorp/random",      version = "~> 3.6" }
    null        = { source = "hashicorp/null",        version = "~> 3.2" }
  }
}


