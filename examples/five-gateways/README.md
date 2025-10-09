# Five-Gateway Terraform Example

This example provisions five Netskope Borderless SD-WAN (BWAN) gateways using the `netskopebwan` Terraform provider. The configuration mirrors the workflow described in [docs/guides/multi-gateway-deployment.md](../../docs/guides/multi-gateway-deployment.md).

## Files

| File | Purpose |
| --- | --- |
| `versions.tf` | Pins the Terraform and provider versions. |
| `provider.tf` | Configures authentication for the Netskope BWAN tenant. |
| `variables.tf` | Declares reusable variables for gateway definitions and credentials. |
| `main.tf` | Provisions gateways, interfaces, routing, NAT, port forwarding, and activation tokens. |
| `terraform.tfvars.example` | Sample input values for five hub gateways. |

## Usage

1. Copy this directory and rename it to match your workspace (for example `deploy-five-gateways/`).
2. Populate a `terraform.tfvars` file based on `terraform.tfvars.example` with your tenant-specific details and gateway metadata.
3. Optionally export the following environment variables to avoid storing secrets in plain text:

   ```bash
   export NS_SDWAN_MGMT_URL="https://<tenant>.api.infiot.net"
   export NS_SDWAN_MGMT_TOKEN="<api-token>"
   ```

4. Initialize and apply the configuration:

   ```bash
   terraform init
   terraform plan
   terraform apply
   ```

5. Retrieve the activation tokens from the `activation_tokens` output to claim the gateways.

Refer to the guide linked above for customization tips and production considerations.
