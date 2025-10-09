provider "netskopebwan" {
  # Optionally set via environment variables:
  #   export NS_SDWAN_MGMT_URL="https://<tenant>.api.infiot.net"
  #   export NS_SDWAN_MGMT_TOKEN="<api-token>"
  management_url   = var.management_url == "" ? null : var.management_url
  management_token = var.management_token == "" ? null : var.management_token
}
