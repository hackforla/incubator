# TEMPORARY - hackforla/incubator#309. Proves the plan workflow's Azure tag check fails
# on an untagged resource. On a throwaway branch only; never merged, never applied.
resource "azurerm_resource_group" "tag_check_test" {
  name     = "tag-check-test"
  location = "westus2"
}
