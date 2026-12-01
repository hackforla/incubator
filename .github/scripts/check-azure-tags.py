#!/usr/bin/env python3
"""Fail when a Terraform plan creates or updates a taggable Azure resource without managed-by.

The AWS provider stamps managed-by on everything through default_tags. azurerm can't
(hashicorp/terraform-provider-azurerm#13776), and azapi's default_tags are replaced,
not merged, when a resource sets its own tags. So the plan workflow runs this against
the plan's JSON form (dflook/terraform-plan's json_plan_path output) instead.

    python3 check-azure-tags.py <plan.json>

How "taggable" is decided, from the planned values alone:
- azurerm: the resource has a `tags` attribute. Its tags must contain managed-by.
- azapi: every azapi_resource has a `tags` attribute, but the provider only fills in
  default_tags for resource types that support tags. So null or empty tags mean an
  untaggable type and are skipped; non-empty tags without managed-by mean the
  resource's own tags replaced the defaults, which fails.

Prints resource addresses only, never values: plans can hold secrets.
"""
import json
import sys

TAG = "managed-by"
AZURE_PROVIDERS = {
    "registry.terraform.io/hashicorp/azurerm": "azurerm",
    "registry.terraform.io/azure/azapi": "azapi",
}


def has_tag(tags, unknown_tags):
    """True if managed-by is set, or will be once apply resolves an unknown value."""
    if isinstance(tags, dict) and TAG in tags:
        return True
    return isinstance(unknown_tags, dict) and unknown_tags.get(TAG) is True


def main(path):
    with open(path, encoding="utf-8") as f:
        plan = json.load(f)

    missing, unverifiable, checked = [], [], 0
    for rc in plan.get("resource_changes", []):
        provider = AZURE_PROVIDERS.get(rc.get("provider_name", "").lower())
        change = rc.get("change", {})
        actions = change.get("actions", [])
        if provider is None or rc.get("mode") != "managed":
            continue
        if "create" not in actions and "update" not in actions:
            continue
        after = change.get("after") or {}
        if "tags" not in after:
            continue  # no tags attribute: not taggable
        tags = after.get("tags")
        unknown = (change.get("after_unknown") or {}).get("tags")
        if unknown is True:
            unverifiable.append(rc["address"])  # whole map only known after apply
            continue
        if provider == "azapi" and not tags and not unknown:
            continue  # default_tags not applied: untaggable resource type
        checked += 1
        if not has_tag(tags, unknown):
            missing.append(rc["address"])

    for address in unverifiable:
        print(f"::warning::{address}: tags are only known after apply, so {TAG} can't be checked")
    for address in missing:
        print(f"::error::{address} has no {TAG} tag. azurerm: add tags = local.azure_tags. "
              f"azapi: own tags replace default_tags, so merge local.azure_tags into them.")
    print(f"Checked {checked} taggable Azure resource change(s); {len(missing)} missing {TAG}.")
    return 1 if missing else 0


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: check-azure-tags.py <plan.json>")
    sys.exit(main(sys.argv[1]))
