# The AWS resources gained `count = var.aws_enabled ? 1 : 0` with the Azure half
# (hackforla/incubator#313). These keep every existing caller's role, policy and
# attachment in place rather than destroying and recreating them.

moved {
  from = aws_iam_role.builder
  to   = aws_iam_role.builder[0]
}

moved {
  from = aws_iam_policy.builder
  to   = aws_iam_policy.builder[0]
}

moved {
  from = aws_iam_role_policy_attachment.this
  to   = aws_iam_role_policy_attachment.this[0]
}
