# The CNAME gained `count = var.apex ? 0 : 1` when apex support was added
# (hackforla/incubator#313). This keeps every existing caller's record in place.

moved {
  from = aws_route53_record.www
  to   = aws_route53_record.www[0]
}

# The Azure resources lost their `count` when the module became Azure-only
# (hackforla/incubator#323).

moved {
  from = aws_route53_record.asuid[0]
  to   = aws_route53_record.asuid
}

moved {
  from = azurerm_app_service_custom_hostname_binding.this[0]
  to   = azurerm_app_service_custom_hostname_binding.this
}

moved {
  from = azurerm_app_service_managed_certificate.this[0]
  to   = azurerm_app_service_managed_certificate.this
}

moved {
  from = azurerm_app_service_certificate_binding.this[0]
  to   = azurerm_app_service_certificate_binding.this
}
