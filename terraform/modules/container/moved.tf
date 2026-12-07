# These lost their `count` when the module became Azure-only (hackforla/incubator#323). The
# moved blocks from earlier refactors pointed at ECS resources that no longer exist, and went
# with them.

moved {
  from = azapi_resource.main_container[0]
  to   = azapi_resource.main_container
}

moved {
  from = azapi_update_resource.logs[0]
  to   = azapi_update_resource.logs
}
