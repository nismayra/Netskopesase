locals {
  gateway_keys = sort(keys(var.gateways))
}

data "netskopebwan_policy" "selected" {
  for_each = toset([for g in var.gateways : g.policy_name])

  name = each.key
}

resource "netskopebwan_gateway" "this" {
  for_each = var.gateways

  name  = each.value.name
  model = each.value.model
  role  = each.value.role
  site  = each.value.site

  assigned_policy {
    id   = data.netskopebwan_policy.selected[each.value.policy_name].id
    name = data.netskopebwan_policy.selected[each.value.policy_name].name
  }
}

resource "netskopebwan_gateway_interface" "wan" {
  for_each = var.gateways

  gateway_id  = netskopebwan_gateway.this[each.key].id
  name        = "GE2"
  type        = "ethernet"
  mode        = "routed"
  is_disabled = false

  addresses {
    address            = each.value.wan_ip
    address_assignment = "static"
    address_family     = "ipv4"
    dns_primary        = "8.8.8.8"
    dns_secondary      = "8.8.4.4"
    gateway            = each.value.wan_gateway
    mask               = each.value.wan_mask
  }

  do_advertise = true
  enable_nat   = false
  mtu          = 1400
  zone         = "trusted"
}

resource "netskopebwan_gateway_interface" "lan" {
  for_each = var.gateways

  gateway_id  = netskopebwan_gateway.this[each.key].id
  name        = "GE3"
  type        = "ethernet"
  mode        = "routed"
  is_disabled = false

  addresses {
    address_assignment = "dhcp"
    address_family     = "ipv4"
  }
}

resource "netskopebwan_gateway_bgpconfig" "peer" {
  for_each = var.gateways

  gateway_id = netskopebwan_gateway.this[each.key].id
  name       = "tgwpeer-${each.key}"
  neighbor   = each.value.bgp_neighbor
  remote_as  = each.value.bgp_remote_as
  local_as   = 400
}

resource "netskopebwan_gateway_staticroute" "route" {
  for_each = var.gateways

  gateway_id  = netskopebwan_gateway.this[each.key].id
  advertise   = true
  destination = each.value.static_route_cidr
  device      = "GE2"
  install     = true
  nhop        = each.value.static_route_nhop
}

resource "netskopebwan_gateway_nat" "example" {
  for_each = var.gateways

  gateway_id      = netskopebwan_gateway.this[each.key].id
  name            = "nat-${each.key}"
  public_ip       = "203.0.113.${100 + index(local.gateway_keys, each.key)}"
  up_link_if_name = "GE2"
  lan_ip          = "192.168.${10 + index(local.gateway_keys, each.key)}.10"
  bi_directional  = true
}

resource "netskopebwan_gateway_port_forward" "http" {
  for_each = var.gateways

  gateway_id      = netskopebwan_gateway.this[each.key].id
  name            = "http-${each.key}"
  public_ip       = "203.0.113.${100 + index(local.gateway_keys, each.key)}"
  up_link_if_name = "GE2"
  lan_ip          = "192.168.${10 + index(local.gateway_keys, each.key)}.10"
  bi_directional  = true
  public_port     = 80
  lan_port        = 8080
}

resource "netskopebwan_gateway_activate" "token" {
  for_each = var.gateways

  gateway_id = netskopebwan_gateway.this[each.key].id
}

output "activation_tokens" {
  description = "Activation tokens per gateway"
  value = {
    for key, resource in netskopebwan_gateway_activate.token :
    key => resource.activation_token
  }
  sensitive = true
}
