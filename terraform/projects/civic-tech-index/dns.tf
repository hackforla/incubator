// civictechindex.org. The apex is an S3 website bucket; api reaches incubator-prod-lb, and
// api-stage the Azure Web App (hackforla/incubator#316). Note the apex serves over plain
// HTTP only -- S3 website endpoints do not support TLS, which is a property of the hosting
// choice rather than a missing record. See hackforla/incubator#183.
//
// test.civictechindex.org pointed at the load balancer with no listener rule behind it,
// so it only ever reached the default redirect to www.hackforla.org. It was deleted in
// August 2026, along with stage.api.civictechindex.org -- see environment-stage.tf.

resource "aws_route53_zone" "this" {
  name = "civictechindex.org"

  // The live zone has an empty comment. The provider defaults this attribute to
  // "Managed by Terraform", so omitting it would plan a change against a live zone.
  comment = ""

  // Destroying a hosted zone discards its delegation NS set. A recreated zone gets
  // different nameservers, so the outage is not recoverable from Terraform.
  lifecycle {
    prevent_destroy = true
  }
}

// Alias to the S3 website endpoint, not to the bucket. Z3BJ6K6RIION7M is the hosted
// zone id of the us-west-2 S3 website service. The bucket moved from us-west-1 to
// us-west-2 in August 2026 and this record was converted from a plain A record at
// 52.219.116.83 to the alias below at the same time.
resource "aws_route53_record" "apex" {
  zone_id = aws_route53_zone.this.zone_id
  name    = "civictechindex.org"
  type    = "A"

  alias {
    name                   = "s3-website-us-west-2.amazonaws.com."
    zone_id                = "Z3BJ6K6RIION7M"
    evaluate_target_health = false
  }
}

// api moved into dns-entry for the move to Azure (hackforla/incubator#317), the same way as
// api-stage below. The moved block targets www without [0]: dns-entry's own moved block
// carries it on to www[0], and targeting www[0] here conflicts with it.
module "api_dns" {
  source        = "../../modules/dns-entry"
  zone_id       = aws_route53_zone.this.zone_id
  subdomain     = "api"
  azure_enabled = true
  azure_web_app = module.backend_prod_service.azure_web_app
  target        = "aws"
}

moved {
  from = aws_route53_record.api
  to   = module.api_dns.aws_route53_record.www
}

// api-stage moved into dns-entry for the move to Azure (hackforla/incubator#316).
// azure_enabled writes the asuid TXT record and binds the hostname to the Web App;
// target = "azure" is the cutover. The moved block makes Terraform delete the old record
// before creating the new one: the module names it "api-stage" rather than the full name,
// which forces a replacement.
module "api_stage_dns" {
  source        = "../../modules/dns-entry"
  zone_id       = aws_route53_zone.this.zone_id
  subdomain     = "api-stage"
  azure_enabled = true
  azure_web_app = module.backend_stage_service.azure_web_app
  target        = "azure"
}

moved {
  from = aws_route53_record.api_stage
  # No [0]: dns-entry's own moved block carries www on to www[0]. Targeting www[0] here
  # conflicts with it ("Ambiguous move statements").
  to = module.api_stage_dns.aws_route53_record.www
}

// The DNS validation record for the *.civictechindex.org certificate used to be declared
// here. It moved to the acm-certificate module in certificate.tf, which owns the
// certificate, its validation records and its load balancer attachment together.
// See hackforla/incubator#185.
