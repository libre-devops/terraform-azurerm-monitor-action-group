variable "action_group_api_version" {
  description = <<-EOT
    api-version for the managed identity write on Microsoft.Insights/actionGroups. The action
    group's managed identity is a preview feature of Azure Monitor, so the default is a preview:
    2024-10-01-preview, the first version with a managed identity on the action group and on its
    receivers, the newest version in the azapi provider's embedded schema, and the version Azure
    CLI 2.90.0 uses for action groups. Used only by groups that set identity or a receiver's
    managed_identity; the group itself is written by azurerm, at the api-version azurerm chooses.
  EOT
  type        = string
  default     = "2024-10-01-preview"
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}(-preview)?$", var.action_group_api_version))
    error_message = "action_group_api_version must be an Azure api-version such as 2024-10-01-preview."
  }

  validation {
    condition     = try(tonumber(replace(substr(var.action_group_api_version, 0, 10), "-", "")), 0) >= 20241001
    error_message = "action_group_api_version must be 2024-10-01-preview or later: earlier versions have no managed identity."
  }
}

variable "action_groups" {
  description = <<-EOT
    Action groups keyed by name (ag-ldo-uks-prd-001). Every receiver type is a list; receivers
    that support the common alert schema default it to true (the modern payload downstream tools
    expect; opting out is surfaced by a check). Fields:
      short_name        1 to 12 characters, shown in SMS and email notifications (required).
      enabled           Defaults to true; false silences the group without unwiring it.
      identity          Opt-in managed identity for the group, written through azapi because
                        azurerm cannot. Unset makes no azapi call and leaves Azure's identity as
                        it is. { type = "None" } removes it. UserAssigned and "SystemAssigned,
                        UserAssigned" take identity_ids, the user-assigned identities' resource
                        ids. The action group's managed identity is a preview feature of Azure
                        Monitor, which is why action_group_api_version defaults to a preview.
      *_receivers       email, sms, voice, webhook (with optional AAD auth), event_hub,
                        azure_function, logic_app, automation_runbook, arm_role, azure_app_push,
                        itsm.
      managed_identity  Opt-in, on the webhook, event_hub, azure_function, logic_app and
                        automation_runbook receivers: the identity the group calls that target
                        with, written through azapi. "SystemAssigned" for the group's
                        system-assigned identity, the principal id of one of the group's
                        user-assigned identities, or "None" to remove it. Unset sends nothing.
                        The identity needs a role on the target; the module assigns none.
  EOT
  type = map(object({
    short_name = string
    enabled    = optional(bool, true)
    tags       = optional(map(string))

    # Opt-in, preview, written through azapi. Unset means no azapi call.
    identity = optional(object({
      type         = string
      identity_ids = optional(list(string))
    }))

    email_receivers = optional(list(object({
      name                    = string
      email_address           = string
      use_common_alert_schema = optional(bool, true)
    })), [])

    sms_receivers = optional(list(object({
      name         = string
      country_code = string
      phone_number = string
    })), [])

    voice_receivers = optional(list(object({
      name         = string
      country_code = string
      phone_number = string
    })), [])

    webhook_receivers = optional(list(object({
      name                    = string
      service_uri             = string
      use_common_alert_schema = optional(bool, true)
      managed_identity        = optional(string)
      aad_auth = optional(object({
        object_id      = string
        identifier_uri = optional(string)
        tenant_id      = optional(string)
      }))
    })), [])

    event_hub_receivers = optional(list(object({
      name                    = string
      event_hub_namespace     = string
      event_hub_name          = string
      subscription_id         = optional(string)
      tenant_id               = optional(string)
      use_common_alert_schema = optional(bool, true)
      managed_identity        = optional(string)
    })), [])

    azure_function_receivers = optional(list(object({
      name                     = string
      function_app_resource_id = string
      function_name            = string
      http_trigger_url         = string
      use_common_alert_schema  = optional(bool, true)
      managed_identity         = optional(string)
    })), [])

    logic_app_receivers = optional(list(object({
      name                    = string
      resource_id             = string
      callback_url            = string
      use_common_alert_schema = optional(bool, true)
      managed_identity        = optional(string)
    })), [])

    automation_runbook_receivers = optional(list(object({
      name                    = string
      automation_account_id   = string
      runbook_name            = string
      webhook_resource_id     = string
      is_global_runbook       = optional(bool, false)
      service_uri             = string
      use_common_alert_schema = optional(bool, true)
      managed_identity        = optional(string)
    })), [])

    arm_role_receivers = optional(list(object({
      name                    = string
      role_id                 = string
      use_common_alert_schema = optional(bool, true)
    })), [])

    azure_app_push_receivers = optional(list(object({
      name          = string
      email_address = string
    })), [])

    itsm_receivers = optional(list(object({
      name                 = string
      connection_id        = string
      workspace_id         = string
      ticket_configuration = string
      region               = string
    })), [])
  }))
  default = {}

  validation {
    condition     = alltrue([for g in values(var.action_groups) : length(g.short_name) >= 1 && length(g.short_name) <= 12])
    error_message = "short_name must be 1 to 12 characters (it is what SMS and email notifications display)."
  }

  validation {
    condition = alltrue(flatten([
      for g in values(var.action_groups) : [
        for r in concat(g.sms_receivers, g.voice_receivers) : can(regex("^[0-9]+$", r.country_code))
      ]
    ]))
    error_message = "sms and voice receiver country_code is digits only (44, 1, ...)."
  }

  validation {
    condition = alltrue(flatten([
      for g in values(var.action_groups) : [
        for r in g.arm_role_receivers : can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", r.role_id))
      ]
    ]))
    error_message = "arm_role receiver role_id is the role definition GUID (43d0d8ad-25c7-4714-9337-8ba259a9fe05 for Monitoring Reader), not a full resource id."
  }

  validation {
    condition = alltrue([
      for g in values(var.action_groups) :
      g.identity == null || contains(["None", "SystemAssigned", "UserAssigned", "SystemAssigned, UserAssigned"], try(g.identity.type, ""))
    ])
    error_message = "identity.type must be None, SystemAssigned, UserAssigned or \"SystemAssigned, UserAssigned\"."
  }

  validation {
    condition = alltrue([
      for g in values(var.action_groups) : g.identity == null ? true : (
        strcontains(try(g.identity.type, ""), "UserAssigned") ? length(coalesce(try(g.identity.identity_ids, null), [])) > 0 : length(coalesce(try(g.identity.identity_ids, null), [])) == 0
      )
    ])
    error_message = "identity_ids is required for a UserAssigned identity type and not allowed for None or SystemAssigned."
  }

  validation {
    condition = alltrue(flatten([
      for g in values(var.action_groups) : [
        for v in concat(
          [for r in g.webhook_receivers : r.managed_identity],
          [for r in g.event_hub_receivers : r.managed_identity],
          [for r in g.azure_function_receivers : r.managed_identity],
          [for r in g.logic_app_receivers : r.managed_identity],
          [for r in g.automation_runbook_receivers : r.managed_identity],
        ) : v == null || contains(["None", "SystemAssigned"], v) || can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", v))
      ]
    ]))
    error_message = "A receiver's managed_identity must be None, SystemAssigned or the principal id (a GUID) of one of the group's user-assigned identities."
  }

  # A receiver can only use an identity the group is given here: SystemAssigned needs identity to
  # include SystemAssigned, a principal id needs a UserAssigned type. Unlike the azapi module, an
  # unset identity here means none.
  validation {
    condition = alltrue(flatten([
      for g in values(var.action_groups) : [
        for v in concat(
          [for r in g.webhook_receivers : r.managed_identity],
          [for r in g.event_hub_receivers : r.managed_identity],
          [for r in g.azure_function_receivers : r.managed_identity],
          [for r in g.logic_app_receivers : r.managed_identity],
          [for r in g.automation_runbook_receivers : r.managed_identity],
        ) : v == null || v == "None" || strcontains(try(g.identity.type, "None"), v == "SystemAssigned" ? "SystemAssigned" : "UserAssigned")
      ]
    ]))
    error_message = "A receiver's managed_identity names an identity the group is not given: SystemAssigned needs identity to include SystemAssigned, and a principal id needs a UserAssigned identity type with that identity in identity_ids."
  }

  # The identity write matches receivers by name, as Azure requires them unique across a group.
  # Checked only for groups that use the write, so no existing configuration is refused.
  validation {
    condition = alltrue([
      for g in [
        for g in values(var.action_groups) : {
          opted_in = g.identity != null || anytrue([
            for v in concat(
              [for r in g.webhook_receivers : r.managed_identity],
              [for r in g.event_hub_receivers : r.managed_identity],
              [for r in g.azure_function_receivers : r.managed_identity],
              [for r in g.logic_app_receivers : r.managed_identity],
              [for r in g.automation_runbook_receivers : r.managed_identity],
            ) : v != null
          ])
          names = concat(
            [for r in g.email_receivers : r.name],
            [for r in g.sms_receivers : r.name],
            [for r in g.voice_receivers : r.name],
            [for r in g.webhook_receivers : r.name],
            [for r in g.event_hub_receivers : r.name],
            [for r in g.azure_function_receivers : r.name],
            [for r in g.logic_app_receivers : r.name],
            [for r in g.automation_runbook_receivers : r.name],
            [for r in g.arm_role_receivers : r.name],
            [for r in g.azure_app_push_receivers : r.name],
            [for r in g.itsm_receivers : r.name],
          )
        }
      ] : !g.opted_in || length(distinct(g.names)) == length(g.names)
    ])
    error_message = "Receiver names must be unique across all receivers of an action group that sets identity or a receiver's managed_identity."
  }
}

variable "location" {
  description = "Azure region for the action groups. Action groups are a global service; the default is the literal \"global\", and regional values exist only for the regional-processing preview."
  type        = string
  default     = "global"
}

variable "resource_group_id" {
  description = "Resource id of the resource group the action groups are created in. The resource group name and subscription are parsed from this id."
  type        = string

  validation {
    condition     = try(provider::azurerm::parse_resource_id(var.resource_group_id).resource_type, "") == "resourceGroups"
    error_message = "resource_group_id must be a resource group resource id."
  }
}

variable "tags" {
  description = "Tags applied to the action groups (unless a group sets its own)."
  type        = map(string)
  default     = {}
}
