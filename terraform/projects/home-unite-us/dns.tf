// homeunite.us. The apex, www and qa are production -- qa.homeunite.us is the hostname
// baked into the application's Cognito redirect URI, so it is production despite the
// name. All three are declared by dns-entry calls in environment-prod.tf since
// hackforla/incubator#321, and qa1.homeunite.us by one in environment-qa.tf. See
// hackforla/incubator#183.
//
// dev.homeunite.us was an A record pointing at 18.223.160.58, a Terragrunt-era host
// that no longer exists -- it answers on neither port 80 nor 443 and holds no instance
// or Elastic IP in this account in any region. It was deleted in August 2026. The apex
// pointed at the same dead address and was repointed at the load balancer in
// hackforla/incubator#183.

resource "aws_route53_zone" "this" {
  name = "homeunite.us"

  // Left over from the Terragrunt platform, which set this string on the zones it
  // created. It happens to match the provider default. Stated explicitly so it is
  // not "cleaned up" into a diff against a live zone.
  comment = "Managed by Terraform"

  // Destroying a hosted zone discards its delegation NS set. A recreated zone gets
  // different nameservers, so the outage is not recoverable from Terraform.
  lifecycle {
    prevent_destroy = true
  }
}

// homeunite.us, www.homeunite.us and qa.homeunite.us were declared here until
// hackforla/incubator#321 moved them into dns-entry calls in environment-prod.tf.

// The DNS validation record for the homeunite.us certificate used to be declared here. It
// moved to the acm-certificate module in certificate.tf, which owns the certificate, its
// validation records and its load balancer attachment together.
// See hackforla/incubator#185.
