# Action groups keyed by name, with every receiver type covered. Receivers that support the
# common alert schema default it to true (the structured payload downstream tooling expects);
# opting out is surfaced by a check. Action groups are global: location defaults to the literal
# "global". The resource group is passed by id and parsed.
locals {
  rg      = provider::azurerm::parse_resource_id(var.resource_group_id)
  rg_name = local.rg.resource_group_name

  # Per group, the receiver lists that set a managed_identity, in the API's shape. Each list names
  # every receiver of its type, so that the read-back of the azapi write (which matches receivers by
  # name, and adds any it was not told about) has nothing extra to show. A receiver without
  # managed_identity is sent by name alone, which keeps what Azure has.
  managed_identity_receivers = {
    for k, g in var.action_groups : k => {
      for api, receivers in {
        webhookReceivers           = g.webhook_receivers
        eventHubReceivers          = g.event_hub_receivers
        azureFunctionReceivers     = g.azure_function_receivers
        logicAppReceivers          = g.logic_app_receivers
        automationRunbookReceivers = g.automation_runbook_receivers
        } : api => [
        for r in receivers : merge({ name = r.name }, r.managed_identity == null ? {} : { managedIdentity = r.managed_identity })
      ] if anytrue([for r in receivers : r.managed_identity != null])
    }
  }

  # The body of the managed identity write, for the groups that opt in: identity set, or a
  # receiver's managed_identity. A group with neither gets no azapi resource and no azapi call.
  # The combined type is sent as the API spells it, "SystemAssigned,UserAssigned" (as Azure CLI
  # sends it); userAssignedIdentities is sent as null for the other types, so the merge drops any
  # user-assigned identity the group has.
  managed_identity_writes = {
    for k, g in var.action_groups : k => merge(
      g.identity == null ? null : {
        identity = {
          type                   = replace(g.identity.type, ", ", ",")
          userAssignedIdentities = strcontains(g.identity.type, "UserAssigned") ? { for id in g.identity.identity_ids : id => {} } : null
        }
      },
      length(local.managed_identity_receivers[k]) == 0 ? null : { properties = local.managed_identity_receivers[k] },
    ) if g.identity != null || length(local.managed_identity_receivers[k]) > 0
  }
}

resource "azurerm_monitor_action_group" "this" {
  for_each = var.action_groups

  resource_group_name = local.rg_name
  location            = var.location
  tags                = each.value.tags != null ? each.value.tags : var.tags

  name       = each.key
  short_name = each.value.short_name
  enabled    = each.value.enabled

  dynamic "email_receiver" {
    for_each = each.value.email_receivers

    content {
      name                    = email_receiver.value.name
      email_address           = email_receiver.value.email_address
      use_common_alert_schema = email_receiver.value.use_common_alert_schema
    }
  }

  dynamic "sms_receiver" {
    for_each = each.value.sms_receivers

    content {
      name         = sms_receiver.value.name
      country_code = sms_receiver.value.country_code
      phone_number = sms_receiver.value.phone_number
    }
  }

  dynamic "voice_receiver" {
    for_each = each.value.voice_receivers

    content {
      name         = voice_receiver.value.name
      country_code = voice_receiver.value.country_code
      phone_number = voice_receiver.value.phone_number
    }
  }

  dynamic "webhook_receiver" {
    for_each = each.value.webhook_receivers

    content {
      name                    = webhook_receiver.value.name
      service_uri             = webhook_receiver.value.service_uri
      use_common_alert_schema = webhook_receiver.value.use_common_alert_schema

      dynamic "aad_auth" {
        for_each = webhook_receiver.value.aad_auth != null ? [webhook_receiver.value.aad_auth] : []

        content {
          object_id      = aad_auth.value.object_id
          identifier_uri = aad_auth.value.identifier_uri
          tenant_id      = aad_auth.value.tenant_id
        }
      }
    }
  }

  dynamic "event_hub_receiver" {
    for_each = each.value.event_hub_receivers

    content {
      name                    = event_hub_receiver.value.name
      event_hub_namespace     = event_hub_receiver.value.event_hub_namespace
      event_hub_name          = event_hub_receiver.value.event_hub_name
      subscription_id         = event_hub_receiver.value.subscription_id
      tenant_id               = event_hub_receiver.value.tenant_id
      use_common_alert_schema = event_hub_receiver.value.use_common_alert_schema
    }
  }

  dynamic "azure_function_receiver" {
    for_each = each.value.azure_function_receivers

    content {
      name                     = azure_function_receiver.value.name
      function_app_resource_id = azure_function_receiver.value.function_app_resource_id
      function_name            = azure_function_receiver.value.function_name
      http_trigger_url         = azure_function_receiver.value.http_trigger_url
      use_common_alert_schema  = azure_function_receiver.value.use_common_alert_schema
    }
  }

  dynamic "logic_app_receiver" {
    for_each = each.value.logic_app_receivers

    content {
      name                    = logic_app_receiver.value.name
      resource_id             = logic_app_receiver.value.resource_id
      callback_url            = logic_app_receiver.value.callback_url
      use_common_alert_schema = logic_app_receiver.value.use_common_alert_schema
    }
  }

  dynamic "automation_runbook_receiver" {
    for_each = each.value.automation_runbook_receivers

    content {
      name                    = automation_runbook_receiver.value.name
      automation_account_id   = automation_runbook_receiver.value.automation_account_id
      runbook_name            = automation_runbook_receiver.value.runbook_name
      webhook_resource_id     = automation_runbook_receiver.value.webhook_resource_id
      is_global_runbook       = automation_runbook_receiver.value.is_global_runbook
      service_uri             = automation_runbook_receiver.value.service_uri
      use_common_alert_schema = automation_runbook_receiver.value.use_common_alert_schema
    }
  }

  dynamic "arm_role_receiver" {
    for_each = each.value.arm_role_receivers

    content {
      name                    = arm_role_receiver.value.name
      role_id                 = arm_role_receiver.value.role_id
      use_common_alert_schema = arm_role_receiver.value.use_common_alert_schema
    }
  }

  dynamic "azure_app_push_receiver" {
    for_each = each.value.azure_app_push_receivers

    content {
      name          = azure_app_push_receiver.value.name
      email_address = azure_app_push_receiver.value.email_address
    }
  }

  dynamic "itsm_receiver" {
    for_each = each.value.itsm_receivers

    content {
      name                 = itsm_receiver.value.name
      connection_id        = itsm_receiver.value.connection_id
      workspace_id         = itsm_receiver.value.workspace_id
      ticket_configuration = itsm_receiver.value.ticket_configuration
      region               = itsm_receiver.value.region
    }
  }
}

# The managed identity, opt-in, a preview feature of Azure Monitor. azurerm 5.16.0 writes action
# groups at api-version 2023-01-01, which has no identity on the group and no managedIdentity on
# its receivers; both exist from 2024-10-01-preview. For each group that sets identity or a
# receiver's managed_identity, azapi reads the group at action_group_api_version, merges the
# identity and the receivers' managedIdentity in, and PUTs the result, so everything azurerm set
# goes back as Azure holds it. A PATCH is not used: Azure's PATCH body for an action group has no
# receivers.
#
# azurerm PUTs the whole group, at 2023-01-01, on every update, and that may drop the identity and
# the receivers' managedIdentity. replace_triggered_by runs this write again after every update or
# replacement of the group, in the same apply.
resource "azapi_update_resource" "managed_identity" {
  for_each = local.managed_identity_writes

  type        = "Microsoft.Insights/actionGroups@${var.action_group_api_version}"
  resource_id = azurerm_monitor_action_group.this[each.key].id
  body        = each.value

  response_export_values = ["identity.principalId"]

  lifecycle {
    replace_triggered_by = [azurerm_monitor_action_group.this[each.key]]
  }
}
