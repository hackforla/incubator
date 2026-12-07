/**
 * # container
 *
 * Runs a container -- a backend, frontend or fullstack application -- as a Linux Web App,
 * `hfla-<project>-<type>-<env>` (served at `<name>.azurewebsites.net`), on the incubator's shared
 * App Service plan. Pass the project's `azure-project` module as `azure_project`. The app:
 *
 * 1. Runs in sidecar mode (`linuxFxVersion = SITECONTAINERS`), with the application as its
 *    main container: `hflaincubator.azurecr.io/<project>/<application_type>:<azure_image_tag>`,
 *    pulled with the project identity. `azure_image_tag` defaults to the environment name.
 *    **The image must be in the registry before the app is created**: an app that can't pull
 *    keeps failing to start, and after about a dozen failures App Service blocks it for a few
 *    minutes.
 * 2. Gets `container_environment` as app settings, with `azure_container_environment`
 *    overriding entries by name, and each of `container_environment_secrets` as a Key Vault
 *    reference built from its `keyVaultSecretId` (the `secret` module's `key_vault_secret_id`
 *    output). Every container in the app sees every app setting.
 * 3. Uses `health_check_path`, keeps container logs for `azure_log_retention_days`, enforces
 *    HTTPS and TLS 1.2, and has FTP and basic-auth publishing turned off.
 * 4. Grants Website Contributor on itself to each of `azure_ci_principal_ids` (the
 *    project's CI identity, from `cicd_integration`), so a deploy workflow can restart it.
 *    Azure has no built-in role that grants only restart.
 *
 * Point a hostname at the app with the `dns-entry` module, passing the `azure_web_app` output.
 *
 * Until hackforla/incubator#323 the module also ran the container on the AWS ECS platform, with
 * `aws_enabled`/`azure_enabled` inputs that let a project run on both clouds during the Azure
 * migration (hackforla/incubator#305). That platform is gone, so the ECS half went with it.
 *
 * ## The credential sidecar
 *
 * `azure_sidecar_enabled` adds the Azure-to-AWS credential sidecar
 * (`utilities/azure-aws-oidc-sidecar`) and points the app's AWS SDK at it, so the app gets
 * AWS credentials with no code change. The sidecar assumes this container's **task role**,
 * `ecs-container-<project>-<type>-<env>` (named for the ECS platform it was created for),
 * which trusts the Entra OIDC provider, checking the shared audience and the project identity.
 * Everything the role is allowed to do, including policies callers attach through
 * `task_role_name`, therefore works from the app. The role exists only with the sidecar.
 *
 * ## Apex domains
 *
 * Set `azure_apex = true` for an app that serves an apex domain (e.g. `vrms.io`), whose
 * A record points at the app's inbound IP. The app is then created from a second, identical
 * resource block that carries `prevent_destroy`, because `prevent_destroy` can't be set from a
 * variable. Changing `azure_apex` on an existing app moves it between the two blocks, which
 * needs a one-off `moved` block or the app is destroyed and recreated.
 *
 * ## Giving a project an S3 bucket its container can reach
 *
 * The task role already allows `s3:ListBucket`, `s3:GetObject`, `s3:PutObject` and
 * `s3:DeleteObject` on any bucket tagged with this project's name, so a new bucket needs no
 * change to this module and no change to the policy. It needs three things of its own, in
 * the project's own directory:
 *
 * 1. `aws_s3_bucket` -- the bucket itself.
 * 2. `tags = { project = local.project_name }` on it. The value is the HfLA project name,
 *    never an application or repository name; see the `project` tag standard in
 *    DR-Machine-to-machine-IAM-scoping.
 * 3. `aws_s3_bucket_abac` with `status = "Enabled"`. **Without this the bucket is
 *    unreachable**, because S3 does not evaluate tag conditions against a bucket that has
 *    not opted in to attribute-based access control. The failure is silent: the policy
 *    looks correct and the container gets AccessDenied.
 *
 * Enabling ABAC also changes how that bucket's tags are managed -- `PutBucketTagging` and
 * `DeleteBucketTagging` stop working in favour of `TagResource` and `UntagResource`. The
 * provider handles this on its own, using the S3 Control tagging APIs when the caller holds
 * `s3:TagResource`, `s3:UntagResource` and `s3:ListTagsForResource`. `incubator-tf-apply`
 * and `incubator-tf-plan` both do, so there is nothing to grant; a future CI role scoped
 * more tightly than either would need those three actions added.
 *
 * A bucket belonging to no single project -- the Terraform state buckets, the CloudTrail log
 * buckets -- correctly carries no `project` tag and wants no ABAC opt-in. Leaving ABAC
 * disabled is what keeps it out of reach of every task role.
 *
 * ## Cognito
 *
 * The task role allows `AdminGetUser`, `AdminCreateUser`, `AdminAddUserToGroup` and
 * `AdminDeleteUser` on any user pool tagged with this project's name. Cognito needs no
 * per-resource opt-in, so tagging the pool is the whole of it.
 *
 * Those four are the only Cognito operations that need IAM at all. An application's other
 * calls -- `SignUp`, `ConfirmSignUp`, `ResendConfirmationCode`, `InitiateAuth`,
 * `RespondToAuthChallenge`, `GetUser`, `GlobalSignOut`, `ForgotPassword`,
 * `ConfirmForgotPassword` -- are unauthenticated APIs that authorize against the end user's
 * own credentials. They work with no role permissions and cannot be restricted by adding
 * any, so an application failing on one of those has a different problem.
 */

// terraform-docs-ignore

locals {
  envappname = "${var.project_name}-${var.application_type}-${var.environment}"

  # The Entra tenant's IAM OIDC provider (hackforla/devops-security#236) and the shared
  # audience apps request, the client ID of incubator-aws-credential-audience
  # (terraform/platform/azure-main.tf). Both are fixed for the life of the tenant and the
  # app registration; if the registration is ever recreated, update it here and in
  # hackforla/devops-security.
  entra_oidc_issuer  = "sts.windows.net/8d4de52f-0fe7-43d5-a950-f268f4a09ead/"
  azure_aws_audience = "bb422364-5f6c-4950-bc83-170463db0a53"
}

// The task role the credential sidecar assumes. Every identity in the tenant can get a token
// for the shared audience, so checking sub (the project identity's principal ID) is what stops
// any other Azure app assuming it.
resource "aws_iam_role" "instance" {
  count = var.azure_sidecar_enabled ? 1 : 0

  name = "ecs-container-${local.envappname}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AzureCredentialSidecar"
        Action = "sts:AssumeRoleWithWebIdentity"
        Effect = "Allow"
        Principal = {
          Federated = "arn:aws:iam::035866691871:oidc-provider/${local.entra_oidc_issuer}"
        }
        Condition = {
          StringEquals = {
            "${local.entra_oidc_issuer}:aud" = local.azure_aws_audience
            "${local.entra_oidc_issuer}:sub" = var.azure_project.identity_principal_id
          }
        }
      },
    ]
  })

  tags = {
    project = var.project_name
  }
}

resource "aws_iam_policy" "container_policy" {
  count = var.azure_sidecar_enabled ? 1 : 0

  name        = "${var.project_name}-${var.application_type}-${var.environment}-task-policy"
  description = ""
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # The project's own buckets, authorized by the bucket's `project` tag rather than
        # by name, so a project that gains a bucket later needs no policy change here.
        #
        # One condition covers both ARNs: on an object ARN, aws:ResourceTag reads the tags
        # of the *bucket* the object is in, not of the object. aws:ResourceTag is used over
        # the equivalent s3:BucketTag to match DR-Machine-to-machine-IAM-scoping decision 5;
        # the two differ only when access points are involved, and this account has none.
        #
        # This statement grants nothing until ABAC is enabled on a bucket with
        # aws_s3_bucket_abac -- S3 does not evaluate tag conditions against a bucket that
        # has not opted in, so an un-opted-in bucket matches nothing and stays unreachable.
        # The Null condition restates that fail-closed intent rather than adding to it.
        Sid    = "ProjectBucketAccess"
        Effect = "Allow"
        Action = [
          "s3:ListBucket",
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
        ]
        Resource = [
          "arn:aws:s3:::*",
          "arn:aws:s3:::*/*",
        ]
        Condition = {
          StringEquals = { "aws:ResourceTag/project" = var.project_name }
          Null         = { "aws:ResourceTag/project" = "false" }
        }
      },
      {
        # The project's own Cognito user pools. Unlike S3, Cognito evaluates tag conditions
        # with no per-resource opt-in.
        #
        # Only these four operations need IAM. The rest of the Cognito surface an
        # application calls -- SignUp, ConfirmSignUp, ResendConfirmationCode, InitiateAuth,
        # RespondToAuthChallenge, GetUser, GlobalSignOut, ForgotPassword and
        # ConfirmForgotPassword -- are unauthenticated APIs that authorize against the
        # end user's own credentials, so granting them to the role would buy nothing.
        Sid    = "ProjectCognitoAdmin"
        Effect = "Allow"
        Action = [
          "cognito-idp:AdminGetUser",
          "cognito-idp:AdminCreateUser",
          "cognito-idp:AdminAddUserToGroup",
          "cognito-idp:AdminDeleteUser",
        ]
        Resource = "arn:aws:cognito-idp:us-west-2:035866691871:userpool/*"
        Condition = {
          StringEquals = { "aws:ResourceTag/project" = var.project_name }
        }
      },
    ]
  })
}

resource "aws_iam_role_policy_attachment" "task_policy" {
  count = var.azure_sidecar_enabled ? 1 : 0

  role       = aws_iam_role.instance[0].name
  policy_arn = aws_iam_policy.container_policy[0].arn
}
