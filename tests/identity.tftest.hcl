# The opt-in managed identity write: an azapi_update_resource per group that sets identity or a
# receiver's managed_identity, which reads the group, merges this body in and PUTs it back. Both
# providers are mocked; azapi still checks that resource_id is an action group id.

mock_provider "azurerm" {
  override_during = plan

  mock_resource "azurerm_monitor_action_group" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.Insights/actionGroups/ag-mock"
    }
  }
}

mock_provider "azapi" {}

variables {
  resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01"
}

# A system-assigned identity: one write, at the default api-version, with the identity alone.
run "system_assigned_identity" {
  command = plan

  variables {
    action_groups = {
      "ag-ldo-uks-tst-01" = {
        short_name      = "platform"
        identity        = { type = "SystemAssigned" }
        email_receivers = [{ name = "Notify the team", email_address = "team@example.com" }]
      }

      "ag-ldo-uks-tst-02" = {
        short_name      = "quiet"
        email_receivers = [{ name = "Notify the team", email_address = "team@example.com" }]
      }
    }
  }

  assert {
    condition     = keys(azapi_update_resource.managed_identity) == ["ag-ldo-uks-tst-01"]
    error_message = "Only the group that sets identity should get the azapi write."
  }

  assert {
    condition     = azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"].type == "Microsoft.Insights/actionGroups@2024-10-01-preview"
    error_message = "The write should use the default api-version, 2024-10-01-preview."
  }

  assert {
    condition     = azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"].resource_id == azurerm_monitor_action_group.this["ag-ldo-uks-tst-01"].id
    error_message = "The write should target the group azurerm created."
  }

  assert {
    condition = (
      azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"].body.identity.type == "SystemAssigned" &&
      azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"].body.identity.userAssignedIdentities == null
    )
    error_message = "A system-assigned identity should be sent with no user-assigned identities."
  }

  assert {
    condition     = keys(azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"].body) == ["identity"]
    error_message = "A group whose receivers set no managed_identity should send the identity alone."
  }
}

# None is sent as type None, so the write removes an identity the group has.
run "identity_none_is_sent_as_none" {
  command = plan

  variables {
    action_groups = {
      "ag-ldo-uks-tst-01" = {
        short_name      = "platform"
        identity        = { type = "None" }
        email_receivers = [{ name = "Notify the team", email_address = "team@example.com" }]
      }
    }
  }

  assert {
    condition = (
      azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"].body.identity.type == "None" &&
      azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"].body.identity.userAssignedIdentities == null
    )
    error_message = "identity = { type = \"None\" } should be sent as type None."
  }
}

# UserAssigned sends each identity id as a key of userAssignedIdentities.
run "user_assigned_identity" {
  command = plan

  variables {
    action_groups = {
      "ag-ldo-uks-tst-01" = {
        short_name = "platform"
        identity = {
          type         = "UserAssigned"
          identity_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-ldo-uks-tst-01"]
        }
        email_receivers = [{ name = "Notify the team", email_address = "team@example.com" }]
      }
    }
  }

  assert {
    condition = (
      azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"].body.identity.type == "UserAssigned" &&
      keys(azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"].body.identity.userAssignedIdentities) == ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-ldo-uks-tst-01"]
    )
    error_message = "A user-assigned identity should be sent as a key of userAssignedIdentities."
  }
}

# Both types: the combined type is sent as the API spells it, and every receiver of a type that
# sets managed_identity is named, the ones without it by name alone.
run "receivers_call_their_targets_as_the_group" {
  command = plan

  variables {
    action_groups = {
      "ag-ldo-uks-tst-01" = {
        short_name = "platform"
        identity = {
          type         = "SystemAssigned, UserAssigned"
          identity_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-ldo-uks-tst-01"]
        }

        email_receivers = [{ name = "Notify the team", email_address = "team@example.com" }]

        logic_app_receivers = [
          {
            name             = "Run the playbook as the group"
            resource_id      = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.Logic/workflows/logic-ldo-uks-tst-01"
            callback_url     = "https://prod-00.uksouth.logic.azure.com/workflows/x/triggers/y/paths/invoke"
            managed_identity = "SystemAssigned"
          },
          {
            name         = "Run the legacy playbook by its callback URL"
            resource_id  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.Logic/workflows/logic-ldo-uks-tst-02"
            callback_url = "https://prod-00.uksouth.logic.azure.com/workflows/z/triggers/y/paths/invoke"
          },
        ]

        event_hub_receivers = [{
          name                = "Stream to the SIEM hub"
          event_hub_namespace = "evhns-ldo-uks-tst-01"
          event_hub_name      = "evh-alerts"
          managed_identity    = "99999999-9999-9999-9999-999999999999"
        }]

        azure_function_receivers = [{
          name                     = "Call the enrichment function"
          function_app_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.Web/sites/func-ldo-uks-tst-01"
          function_name            = "Enrich"
          http_trigger_url         = "https://func-ldo-uks-tst-01.azurewebsites.net/api/enrich"
        }]

        automation_runbook_receivers = [{
          name                  = "Restart the service"
          automation_account_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.Automation/automationAccounts/aa-ldo-uks-tst-01"
          runbook_name          = "Restart-Service"
          webhook_resource_id   = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.Automation/automationAccounts/aa-ldo-uks-tst-01/webhooks/restart"
          service_uri           = "https://example.webhook.azure-automation.net/webhooks?token=x"
          managed_identity      = "None"
        }]
      }
    }
  }

  assert {
    condition     = azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"].body.identity.type == "SystemAssigned,UserAssigned"
    error_message = "The combined type should be sent as the API spells it, without a space."
  }

  assert {
    condition = (
      length(azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"].body.properties.logicAppReceivers) == 2 &&
      azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"].body.properties.logicAppReceivers[0].name == "Run the playbook as the group" &&
      azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"].body.properties.logicAppReceivers[0].managedIdentity == "SystemAssigned" &&
      keys(azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"].body.properties.logicAppReceivers[1]) == ["name"]
    )
    error_message = "Every Logic App receiver should be named, with managedIdentity only where it is set."
  }

  assert {
    condition     = azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"].body.properties.eventHubReceivers[0].managedIdentity == "99999999-9999-9999-9999-999999999999"
    error_message = "An Event Hub receiver should send the user-assigned identity's principal id."
  }

  assert {
    condition     = azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"].body.properties.automationRunbookReceivers[0].managedIdentity == "None"
    error_message = "A runbook receiver set to None should send None."
  }

  assert {
    condition     = keys(azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"].body.properties) == ["automationRunbookReceivers", "eventHubReceivers", "logicAppReceivers"]
    error_message = "Only receiver types with a managed_identity set should be sent; the function receiver sets none."
  }
}

# A webhook receiver's managedIdentity is sent (the API takes it) and the check warns, since
# Microsoft does not list webhooks among the actions that use it.
run "webhook_managed_identity_warns" {
  command = plan

  variables {
    action_groups = {
      "ag-ldo-uks-tst-01" = {
        short_name = "platform"
        identity   = { type = "SystemAssigned" }
        webhook_receivers = [{
          name             = "Post to the bridge"
          service_uri      = "https://example.com/hooks/bridge"
          managed_identity = "SystemAssigned"
        }]
      }
    }
  }

  assert {
    condition     = azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"].body.properties.webhookReceivers[0].managedIdentity == "SystemAssigned"
    error_message = "A webhook receiver's managedIdentity should be sent."
  }

  expect_failures = [check.webhook_managed_identity_is_unsupported]
}

# The principal id comes from the write's response; null where the group has no system identity.
run "principal_id_output" {
  command = apply

  variables {
    action_groups = {
      "ag-ldo-uks-tst-01" = {
        short_name      = "platform"
        identity        = { type = "SystemAssigned" }
        email_receivers = [{ name = "Notify the team", email_address = "team@example.com" }]
      }

      "ag-ldo-uks-tst-02" = {
        short_name = "quiet"
        identity = {
          type         = "UserAssigned"
          identity_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-ldo-uks-tst-01"]
        }
        email_receivers = [{ name = "Notify the team", email_address = "team@example.com" }]
      }
    }
  }

  override_resource {
    target = azapi_update_resource.managed_identity["ag-ldo-uks-tst-01"]
    values = {
      output = { identity = { principalId = "11111111-1111-1111-1111-111111111111" } }
    }
  }

  override_resource {
    target = azapi_update_resource.managed_identity["ag-ldo-uks-tst-02"]
    values = {
      output = { identity = {} }
    }
  }

  assert {
    condition     = output.identity_principal_ids["ag-ldo-uks-tst-01"] == "11111111-1111-1111-1111-111111111111"
    error_message = "identity_principal_ids should carry the system-assigned identity's principal id."
  }

  assert {
    condition     = output.identity_principal_ids["ag-ldo-uks-tst-02"] == null
    error_message = "identity_principal_ids should be null for a user-assigned identity alone."
  }
}

# Validation: an identity type outside the four is refused.
run "rejects_unknown_identity_type" {
  command = plan

  variables {
    action_groups = {
      "ag-ldo-uks-tst-01" = {
        short_name      = "platform"
        identity        = { type = "SystemAssigned,UserAssigned" }
        email_receivers = [{ name = "Notify the team", email_address = "team@example.com" }]
      }
    }
  }

  expect_failures = [var.action_groups]
}

# Validation: a user-assigned type needs identity ids.
run "rejects_user_assigned_without_ids" {
  command = plan

  variables {
    action_groups = {
      "ag-ldo-uks-tst-01" = {
        short_name      = "platform"
        identity        = { type = "UserAssigned" }
        email_receivers = [{ name = "Notify the team", email_address = "team@example.com" }]
      }
    }
  }

  expect_failures = [var.action_groups]
}

# Validation: identity ids are refused without a user-assigned type.
run "rejects_ids_with_system_assigned" {
  command = plan

  variables {
    action_groups = {
      "ag-ldo-uks-tst-01" = {
        short_name = "platform"
        identity = {
          type         = "SystemAssigned"
          identity_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-ldo-uks-tst-01"]
        }
        email_receivers = [{ name = "Notify the team", email_address = "team@example.com" }]
      }
    }
  }

  expect_failures = [var.action_groups]
}

# Validation: a receiver's managed_identity is None, SystemAssigned or a principal id.
run "rejects_unknown_receiver_identity" {
  command = plan

  variables {
    action_groups = {
      "ag-ldo-uks-tst-01" = {
        short_name = "platform"
        identity   = { type = "SystemAssigned" }
        logic_app_receivers = [{
          name             = "Run the playbook"
          resource_id      = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.Logic/workflows/logic-ldo-uks-tst-01"
          callback_url     = "https://prod-00.uksouth.logic.azure.com/workflows/x/triggers/y/paths/invoke"
          managed_identity = "system"
        }]
      }
    }
  }

  expect_failures = [var.action_groups]
}

# Validation: SystemAssigned on a receiver needs identity set with SystemAssigned; unset is none.
run "rejects_receiver_identity_without_group_identity" {
  command = plan

  variables {
    action_groups = {
      "ag-ldo-uks-tst-01" = {
        short_name = "platform"
        logic_app_receivers = [{
          name             = "Run the playbook"
          resource_id      = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.Logic/workflows/logic-ldo-uks-tst-01"
          callback_url     = "https://prod-00.uksouth.logic.azure.com/workflows/x/triggers/y/paths/invoke"
          managed_identity = "SystemAssigned"
        }]
      }
    }
  }

  expect_failures = [var.action_groups]
}

# Validation: a group that uses the write needs unique receiver names.
run "rejects_duplicate_receiver_names" {
  command = plan

  variables {
    action_groups = {
      "ag-ldo-uks-tst-01" = {
        short_name        = "platform"
        identity          = { type = "SystemAssigned" }
        email_receivers   = [{ name = "Notify the on call team", email_address = "oncall@example.com" }]
        webhook_receivers = [{ name = "Notify the on call team", service_uri = "https://example.com/hooks/bridge" }]
      }
    }
  }

  expect_failures = [var.action_groups]
}

# Validation: an api-version before 2024-10-01-preview has no managed identity.
run "rejects_api_version_without_identity" {
  command = plan

  variables {
    action_group_api_version = "2023-01-01"
    action_groups = {
      "ag-ldo-uks-tst-01" = {
        short_name      = "platform"
        email_receivers = [{ name = "Notify the team", email_address = "team@example.com" }]
      }
    }
  }

  expect_failures = [var.action_group_api_version]
}
