# The SSM parameter gained `count = var.aws_enabled ? 1 : 0` with the Azure half
# (hackforla/incubator#313). This keeps every existing caller's parameter, and its value,
# in place rather than destroying and recreating it.

moved {
  from = aws_ssm_parameter.this
  to   = aws_ssm_parameter.this[0]
}
