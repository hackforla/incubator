# The Azure resources lost their `count` when the AWS half was removed
# (hackforla/incubator#323), which left the module Azure-only.

moved {
  from = azurerm_user_assigned_identity.ci[0]
  to   = azurerm_user_assigned_identity.ci
}

moved {
  from = azapi_resource.ci_federated_credential[0]
  to   = azapi_resource.ci_federated_credential
}

moved {
  from = azurerm_role_assignment.registry_push[0]
  to   = azurerm_role_assignment.registry_push
}
