// foodoasis.net. This zone started as a copy of the zone Z05347102APWJD0S0P604 in the
// Food Oasis account (470363915259), and has been the live one since the domain's
// nameservers moved here on 2026-11-23 (hackforla/incubator#294). The web names, the bare
// domain included, are dns-entry calls in environment-stage.tf and environment-prod.tf
// (hackforla/devops#237, #238, hackforla/incubator#322). The email records for the incubator's SES identity are in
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
// account, which only redirected it to www. Its record is a dns-entry call in
// environment-prod.tf since hackforla/incubator#322.

resource "aws_route53_record" "dmarc" {
  zone_id = aws_route53_zone.this.zone_id
  name    = "_dmarc.foodoasis.net"
  type    = "TXT"
  ttl     = 300
  records = ["v=DMARC1; p=none;"]
}
