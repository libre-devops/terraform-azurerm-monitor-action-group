output "identity_principal_ids" {
  description = "Map of action group name to the principal id of its system-assigned identity, from the managed identity write (null for a group whose identity is unset, None or UserAssigned only). Unknown at plan whenever the write runs again, which is after every change azurerm makes to the group."
  value = {
    for k, g in var.action_groups : k => (
      strcontains(try(g.identity.type, "None"), "SystemAssigned") ? try(azapi_update_resource.managed_identity[k].output.identity.principalId, null) : null
    )
  }
}

# The outputs that hand a group on wait for the managed identity write, so nothing is pointed at a
# group before its identity is in place.
output "ids" {
  description = "Map of action group name to its resource id."
  value       = { for k, v in azurerm_monitor_action_group.this : k => v.id }

  depends_on = [azapi_update_resource.managed_identity]
}

output "ids_zipmap" {
  description = "Map of action group name to a { name, id } object, for passing where both are needed together."
  value       = { for k, v in azurerm_monitor_action_group.this : k => { name = v.name, id = v.id } }

  depends_on = [azapi_update_resource.managed_identity]
}

output "names" {
  description = "The action group names."
  value       = keys(azurerm_monitor_action_group.this)
}

output "resource_group_name" {
  description = "Resource group name parsed from resource_group_id."
  value       = local.rg_name
}

output "short_names" {
  description = "Map of action group name to its short name."
  value       = { for k, v in azurerm_monitor_action_group.this : k => v.short_name }
}

output "subscription_id" {
  description = "Subscription id parsed from resource_group_id."
  value       = local.rg.subscription_id
}

output "tags" {
  description = "The tags applied to the action groups."
  value       = var.tags
}
