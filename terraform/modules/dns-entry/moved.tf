# The CNAME gained `count = var.apex ? 0 : 1` when apex support was added
# (hackforla/incubator#313). This keeps every existing caller's record in place.

moved {
  from = aws_route53_record.www
  to   = aws_route53_record.www[0]
}
