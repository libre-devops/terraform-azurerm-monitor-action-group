terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    # Only for the managed identity write. No azapi call is made for a group that leaves identity
    # and every receiver's managed_identity unset. 2.2.0 is the first azapi that merges and reads
    # back list items by name, which the write relies on for the receivers; its embedded schema has
    # Microsoft.Insights/actionGroups 2024-10-01-preview (since 2.1.0), and azapi_update_resource
    # sends only the properties that schema knows.
    azapi = {
      source  = "Azure/azapi"
      version = ">= 2.2.0, < 3.0.0"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.0.0, < 6.0.0"
    }
  }
}
