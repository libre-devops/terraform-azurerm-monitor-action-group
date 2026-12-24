policytest {
  targets = ["monitor_action_group.policy.hcl"]
}

# What the module builds from a short name and one email receiver, as in its minimal example.
resource "azurerm_monitor_action_group" "with_an_email_receiver" {
  attrs = {
    enabled                     = true
    arm_role_receiver           = []
    automation_runbook_receiver = []
    azure_app_push_receiver     = []
    azure_function_receiver     = []
    email_receiver              = [{ name = "Notify the platform team", email_address = "platform@example.com" }]
    event_hub_receiver          = []
    itsm_receiver               = []
    logic_app_receiver          = []
    sms_receiver                = []
    voice_receiver              = []
    webhook_receiver            = []
  }
}

# Any kind of receiver will do.
resource "azurerm_monitor_action_group" "webhook_only" {
  attrs = {
    enabled                     = true
    arm_role_receiver           = []
    automation_runbook_receiver = []
    azure_app_push_receiver     = []
    azure_function_receiver     = []
    email_receiver              = []
    event_hub_receiver          = []
    itsm_receiver               = []
    logic_app_receiver          = []
    sms_receiver                = []
    voice_receiver              = []
    webhook_receiver            = [{ name = "Post to the bridge", service_uri = "https://example.com/hooks/bridge" }]
  }
}

resource "azurerm_monitor_action_group" "silenced" {
  expect_failure = true
  attrs = {
    enabled                     = false
    arm_role_receiver           = []
    automation_runbook_receiver = []
    azure_app_push_receiver     = []
    azure_function_receiver     = []
    email_receiver              = [{ name = "Notify the platform team", email_address = "platform@example.com" }]
    event_hub_receiver          = []
    itsm_receiver               = []
    logic_app_receiver          = []
    sms_receiver                = []
    voice_receiver              = []
    webhook_receiver            = []
  }
}

# What the module builds from a short name alone, the only required input. Its own check warns as well.
resource "azurerm_monitor_action_group" "no_receivers" {
  expect_failure = true
  attrs = {
    enabled                     = true
    arm_role_receiver           = []
    automation_runbook_receiver = []
    azure_app_push_receiver     = []
    azure_function_receiver     = []
    email_receiver              = []
    event_hub_receiver          = []
    itsm_receiver               = []
    logic_app_receiver          = []
    sms_receiver                = []
    voice_receiver              = []
    webhook_receiver            = []
  }
}
