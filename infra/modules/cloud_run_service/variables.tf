variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "name" {
  type = string
}

variable "image" {
  type = string
}

variable "service_account_email" {
  type = string
}

variable "min_instances" {
  type    = number
  default = 0
}

variable "max_instances" {
  type    = number
  default = 100
}

variable "containers" {
  type = list(object({
    port = number
    env  = list(object({
      name              = string
      value             = optional(string)
      value_from_secret = optional(string)
    }))
    cpu    = optional(string)
    memory = optional(string)
  }))
}

variable "labels" {
  type    = map(string)
  default = {}
}
