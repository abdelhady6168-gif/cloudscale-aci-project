variable "location" {
  description = "Azure region"
  type        = string
  default     = "denmarkeast"
}

variable "name_prefix" {
  description = "Prefix for resource names"
  type        = string
  default     = "abdulhadi-yahya"
}

variable "student_name" {
  description = "Student names for tags"
  type        = string
  default     = "Abdulhadi Fathi, Yahya Alfatori"
}

variable "docker_image" {
  description = "Docker Hub image to run"
  type        = string
  default     = "yahya05ly/cloudscale-app:latest"
}

variable "dns_label" {
  description = "DNS label for the public URL"
  type        = string
  default     = "abdulhadi-yahya-proj2-5197"
}
