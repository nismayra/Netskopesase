# Deploying Multiple Netskope Borderless SD-WAN Gateways with Terraform

This guide converts the sample code in this repository into an end-to-end workflow for provisioning **five** Borderless WAN (BWAN) gateways using the `netskopebwan` Terraform provider. It walks through prerequisites, configuration of credentials, authoring Terraform files, and running Terraform commands. Adjust the sample values to match your tenant, policies, IP plans, and topology.

## 1. Prerequisites

1. **Software**
   - Terraform `>= 1.3`
   - Access to the [Netskope Terraform provider registry](https://registry.terraform.io/providers/netskopeoss/netskopebwan/latest)
2. **Tenant information**
   - Netskope Borderless SD-WAN tenant base URL (for example `https://acme01.infiot.net`)
   - Netskope Borderless SD-WAN API URL (for example `https://acme01.api.infiot.net`)
   - API token generated from **Administration → Tokens** with permissions that allow reading and writing gateways, policies, interfaces, and activation tokens
3. **Local files**
   - Clone or download this repository so you can reuse the examples and resource documentation under `docs/`

## 2. Set Environment Variables (Recommended)

Export the API endpoint and token so Terraform can authenticate without hard-coding secrets:

```bash
export NS_SDWAN_MGMT_URL="https://acme01.api.infiot.net"
export NS_SDWAN_MGMT_TOKEN="<redacted-api-token>"
```

Terraform automatically reads these variables when initializing the provider. Alternatively, you can set the values directly in the provider block (see step 4).

## 3. Understand the Desired Topology

In this example you will create **five hub gateways** that can share a common policy or reference individual policies. Each gateway gets:

- A unique name and site identifier
- A WAN interface (`GE2`) with static IPv4 settings
- A DHCP LAN interface (`GE3`)
- A BGP peer to the same upstream ASN
- A static route advertising a specific prefix
- (Optional) NAT and port-forward rules

You can extend or customize these structures by editing the variable definitions described below.

## 4. Author Terraform Configuration Files

Copy the ready-to-use Terraform configuration from [`examples/five-gateways/`](../../examples/five-gateways/) into a new working directory (for example `deploy-five-gateways/`). The snippets below are identical to the files in that example so you can either reuse them directly or tailor them in place.

### 4.1 `versions.tf`

```hcl
terraform {
  required_version = ">= 1.3.0"
  required_providers {
    netskopebwan = {
      source  = "netskopeoss/netskopebwan"
      version = "0.0.1"
    }
  }
}
```

### 4.2 `provider.tf`

If you are **not** using environment variables, configure credentials in the provider block:

```hcl
provider "netskopebwan" {
  management_url   = var.management_url == "" ? null : var.management_url
  management_token = var.management_token == "" ? null : var.management_token
}
```

When environment variables are set, this block can be empty (`provider "netskopebwan" {}`) or omitted entirely.

### 4.3 `variables.tf`

Declare optional variables for the management API credentials (which default to environment variables when left blank) and define the metadata for each gateway. You can keep sensitive details (such as IP addresses) in a separate `terraform.tfvars` file.

```hcl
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
```

### 4.4 `main.tf`

The configuration below demonstrates how to reuse the `docs/resources` schemas to create gateways, interfaces, BGP peers, static routes, and optional NAT/port-forward rules.

Start by defining a helper local value to give deterministic ordering for resources that depend on index calculations:

```hcl
locals {
  gateway_keys = sort(keys(var.gateways))
}
```

```hcl
// Look up every unique policy referenced by gateways
data "netskopebwan_policy" "selected" {
  for_each = toset([for g in var.gateways : g.policy_name])

  name = each.key
}

// Create five gateways using the map declared in variables.tf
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

// Configure the routed WAN interface (GE2)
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

// Configure an additional interface (GE3) to obtain its address via DHCP
resource "netskopebwan_gateway_interface" "lan" {
  for_each = var.gateways

  gateway_id  = netskopebwan_gateway.this[each.key].id
  name        = "GE3"
  is_disabled = false
}

// Optional: set up a BGP peer per gateway
resource "netskopebwan_gateway_bgpconfig" "peer" {
  for_each = var.gateways

  gateway_id = netskopebwan_gateway.this[each.key].id
  name       = "tgwpeer-${each.key}"
  neighbor   = each.value.bgp_neighbor
  remote_as  = each.value.bgp_remote_as
  local_as   = 400
}

// Static route advertisement per gateway
resource "netskopebwan_gateway_staticroute" "route" {
  for_each = var.gateways

  gateway_id  = netskopebwan_gateway.this[each.key].id
  advertise   = true
  destination = each.value.static_route_cidr
  device      = "GE2"
  install     = true
  nhop        = each.value.static_route_nhop
}

// Optional: NAT and port-forward examples. Remove if not needed.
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

// Generate activation tokens so the physical or virtual gateways can be claimed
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
```

### 4.5 `terraform.tfvars`

Provide concrete values for each gateway. This example provisions five gateways labelled `hub01` through `hub05`.

```hcl
gateways = {
  hub01 = {
    name              = "001-terraform"
    model             = "iXVirtual"
    role              = "hub"
    site              = "site-001"
    policy_name       = "aws-ph-policy"
    wan_ip            = "172.15.1.1"
    wan_mask          = "255.255.255.0"
    wan_gateway       = "172.15.1.254"
    bgp_neighbor      = "169.254.1.2"
    bgp_remote_as     = 64512
    static_route_cidr = "54.54.54.100/32"
    static_route_nhop = "192.168.31.2"
  }
  hub02 = {
    name              = "002-terraform"
    model             = "iXVirtual"
    role              = "hub"
    site              = "site-002"
    policy_name       = "aws-ph-policy"
    wan_ip            = "172.15.2.1"
    wan_mask          = "255.255.255.0"
    wan_gateway       = "172.15.2.254"
    bgp_neighbor      = "169.254.2.2"
    bgp_remote_as     = 64512
    static_route_cidr = "54.54.54.101/32"
    static_route_nhop = "192.168.32.2"
  }
  hub03 = {
    name              = "003-terraform"
    model             = "iXVirtual"
    role              = "hub"
    site              = "site-003"
    policy_name       = "aws-ph-policy"
    wan_ip            = "172.15.3.1"
    wan_mask          = "255.255.255.0"
    wan_gateway       = "172.15.3.254"
    bgp_neighbor      = "169.254.3.2"
    bgp_remote_as     = 64512
    static_route_cidr = "54.54.54.102/32"
    static_route_nhop = "192.168.33.2"
  }
  hub04 = {
    name              = "004-terraform"
    model             = "iXVirtual"
    role              = "hub"
    site              = "site-004"
    policy_name       = "aws-ph-policy"
    wan_ip            = "172.15.4.1"
    wan_mask          = "255.255.255.0"
    wan_gateway       = "172.15.4.254"
    bgp_neighbor      = "169.254.4.2"
    bgp_remote_as     = 64512
    static_route_cidr = "54.54.54.103/32"
    static_route_nhop = "192.168.34.2"
  }
  hub05 = {
    name              = "005-terraform"
    model             = "iXVirtual"
    role              = "hub"
    site              = "site-005"
    policy_name       = "aws-ph-policy"
    wan_ip            = "172.15.5.1"
    wan_mask          = "255.255.255.0"
    wan_gateway       = "172.15.5.254"
    bgp_neighbor      = "169.254.5.2"
    bgp_remote_as     = 64512
    static_route_cidr = "54.54.54.104/32"
    static_route_nhop = "192.168.35.2"
  }
}
```

## 5. Initialize and Apply Terraform

From the directory that contains the files above, run:

```bash
terraform init
terraform plan
terraform apply
```

- `terraform init` downloads the provider plugin specified in `versions.tf` and configures the backend.
- `terraform plan` shows the resources that will be created.
- `terraform apply` provisions the five gateways and prints the activation tokens from the `netskopebwan_gateway_activate` resource output.

## 6. Claim the Gateways

Use the tokens generated by `netskopebwan_gateway_activate.token` to onboard the physical or virtual appliances. Refer to the Netskope Borderless SD-WAN documentation for device-specific activation steps.

## 7. Customize Further

- Explore the `docs/resources/` directory in this repository for all attributes supported by each Terraform resource.
- Add outputs to expose gateway IDs, IP addresses, or tokens in a structured format.
- Combine this configuration with modules or workspaces to support different environments (lab, staging, production).
- Use Terraform state management best practices (remote backends, locking) for team deployments.

By following the steps above you can scale the sample configuration in this repository into a production-ready workflow for deploying multiple Netskope Borderless WAN gateways through Infrastructure as Code.
