<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform Azure Monitor Action Group

Azure Monitor action groups keyed by name, with every receiver type covered and the common alert
schema on by default.

[![CI](https://github.com/libre-devops/terraform-azurerm-monitor-action-group/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azurerm-monitor-action-group/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azurerm-monitor-action-group?sort=semver&label=release)](https://github.com/libre-devops/terraform-azurerm-monitor-action-group/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azurerm-monitor-action-group)](./LICENSE)

---

## Overview

Action groups are the fan-out point of the monitoring estate: alert rules, smart detectors, and
Sentinel automation all end at one. The module keeps them boring and correct:

- **Every receiver type**: email, SMS, voice, webhook (with AAD auth), event hub, function, logic
  app, automation runbook, ARM role, Azure mobile app push, and ITSM, as typed lists.
- **Common alert schema on by default** wherever the receiver supports it, the structured payload
  downstream tooling expects; opting out is allowed and surfaced by a `check`.
- **Plan-time truth**: the 12-character `short_name` limit, digits-only country codes, and
  role-GUID-not-resource-id ARM role receivers are validated before Azure gets a say; receiverless
  groups (legal, occasionally deliberate) warn instead of failing.
- Groups are global (`location = "global"` default); `enabled = false` silences a group without
  unwiring it.
- **Managed identity, opt-in (preview)**: a group can be given a managed identity, and its Logic
  App, function, Event Hub and runbook receivers can call their targets as it. azurerm cannot
  write either, so the module does it with one azapi write per group that asks; a group that does
  not ask gets no azapi call. The action group's managed identity is a preview feature of Azure
  Monitor, so `action_group_api_version` defaults to a preview, `2024-10-01-preview`. The azapi
  sister,
  [terraform-azapi-monitor-action-group](https://github.com/libre-devops/terraform-azapi-monitor-action-group),
  sends the identity in the group's own PUT instead, and gives every group a system-assigned
  identity by default.

The resource group is passed by id and parsed.

## Usage

```hcl
module "action_group" {
  source  = "libre-devops/monitor-action-group/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids["rg-ldo-uks-prd-001"]
  tags              = module.tags.tags

  action_groups = {
    "ag-ldo-uks-prd-001" = {
      short_name = "page-oncall"

      email_receivers = [
        { name = "Notify the on call mailbox", email_address = "oncall@example.com" }
      ]

      logic_app_receivers = [
        {
          name         = "Run the alert storm playbook"
          resource_id  = module.logic_app_workflow.ids["logic-ldo-uks-prd-001"]
          callback_url = azurerm_logic_app_trigger_http_request.storm.callback_url
        }
      ]
    }
  }
}
```

## Managed identity (preview, opt-in)

The action group's managed identity is a preview feature of Azure Monitor. It exists from
api-version 2024-10-01-preview, which is why `action_group_api_version` defaults to that preview.
azurerm 5.16.0 writes action groups at 2023-01-01, which has neither the group's identity nor a
receiver's `managedIdentity`, so the module writes both through azapi, for the groups that ask:

| Input | Values | Unset | Effect |
|-------|--------|-------|--------|
| `identity` on a group | `{ type = "SystemAssigned" }`, `{ type = "UserAssigned", identity_ids = [...] }`, `{ type = "SystemAssigned, UserAssigned", identity_ids = [...] }`, `{ type = "None" }` | no azapi call | The identities the group has. `None` removes them. |
| `managed_identity` on a webhook, Event Hub, function, Logic App or runbook receiver | `"SystemAssigned"`, the principal id of one of the group's user-assigned identities, `"None"` | nothing is sent | The identity the group calls that receiver's target as. |

```hcl
action_groups = {
  "ag-ldo-uks-prd-001" = {
    short_name = "page-oncall"
    identity   = { type = "SystemAssigned" }

    logic_app_receivers = [
      {
        name             = "Run the alert storm playbook"
        resource_id      = module.logic_app_workflow.ids["logic-ldo-uks-prd-001"]
        callback_url     = azurerm_logic_app_trigger_http_request.storm.callback_url
        managed_identity = "SystemAssigned"
      }
    ]
  }
}
```

- **One azapi write per group that asks.** For each group that sets `identity`, or a receiver's
  `managed_identity`, the module adds an `azapi_update_resource` at `action_group_api_version`: it
  reads the group, merges the identity and the receivers' `managedIdentity` in, and PUTs the
  result, so everything azurerm set goes back as Azure holds it. A group that sets neither gets no
  azapi call. A PATCH cannot do it: Azure's PATCH body for an action group has no receivers.
- **It runs again after every azurerm update.** azurerm PUTs the whole group, at 2023-01-01, on
  every update, and that may drop the identity and the receivers' `managedIdentity`.
  `replace_triggered_by` runs the write again in the same apply, so the group can be without them
  only for the moment between the two writes. If Azure does drop a system-assigned identity, the
  one the write puts back has a new principal id.
- **Prefer a user-assigned identity for one that is granted roles.** `identity_principal_ids` comes
  from the write's response, so it is unknown at plan whenever the write runs again, which is after
  every change to the group, and a role assignment that names it is replaced in that apply. A
  user-assigned identity's principal id comes from its own module, so its role assignments stay
  put. The azapi sister has neither the second write nor this.
- **Unset leaves Azure as it is.** Taking `identity` away from a group removes the azapi resource
  from state and sends nothing, so the identity stays. Set `{ type = "None" }`, apply, then take it
  away. A receiver's `managed_identity` works the same way: `"None"` removes it, unset keeps what
  Azure has.
- **Removing one user-assigned identity.** The write merges into what Azure holds, so an id taken
  out of `identity_ids` stays attached while the type still includes `UserAssigned`. Detach it with
  `az monitor action-group identity remove --user-assigned <id>`, or use the azapi sister, which
  sends the whole identity.
- **Receivers are matched by name.** The write names every receiver of a type that sets
  `managed_identity`, the others by name alone, so a group that uses the write needs unique receiver
  names; Azure requires them anyway, and a validation checks it for those groups.
- **An identity with no role grants nothing**, and the module assigns none. The portal adds the
  role when a receiver's identity is set there; Terraform, the CLI and the SDKs do not. Microsoft's
  roles per action:

  | Receiver | Role on the target |
  |----------|--------------------|
  | Logic App | Logic App Contributor (`87a39d53-fc1b-424a-814c-f7e04687dc9e`) |
  | Event Hub | Azure Event Hubs Data Sender (`2b629674-e913-4c01-ae53-ef4638d8f975`) |
  | Automation runbook | Automation Contributor (`f353d9bd-d4a6-484e-a77a-8050b599b867`) |
  | Function | Microsoft Entra ID authorisation on the function app (App Service authentication) |

- **Webhooks.** The API takes `managedIdentity` on a webhook receiver, and the module sends it, but
  Microsoft lists managed identity support for the Logic App, function, Event Hub and runbook
  actions only. A `check` warns when a webhook receiver sets it.
- **Not yet proven against Azure.** Two values may not come back from Azure as they were sent, and
  if either does not, every plan shows the write changing it back. The combined type is sent as the
  API spells it, `SystemAssigned,UserAssigned`, while Microsoft's published examples show Azure
  returning `UserAssigned, SystemAssigned`. A receiver's `SystemAssigned` may be stored as the
  group's principal id, as Microsoft's examples show receivers carrying one. A single identity type
  and a user-assigned principal id on a receiver have neither problem.

See what a group has:

```bash
az monitor action-group identity show --name <group> --resource-group <rg>
```

## Upgrading from 5.0.x to 5.1.0

No input or output is renamed and nothing is replaced. A stack that changes nothing plans no
changes.

- **The azapi provider is required** (`Azure/azapi`, `>= 2.2.0, < 3.0.0`). Run
  `terraform init -upgrade` once. No azapi call is made until a group sets `identity` or a
  receiver's `managed_identity`; a stack that does should configure `provider "azapi"` the way it
  configures azurerm (the complete example does).
- **New inputs:** `identity` per group, `managed_identity` on the webhook, Event Hub, function,
  Logic App and runbook receivers, and `action_group_api_version`. All are optional and unset by
  default.
- **New output:** `identity_principal_ids`. `ids` and `ids_zipmap` now wait for the identity write.
- **New check:** `webhook_managed_identity_is_unsupported`.

## Examples

- [`examples/minimal`](./examples/minimal) - one group, one email receiver.
- [`examples/complete`](./examples/complete) - the appliable receiver surface (email, webhook, ARM
  role, app push) on a group that opts in to a system-assigned identity (preview), plus a disabled
  group; receivers needing live backing resources, the receivers that call those as an identity,
  and phone receivers are covered by the mocked tests, and the logic app receiver gets its live
  outing in the logic-app-workflow module's alert-storm example.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `group_enabled` | `azurerm_monitor_action_group` | Set enabled to true, so that the receivers hear about alerts. Ignore this while the group is silenced on purpose. |
| `group_has_a_receiver` | `azurerm_monitor_action_group` | Add at least one receiver block, such as `email_receiver`, or alerts sent to this group go nowhere. Ignore this for a group that is empty on purpose, to silence a rule. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just plan`, `just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform
policies and their tests; needs tfpolicy), and `just docs` (the plan/apply/destroy recipes mirror
the action, including the storage firewall dance; `just e2e` applies an example then always
destroys it, defaulting to `minimal`, so nothing is left running). Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Where the finding is out of this module's
scope, point the justification at the Libre DevOps module that does address it (for example the
private-endpoint module). Both the file and this table are reviewed in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azapi"></a> [azapi](#requirement\_azapi) | >= 2.2.0, < 3.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 5.0.0, < 6.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azapi"></a> [azapi](#provider\_azapi) | >= 2.2.0, < 3.0.0 |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | >= 5.0.0, < 6.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [azapi_update_resource.managed_identity](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/update_resource) | resource |
| [azurerm_monitor_action_group.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/monitor_action_group) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_action_group_api_version"></a> [action\_group\_api\_version](#input\_action\_group\_api\_version) | api-version for the managed identity write on Microsoft.Insights/actionGroups. The action<br/>group's managed identity is a preview feature of Azure Monitor, so the default is a preview:<br/>2024-10-01-preview, the first version with a managed identity on the action group and on its<br/>receivers, the newest version in the azapi provider's embedded schema, and the version Azure<br/>CLI 2.90.0 uses for action groups. Used only by groups that set identity or a receiver's<br/>managed\_identity; the group itself is written by azurerm, at the api-version azurerm chooses. | `string` | `"2024-10-01-preview"` | no |
| <a name="input_action_groups"></a> [action\_groups](#input\_action\_groups) | Action groups keyed by name (ag-ldo-uks-prd-001). Every receiver type is a list; receivers<br/>that support the common alert schema default it to true (the modern payload downstream tools<br/>expect; opting out is surfaced by a check). Fields:<br/>  short\_name        1 to 12 characters, shown in SMS and email notifications (required).<br/>  enabled           Defaults to true; false silences the group without unwiring it.<br/>  identity          Opt-in managed identity for the group, written through azapi because<br/>                    azurerm cannot. Unset makes no azapi call and leaves Azure's identity as<br/>                    it is. { type = "None" } removes it. UserAssigned and "SystemAssigned,<br/>                    UserAssigned" take identity\_ids, the user-assigned identities' resource<br/>                    ids. The action group's managed identity is a preview feature of Azure<br/>                    Monitor, which is why action\_group\_api\_version defaults to a preview.<br/>  *\_receivers       email, sms, voice, webhook (with optional AAD auth), event\_hub,<br/>                    azure\_function, logic\_app, automation\_runbook, arm\_role, azure\_app\_push,<br/>                    itsm.<br/>  managed\_identity  Opt-in, on the webhook, event\_hub, azure\_function, logic\_app and<br/>                    automation\_runbook receivers: the identity the group calls that target<br/>                    with, written through azapi. "SystemAssigned" for the group's<br/>                    system-assigned identity, the principal id of one of the group's<br/>                    user-assigned identities, or "None" to remove it. Unset sends nothing.<br/>                    The identity needs a role on the target; the module assigns none. | <pre>map(object({<br/>    short_name = string<br/>    enabled    = optional(bool, true)<br/>    tags       = optional(map(string))<br/><br/>    # Opt-in, preview, written through azapi. Unset means no azapi call.<br/>    identity = optional(object({<br/>      type         = string<br/>      identity_ids = optional(list(string))<br/>    }))<br/><br/>    email_receivers = optional(list(object({<br/>      name                    = string<br/>      email_address           = string<br/>      use_common_alert_schema = optional(bool, true)<br/>    })), [])<br/><br/>    sms_receivers = optional(list(object({<br/>      name         = string<br/>      country_code = string<br/>      phone_number = string<br/>    })), [])<br/><br/>    voice_receivers = optional(list(object({<br/>      name         = string<br/>      country_code = string<br/>      phone_number = string<br/>    })), [])<br/><br/>    webhook_receivers = optional(list(object({<br/>      name                    = string<br/>      service_uri             = string<br/>      use_common_alert_schema = optional(bool, true)<br/>      managed_identity        = optional(string)<br/>      aad_auth = optional(object({<br/>        object_id      = string<br/>        identifier_uri = optional(string)<br/>        tenant_id      = optional(string)<br/>      }))<br/>    })), [])<br/><br/>    event_hub_receivers = optional(list(object({<br/>      name                    = string<br/>      event_hub_namespace     = string<br/>      event_hub_name          = string<br/>      subscription_id         = optional(string)<br/>      tenant_id               = optional(string)<br/>      use_common_alert_schema = optional(bool, true)<br/>      managed_identity        = optional(string)<br/>    })), [])<br/><br/>    azure_function_receivers = optional(list(object({<br/>      name                     = string<br/>      function_app_resource_id = string<br/>      function_name            = string<br/>      http_trigger_url         = string<br/>      use_common_alert_schema  = optional(bool, true)<br/>      managed_identity         = optional(string)<br/>    })), [])<br/><br/>    logic_app_receivers = optional(list(object({<br/>      name                    = string<br/>      resource_id             = string<br/>      callback_url            = string<br/>      use_common_alert_schema = optional(bool, true)<br/>      managed_identity        = optional(string)<br/>    })), [])<br/><br/>    automation_runbook_receivers = optional(list(object({<br/>      name                    = string<br/>      automation_account_id   = string<br/>      runbook_name            = string<br/>      webhook_resource_id     = string<br/>      is_global_runbook       = optional(bool, false)<br/>      service_uri             = string<br/>      use_common_alert_schema = optional(bool, true)<br/>      managed_identity        = optional(string)<br/>    })), [])<br/><br/>    arm_role_receivers = optional(list(object({<br/>      name                    = string<br/>      role_id                 = string<br/>      use_common_alert_schema = optional(bool, true)<br/>    })), [])<br/><br/>    azure_app_push_receivers = optional(list(object({<br/>      name          = string<br/>      email_address = string<br/>    })), [])<br/><br/>    itsm_receivers = optional(list(object({<br/>      name                 = string<br/>      connection_id        = string<br/>      workspace_id         = string<br/>      ticket_configuration = string<br/>      region               = string<br/>    })), [])<br/>  }))</pre> | `{}` | no |
| <a name="input_location"></a> [location](#input\_location) | Azure region for the action groups. Action groups are a global service; the default is the literal "global", and regional values exist only for the regional-processing preview. | `string` | `"global"` | no |
| <a name="input_resource_group_id"></a> [resource\_group\_id](#input\_resource\_group\_id) | Resource id of the resource group the action groups are created in. The resource group name and subscription are parsed from this id. | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags applied to the action groups (unless a group sets its own). | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_identity_principal_ids"></a> [identity\_principal\_ids](#output\_identity\_principal\_ids) | Map of action group name to the principal id of its system-assigned identity, from the managed identity write (null for a group whose identity is unset, None or UserAssigned only). Unknown at plan whenever the write runs again, which is after every change azurerm makes to the group. |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of action group name to its resource id. |
| <a name="output_ids_zipmap"></a> [ids\_zipmap](#output\_ids\_zipmap) | Map of action group name to a { name, id } object, for passing where both are needed together. |
| <a name="output_names"></a> [names](#output\_names) | The action group names. |
| <a name="output_resource_group_name"></a> [resource\_group\_name](#output\_resource\_group\_name) | Resource group name parsed from resource\_group\_id. |
| <a name="output_short_names"></a> [short\_names](#output\_short\_names) | Map of action group name to its short name. |
| <a name="output_subscription_id"></a> [subscription\_id](#output\_subscription\_id) | Subscription id parsed from resource\_group\_id. |
| <a name="output_tags"></a> [tags](#output\_tags) | The tags applied to the action groups. |
<!-- END_TF_DOCS -->
