variable "engine_version" {
    type = string
    default = "2.15"
}

variable "zone_awareness_enabled" {
    type = bool
    default = true
}
variable "security_options_enabled" {
    type = string
    default = "true"
}
variable "name_prefix" {
    type = string
    default = "internal"
}

variable "my_vpc" {
    type = string
    
}
variable "instance_count" {
    type = string
    default = "3"
}

