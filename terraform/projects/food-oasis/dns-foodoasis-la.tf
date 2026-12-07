// foodoasis.la. This zone started as a copy of the live Cloudflare zone
// (hackforla/incubator#285). Its web names, the bare domain, www and the seven region names,
// are dns-entry calls in environment-stage.tf and environment-prod.tf, and match
// foodoasis.net's (hackforla/devops#238, hackforla/incubator#322). What each record is:
// hackforla/devops#236.
//
// search, staging, vote and mail were deliberately not copied. None of them serves
// anything. See hackforla/incubator#285.

resource "aws_route53_zone" "foodoasis_la" {
  name = "foodoasis.la"

  // The provider defaults this attribute to "Managed by Terraform".
  comment = "foodoasis.la - Food Oasis. Copied from Cloudflare, hackforla/incubator#285"

  // Destroying a hosted zone discards its delegation NS set. A recreated zone gets
  // different nameservers, so the outage is not recoverable from Terraform.
  lifecycle {
    prevent_destroy = true
  }
}

// @foodoasis.la email is hosted by Zoho. These three records are copied unchanged.
resource "aws_route53_record" "foodoasis_la_mx" {
  zone_id = aws_route53_zone.foodoasis_la.zone_id
  name    = "foodoasis.la"
  type    = "MX"
  ttl     = 300
  records = ["10 mx.zoho.com", "20 mx2.zoho.com"]
}

resource "aws_route53_record" "foodoasis_la_txt" {
  zone_id = aws_route53_zone.foodoasis_la.zone_id
  name    = "foodoasis.la"
  type    = "TXT"
  ttl     = 300
  records = [
    "v=spf1 include:zoho.com ~all",
    "google-site-verification=tyXNoLKw2VjgRglbyodhn048nLisVaCQRTIZDHWmcbw",
  ]
}

resource "aws_route53_record" "foodoasis_la_zoho_dkim" {
  zone_id = aws_route53_zone.foodoasis_la.zone_id
  name    = "zoho._domainkey.foodoasis.la"
  type    = "TXT"
  ttl     = 300
  records = ["v=DKIM1; k=rsa; p=MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQCdaiH0QCqMMD3Pbwp098rnWi7ydT8hcZUIwhs4+9gI6us5h54sqtTWFbSJUthQURzTcyau14qRFr1a+nj42t6foA4eSBNsSLLtIDkmlMo1LQhBjuS5hz1Ss+GJz0Gu+2wIZKWETP29AhR+6gONxraMoTcV/laoBCdYrIy1m6T3fQIDAQAB"]
}

