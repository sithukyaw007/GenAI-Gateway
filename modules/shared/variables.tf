#-------------------------------
# Generic variables
#-------------------------------

variable "location" {
  type        = string
  description = "The Azure location in which the deployment is happening"
}

variable "location_shortcode" {
  type        = string
  description = "The Azure location shortcode for naming convention"
}

variable "application_name" {
  type        = string
  description = "The name of the application"
}

variable "environment" {
  type        = string
  description = "Environment"
}

variable "resourceGroupName" {
  type        = string
  description = "The name of the resource group"
}

variable "tags" {
  type        = map(string)
  description = "A map of tags to assign to the resources"
}
