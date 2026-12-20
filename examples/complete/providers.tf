provider "azurerm" {
  features {}

  # azurerm 5 registers no resource providers by default, so name the ones this example needs.
  resource_providers_to_register = [
    "Microsoft.Insights",
  ]

  storage_use_azuread = true
  use_oidc            = true
}

# azapi writes the paging group's managed identity, which azurerm cannot. Microsoft.Insights is
# registered by the azurerm provider block above.
provider "azapi" {
  use_oidc = true
}
