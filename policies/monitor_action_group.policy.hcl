# An action group has to be on and have a receiver before an alert reaches anybody. In an HCP Terraform or
# Terraform Enterprise policy set these policies check every azurerm_monitor_action_group in a plan,
# whichever module or resource block it comes from.
policy {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.0.0, < 6.0.0"
    }
  }
}

resource_policy "azurerm_monitor_action_group" "group_enabled" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.enabled == true
    error_message = "Set enabled to true, so that the receivers hear about alerts. Ignore this while the group is silenced on purpose."
  }
}

resource_policy "azurerm_monitor_action_group" "group_has_a_receiver" {
  enforcement_level = "advisory"

  locals {
    receivers = [
      attrs.arm_role_receiver,
      attrs.automation_runbook_receiver,
      attrs.azure_app_push_receiver,
      attrs.azure_function_receiver,
      attrs.email_receiver,
      attrs.event_hub_receiver,
      attrs.itsm_receiver,
      attrs.logic_app_receiver,
      attrs.sms_receiver,
      attrs.voice_receiver,
      attrs.webhook_receiver,
    ]
  }

  enforce {
    condition     = core::anytrue([for blocks in local.receivers : core::length(blocks) > 0])
    error_message = "Add at least one receiver block, such as email_receiver, or alerts sent to this group go nowhere. Ignore this for a group that is empty on purpose, to silence a rule."
  }
}
