# The security group and its rules gained count when bridge mode was added
# (hackforla/incubator#252). Without these, every existing awsvpc service would plan to
# destroy and recreate them.

moved {
  from = aws_security_group.container
  to   = aws_security_group.container[0]
}

moved {
  from = aws_vpc_security_group_ingress_rule.container_ingress_port
  to   = aws_vpc_security_group_ingress_rule.container_ingress_port[0]
}

moved {
  from = aws_vpc_security_group_egress_rule.allow_all_traffic
  to   = aws_vpc_security_group_egress_rule.allow_all_traffic[0]
}

# These gained `count` with the Azure half (hackforla/incubator#313): the ECS resources
# behind aws_enabled, the task role and its policy behind local.task_role_enabled.

moved {
  from = aws_lb_target_group.this
  to   = aws_lb_target_group.this[0]
}

moved {
  from = aws_lb_listener_rule.static
  to   = aws_lb_listener_rule.static[0]
}

moved {
  from = aws_iam_role.instance
  to   = aws_iam_role.instance[0]
}

moved {
  from = aws_iam_policy.container_policy
  to   = aws_iam_policy.container_policy[0]
}

moved {
  from = aws_iam_role_policy_attachment.task_policy
  to   = aws_iam_role_policy_attachment.task_policy[0]
}

moved {
  from = aws_cloudwatch_log_group.this
  to   = aws_cloudwatch_log_group.this[0]
}

moved {
  from = aws_iam_role.execution
  to   = aws_iam_role.execution[0]
}

moved {
  from = aws_iam_policy.execution_policy
  to   = aws_iam_policy.execution_policy[0]
}

moved {
  from = aws_iam_role_policy_attachment.execution_policy
  to   = aws_iam_role_policy_attachment.execution_policy[0]
}

moved {
  from = aws_ecs_task_definition.task
  to   = aws_ecs_task_definition.task[0]
}
