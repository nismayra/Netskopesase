variable "management_url" {
  description = "Netskope Borderless SD-WAN API endpoint (https://<tenant>.api.infiot.net). Leave blank to read NS_SDWAN_MGMT_URL."
  type        = string
  default     = ""
}

variable "management_token" {
  description = "API token with permissions to manage gateways. Leave blank to read NS_SDWAN_MGMT_TOKEN."
  type        = string
  sensitive   = true
  default     = ""
}

variable "gateways" {
  description = "Map of gateway definitions keyed by short name"
  type = map(object({
    name              = string
    model             = string
    role              = string
    site              = string
    policy_name       = string
    wan_ip            = string
    wan_mask          = string
    wan_gateway       = string
    bgp_neighbor      = string
    bgp_remote_as     = number
    static_route_cidr = string
    static_route_nhop = string
  }))
}
