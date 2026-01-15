variable "project_id" { type = string }
variable "vpc_name"   { type = string }
variable "subnets" {
  type = list(object({
    name   = string
    cidr   = string
    region = string
  }))
}
variable "firewall_rules" {
  type = list(object({
    name          = string
    protocol      = string
    ports         = list(string)
    source_ranges = list(string)
  }))
}


