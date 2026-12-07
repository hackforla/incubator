// foodoasis.net. This zone started as a copy of the zone Z05347102APWJD0S0P604 in the
// Food Oasis account (470363915259), and has been the live one since the domain's
// nameservers moved here on 2026-11-23 (hackforla/incubator#294). The web names point at
// the load balancer: the staging names from environment-stage.tf (hackforla/devops#237), and
// the production names from environment-prod.tf and the bare domain below
// (hackforla/devops#238). The email records for the incubator's SES identity are in
// ses.tf, and the certificate's validation record in certificate.tf.
//
// The records that existed only for the old hosting (Heroku, SendGrid, the Food Oasis
// account's SES identity and Amplify) were removed in hackforla/devops#239.
// bastion.foodoasis.net was never copied (hackforla/incubator#283). What each record was:
// hackforla/devops#236.

resource "aws_route53_zone" "this" {
  name = "foodoasis.net"

  // The provider defaults this attribute to "Managed by Terraform".
  comment = "foodoasis.net - Food Oasis. Copied from Z05347102APWJD0S0P604 (account 470363915259), hackforla/incubator#283"

  // Destroying a hosted zone discards its delegation NS set. A recreated zone gets
  // different nameservers, so the outage is not recoverable from Terraform.
  lifecycle {
    prevent_destroy = true
  }
}

// The bare domain is served by the production service directly, like homeunite.us. Until
// hackforla/devops#238 it pointed at the Amplify app food-oasis-client in the Food Oasis
// account, which only redirected it to www. The load balancer is IPv4 only, so there is no
// AAAA alias.
resource "aws_route53_record" "apex" {
  zone_id = aws_route53_zone.this.zone_id
  name    = "foodoasis.net"
  type    = "A"

  alias {
    name                   = data.aws_lb.incubator.dns_name
    zone_id                = data.aws_lb.incubator.zone_id
    evaluate_target_health = false
  }
}

resource "aws_route53_record" "dmarc" {
  zone_id = aws_route53_zone.this.zone_id
  name    = "_dmarc.foodoasis.net"
  type    = "TXT"
  ttl     = 300
  records = ["v=DMARC1; p=none;"]
}
