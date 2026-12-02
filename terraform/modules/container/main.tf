/**
 * # container
 *
 * This module sets up a running container within ECS. This could be a backend, frontend,
 * or fullstack container
 * 
 * Some things to watch out for:
 * 1. `listener_priority` - determines the order that load balancer rules run in when
 * forwarding traffic to the service. If you have a backend that runs with the path `/api/v1`,
 * and a frontend that just runs with `/`, make sure that the backend has a lower listener
 * priority than the frontend, otherwise all traffic will be sent to the frontend.
 *
 * ## Azure
 *
 * `aws_enabled` (default `true`) and `azure_enabled` (default `false`) choose where the
 * container runs, so a project can run on both clouds while it migrates and drop AWS
 * afterwards. **Turning `aws_enabled` off destroys the ECS service**, its task definition,
 * target group, listener rule, log group and execution role.
 *
 * With `azure_enabled`, the container also runs as a Linux Web App, `hfla-<project>-<type>-<env>`
 * (served at `<name>.azurewebsites.net`), on the shared App Service plan. Pass the project's
 * `azure-project` module as `azure_project`. The app:
 *
 * 1. Runs in sidecar mode (`linuxFxVersion = SITECONTAINERS`), with the application as its
 *    main container: `hflaincubator.azurecr.io/<project>/<application_type>:<azure_image_tag>`,
 *    pulled with the project identity. `azure_image_tag` defaults to the environment name.
 *    **The image must be in the registry before `azure_enabled` is set**: an app that
 *    can't pull keeps failing to start, and after about a dozen failures App Service blocks
 *    it for a few minutes.
 * 2. Gets `container_environment` as app settings, with `azure_container_environment`
 *    overriding entries by name (e.g. a database host that differs between the clouds), and
 *    each of `container_environment_secrets` as a Key Vault reference built from its
 *    `keyVaultSecretId` (the `secret` module's `key_vault_secret_id` output). Every container
 *    in the app sees every app setting.
 * 3. Uses `health_check_path`, keeps container logs for `azure_log_retention_days`, enforces
 *    HTTPS and TLS 1.2, and has FTP and basic-auth publishing turned off.
 * 4. Grants Website Contributor on itself to each of `azure_ci_principal_ids` (the
 *    project's CI identity, from `cicd_integration`), so a deploy workflow can restart it.
 *    Azure has no built-in role that grants only restart.
 *
 * ### The credential sidecar
 *
 * `azure_sidecar_enabled` adds the Azure-to-AWS credential sidecar
 * (`utilities/azure-aws-oidc-sidecar`) and points the app's AWS SDK at it, so the app gets
 * AWS credentials with no code change. The sidecar assumes this container's **task role**,
 * the same role ECS uses: the role gains a second trust statement for the Entra OIDC
 * provider, checking the shared audience and the project identity. Everything the role is
 * allowed to do, including policies callers attach through `task_role_name`, therefore
 * works on Azure too. The task role exists while either ECS or the sidecar needs it.
 *
 * ### Apex domains
 *
 * Set `azure_apex = true` for an app that serves an apex domain (e.g. `vrms.io`), whose
 * A record points at the app's inbound IP. The app is then created from a second, identical
 * resource block that carries `prevent_destroy`, because `prevent_destroy` can't be set from a
 * variable. Changing `azure_apex` on an existing app moves it between the two blocks, which
 * needs a one-off `moved` block or the app is destroyed and recreated.
 *
 * ## Network modes
 *
 * `network_mode` is `awsvpc` by default. Each task then gets its own ENI, its own private
 * IP and its own security group, and the target group registers that IP. ENI slots per
 * instance are limited and ECS cannot binpack on them, which is what caps how many tasks a
 * host can hold. Fargate supports only `awsvpc`.
 *
 * `bridge` puts the task on Docker's bridge network on the host instead, and changes four
 * things:
 *
 * 1. No ENI. The task shares the host's interface, so it does not use an ENI slot.
 * 2. A random host port. `hostPort` is `0`, so Docker picks a free one. A fixed host port
 *    would collide, because several services listen on the same container port.
 * 3. `instance` targets. The target group registers the host and that random port, and
 *    health checks follow it on `traffic-port`.
 * 4. No security group of its own. The module creates none, and the task sits behind the
 *    host's security group, the VPC default group, which allows all inbound traffic. The
 *    hosts are in private subnets, so that is not reachable from the internet.
 *
 * Containers on the bridge network cannot reach the host's instance credentials only
 * because the hosts set an instance metadata hop limit of 1 (hackforla/incubator#251).
 *
 * Switching a service changes `target_type`, which is part of `local.tg_suffix`, so it gets
 * a new target group stood up beside the old one.
 *
 * ## How the target group name is built
 *
 * An ELB target group name cannot exceed 32 characters. That limit is verified against
 * live AWS rather than assumed: `describe-target-groups` accepts a 32-character name and
 * returns `TargetGroupNotFound`, and rejects a 33-character one with
 * `ValidationError: Target group name ... cannot be longer than '32' characters`.
 *
 * `name_prefix` on `aws_lb_target_group` is not an alternative -- the provider rejects it
 * above 6 characters, which is far too short to carry a project, an application type and
 * an environment.
 *
 * So the module derives the name itself, from a ladder of candidates. The first one that
 * fits in 32 characters wins:
 *
 * 1. `<project>-<application_type>-<environment>-<hash>` -- the full, readable name. Every
 *    target group in the account uses this today except civic-tech-index's and
 *    civic-tech-jobs', which fall to rung 2.
 * 2. `<initials>-<abbr>-<environment>-<hash>` -- the project reduced to the initials of its
 *    hyphen-separated words and the application type to two letters. These are abbreviated
 *    *together*, rather than trying the application type alone first, so that a name which
 *    overflows drops to something obviously abbreviated instead of a near-miss that still
 *    reads like the full name.
 * 3. `<initials, 14 max>-<md5 of the full name, 8>-<hash>` -- at most 27 characters, so it
 *    always fits. This exists for a single-word project name too long for rung 2, and is
 *    unreachable in practice. Do not drop it because no current project reaches it: without
 *    it, such a name fails at apply with an AWS `ValidationError` instead of producing a
 *    legal, deterministic name.
 *
 * Rung 3 carries two independent hashes, which looks redundant and is not. They hash
 * different things for different reasons: `md5` of the full name distinguishes two projects
 * whose initials collide, and `local.tg_suffix` changes whenever an attribute forces the
 * target group to be replaced.
 *
 * Rungs 1 and 2 have no such collision resistance -- two projects whose initials, abbreviated
 * application type and environment all coincide would produce the same rung-2 name, and the
 * ladder does not detect that. No current pair collides. If one ever does, AWS refuses the
 * duplicate at apply time.
 *
 * Only the target group name is abbreviated. `local.envappname` still spells the application
 * type out in full, because it names the ECS service, task-definition family, log group,
 * security group and IAM role, none of which is length-constrained.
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

  # Conditionals for container compute resources
  # 0 CPU means unlimited cpu access
  # 0 memory is invalid, thus it defaults to 128mb
  container_cpu    = var.container_cpu 
  container_memory = var.container_memory

  # EC2 deliberately omits task-level cpu/memory. Task-level memory is a hard cap AND is
  # what the scheduler subtracts from a host, so setting it would override the soft
  # container-level memoryReservation below and undo the packing. Fargate requires both.
  task_cpu    = local.is_fargate ? var.container_cpu : null
  task_memory = local.is_fargate ? var.container_memory : null

  is_fargate = var.launch_type == "fargate"

  # prod must keep a task serving throughout a deploy, so the host always needs room for a
  # second copy of the task's memory reservation. Non-prod may drop to zero, which lets a
  # deploy proceed even when the host has no memory to spare.
  deployment_min = var.deployment_minimum_healthy_percent != null ? var.deployment_minimum_healthy_percent : (var.environment == "prod" ? 100 : 0)
  # max stays 200 everywhere: prod needs it to start the new task before stopping the old,
  # and non-prod's 0/200 still lets a deploy fall back to stop-then-start when the host has
  # no spare memory, rather than deadlocking on placement.
  deployment_max = var.deployment_maximum_percent != null ? var.deployment_maximum_percent : 200

  # Memory is the scarce resource on the single host. Binpacking on it keeps tasks on as few
  # hosts as possible, so when the group briefly runs two -- while an instance is replaced --
  # tasks consolidate onto one instead of spreading across both.
  placement_strategies = local.is_fargate ? [] : [
    { type = "binpack", field = "memory" },
  ]

  is_bridge         = var.network_mode == "bridge"
  task_network_mode = var.network_mode

  # vpc_id, tg_protocol and target_type are referenced both by the resources below and by
  # tg_suffix, so they live here to keep the two from drifting apart.
  vpc_id      = "vpc-0bec93a4d80243845"
  tg_protocol = "HTTP"
  # A bridge task has no IP of its own, so the target group registers the host instead.
  target_type = local.is_bridge ? "instance" : "ip"

  # A target group name is capped at 32 characters and name_prefix is rejected above 6, so
  # neither Terraform's own prefix mechanism nor a longer suffix fits. This is a 3-character
  # hash of exactly the attributes that force a replacement, so anything that replaces the
  # target group also changes its name -- which is what lets create_before_destroy stand the
  # new group up beside the old one instead of failing with DuplicateTargetGroupName.
  #
  # KEEP IN SYNC: every ForceNew attribute this module sets on aws_lb_target_group must
  # appear in this list. Adding one without adding it here silently reintroduces the
  # duplicate-name failure. Three characters is the maximum that fits --
  # home-unite-us-fullstack-prod-596 is exactly 32.
  tg_suffix = substr(sha1(jsonencode([var.container_port, local.tg_protocol, local.target_type, local.vpc_id])), 0, 3)

  # Initials of the project: the first letter of each hyphen-separated word, so
  # civic-tech-index -> cti and home-unite-us -> huu. A single-word name has no initials
  # worth taking -- vrms would become "v" -- so it is returned whole instead.
  tg_initials = length(split("-", var.project_name)) > 1 ? join("", [for w in split("-", var.project_name) : substr(w, 0, 1)]) : var.project_name

  # The input is its own default, so an application_type not listed here passes through
  # unchanged rather than disappearing.
  tg_app_abbr = lookup({ fullstack = "fs", backend = "be", frontend = "fe" }, var.application_type, var.application_type)

  # See the header comment for what each rung is for. tg_name takes the first that fits.
  # Rung 3 is at most 27 characters, so the list is never empty and the index never fails.
  tg_candidates = [
    "${var.project_name}-${var.application_type}-${var.environment}-${local.tg_suffix}",
    "${local.tg_initials}-${local.tg_app_abbr}-${var.environment}-${local.tg_suffix}",
    "${substr(local.tg_initials, 0, 14)}-${substr(md5(local.envappname), 0, 8)}-${local.tg_suffix}",
  ]

  tg_name = [for c in local.tg_candidates : c if length(c) <= 32][0]

  hostname_array = concat([var.hostname], var.additional_host_urls)

  # The task role: ECS assumes it when AWS is on, the Azure credential sidecar when that is on.
  azure_sidecar_enabled = var.azure_enabled && var.azure_sidecar_enabled
  task_role_enabled     = var.aws_enabled || local.azure_sidecar_enabled

  # The Entra tenant's IAM OIDC provider (hackforla/devops-security#236) and the shared
  # audience apps request, the client ID of incubator-aws-credential-audience
  # (terraform/platform/azure-main.tf). Both are fixed for the life of the tenant and the
  # app registration; if the registration is ever recreated, update it here and in
  # hackforla/devops-security.
  entra_oidc_issuer  = "sts.windows.net/8d4de52f-0fe7-43d5-a950-f268f4a09ead/"
  azure_aws_audience = "bb422364-5f6c-4950-bc83-170463db0a53"

  task_role_trust_statements = concat(
    var.aws_enabled ? [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Sid    = ""
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
      },
    ] : [],
    # Every identity in the tenant can get a token for the shared audience, so checking sub
    # (the project identity's principal ID) is what stops any other Azure app assuming this.
    local.azure_sidecar_enabled ? [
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
            "${local.entra_oidc_issuer}:sub" = local.azure_project.identity_principal_id
          }
        }
      },
    ] : [],
  )
}

// security group for the container
// ingress of the provided port, unlimited egress
//
// awsvpc only. A bridge task has no interface of its own to attach a group to; the host's
// security group applies instead. The [0] addresses are mapped in moved.tf.
resource "aws_security_group" "container" {
  count = local.is_bridge || !var.aws_enabled ? 0 : 1

  name        = "ecs-container-${local.envappname}"
  description = "Container ${local.envappname}"
  vpc_id      = local.vpc_id

  tags = {
    Name = "ecs-container-${local.envappname}"
  }

  # Create the replacement before destroying the old group: the old one cannot be deleted
  # while a draining task's ENI is still attached, which surfaces as DependencyViolation.
  # Creating first gives the service somewhere to move to before the old group goes away.
  #
  # Known limitation: this works for a *rename*, where the old and new names differ. A
  # replacement forced by something that leaves the name alone -- description or vpc_id --
  # would try to create a second group with the same name and fail on InvalidGroup.Duplicate.
  # There is no hash suffix here, unlike the target group below, because a security group
  # name has no 32-character cap and nothing reads it.
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "container_ingress_port" {
  count = local.is_bridge || !var.aws_enabled ? 0 : 1

  security_group_id = aws_security_group.container[0].id
  cidr_ipv4         = "10.10.0.0/16"
  from_port         = var.container_port
  ip_protocol       = "tcp"
  to_port           = var.container_port

  # security_group_id is ForceNew, so this rule is replaced whenever the group above is.
  # Without this it would plan -/+ against the group's +/-, tearing the ingress rule down
  # while the old tasks are still serving.
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_egress_rule" "allow_all_traffic" {
  count = local.is_bridge || !var.aws_enabled ? 0 : 1

  security_group_id = aws_security_group.container[0].id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1" # semantically equivalent to all ports

  # Replaced with the group above, for the same reason as the ingress rule.
  lifecycle {
    create_before_destroy = true
  }
}



resource "aws_lb_target_group" "this" {
  count = var.aws_enabled ? 1 : 0

  name                 = local.tg_name
  port                 = var.container_port
  deregistration_delay = 10
  protocol             = local.tg_protocol
  target_type          = local.target_type
  vpc_id               = local.vpc_id

  target_health_state {
    enable_unhealthy_connection_termination = false
  }

  health_check {
    matcher = var.health_check_matcher
    path    = var.health_check_path == "" ? "" : var.health_check_path
  }

  # Create the replacement before destroying the old group. DeleteTargetGroup fails with
  # ResourceInUse while any listener rule still forwards to it, and aws_lb_listener_rule
  # below is only ever an in-place update -- so the default destroy-then-create order fails
  # half-way through. This is what makes renaming anything in this module safe.
  #
  # It relies on local.tg_suffix above to guarantee the new name differs from the old.
  lifecycle {
    create_before_destroy = true

    # The ladder's last rung always fits, so this cannot fire today. It is here so that a
    # future edit to local.tg_candidates fails at plan time with a readable message naming
    # the inputs, rather than at apply time with an AWS ValidationError.
    precondition {
      condition     = length(local.tg_name) <= 32
      error_message = "No target group name candidate fits in 32 characters for project_name=\"${var.project_name}\", application_type=\"${var.application_type}\", environment=\"${var.environment}\"."
    }
  }
}

resource "aws_lb_listener_rule" "static" {
  count = var.aws_enabled ? 1 : 0

  listener_arn = "arn:aws:elasticloadbalancing:us-west-2:035866691871:listener/app/incubator-prod-lb/7451adf77133ef36/390a225766a4daf3"
  priority     = var.listener_priority

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this[0].arn
  }

  depends_on = [ aws_lb_target_group.this ]

  condition {
    path_pattern {
      values = [var.path]
    }
  }

  condition {
    host_header {
      values = local.hostname_array
    }
  }
}


// IAM role for the container. ECS runs the task as it, and the Azure credential sidecar
// assumes it, so it exists while either needs it (local.task_role_enabled).
resource "aws_iam_role" "instance" {
  count = local.task_role_enabled ? 1 : 0

  name        = "ecs-container-${local.envappname}"

  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = local.task_role_trust_statements
  })

  tags = {
    project = var.project_name
  }
}

resource "aws_iam_policy" "container_policy" {
  count = local.task_role_enabled ? 1 : 0

  name        = "${var.project_name}-${var.application_type}-${var.environment}-task-policy"
  description = ""
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "EcsExecuteCommand"
        Effect = "Allow"
        Action = [
          "ssmmessages:CreateControlChannel",
          "ssmmessages:CreateDataChannel",
          "ssmmessages:OpenControlChannel",
          "ssmmessages:OpenDataChannel",
        ]
        Resource = "*"
      },
      {
        # The project's own buckets, authorized by the bucket's `project` tag rather than
        # by name, so a project that gains a bucket later needs no policy change here.
        #
        # One condition covers both ARNs: on an object ARN, aws:ResourceTag reads the tags
        # of the *bucket* the object is in, not of the object. aws:ResourceTag is used over
        # the equivalent s3:BucketTag to match DR-Machine-to-machine-IAM-scoping decision 5
        # and the EcrPullProjectImages statement below; the two differ only when access
        # points are involved, and this account has none.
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

# enables:
#  aws ecs execute-command --cluster incubator-prod --container homeuniteus --task bea9b5813b5f42db8191b723ab9e6d9c --command /bin/bash --interactive
resource "aws_iam_role_policy_attachment" "task_policy" {
  count = local.task_role_enabled ? 1 : 0

  role       = aws_iam_role.instance[0].name
  policy_arn = aws_iam_policy.container_policy[0].arn
}

resource "aws_cloudwatch_log_group" "this" {
  count = var.aws_enabled ? 1 : 0

  name = "/ecs/${local.envappname}"

  tags = {
    project = var.project_name
  }
}

// Execution role for the container -- what the ECS agent uses to start the task: pull the
// image, write to the log group and read the secrets in `container_environment_secrets`.
// Distinct from aws_iam_role.instance above, which is what the running application uses.
//
// Naming trap: the shared role this replaces is *named* incubator-prod-ecs-task-role but is
// an execution role. See hackforla/incubator#201.
resource "aws_iam_role" "execution" {
  count = var.aws_enabled ? 1 : 0

  name = "ecs-execution-${local.envappname}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Sid    = ""
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
      },
    ]
  })

  tags = {
    project = var.project_name
  }
}

// A project-scoped replacement for AmazonECSTaskExecutionRolePolicy, plus SSM read.
//
// ECR is scoped by the repository's project tag rather than by name, because repository
// names do not follow the project name (home-unite-us's production repository is
// `homeuniteus`). SSM is scoped by path instead: modules/secret names every parameter
// `/<project>/...`, and the trailing slash makes that an exact match that does not depend
// on tags staying correct. No kms:Decrypt is granted -- parameters use the AWS-managed
// alias/aws/ssm key, whose key policy already allows decryption through SSM.
resource "aws_iam_policy" "execution_policy" {
  count = var.aws_enabled ? 1 : 0

  name        = "${local.envappname}-execution-policy"
  description = "ECS execution role for ${local.envappname}: image pull, logs and secrets, scoped to project ${var.project_name}"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # Cannot be scoped to a resource. The token grants nothing by itself.
        Sid      = "EcrAuth"
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Sid    = "EcrPullProjectImages"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:GetDownloadUrlForLayer",
        ]
        Resource = "arn:aws:ecr:us-west-2:035866691871:repository/*"
        Condition = {
          StringEquals = { "aws:ResourceTag/project" = var.project_name }
        }
      },
      {
        # Both forms: CreateLogStream authorizes against the log group, PutLogEvents against
        # the log stream beneath it.
        Sid    = "WriteOwnLogGroup"
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents",
        ]
        Resource = [
          aws_cloudwatch_log_group.this[0].arn,
          "${aws_cloudwatch_log_group.this[0].arn}:*",
        ]
      },
      {
        Sid      = "ReadProjectParameters"
        Effect   = "Allow"
        Action   = "ssm:GetParameters"
        Resource = "arn:aws:ssm:us-west-2:035866691871:parameter/${var.project_name}/*"
      },
    ]
  })

  tags = {
    project = var.project_name
  }
}

resource "aws_iam_role_policy_attachment" "execution_policy" {
  count = var.aws_enabled ? 1 : 0

  role       = aws_iam_role.execution[0].name
  policy_arn = aws_iam_policy.execution_policy[0].arn
}

resource "aws_ecs_task_definition" "task" {
  count = var.aws_enabled ? 1 : 0

  family = local.envappname

  container_definitions = jsonencode([
    merge({
      name  = local.envappname
      image = var.container_image
      # cpu 0 on EC2 reserves nothing. Container cpu maps to Docker CpuShares -- a relative
      # weight, not a cap -- so this changes placement only, never runtime headroom.
      cpu = local.is_fargate ? var.container_cpu : 0
      # memory stays the hard cap; memoryReservation (merged in below) is the soft figure
      # the scheduler actually subtracts from a host.
      memory    = var.container_memory
      essential = true
      portMappings = [
        {
          containerPort = var.container_port
          # 0 in bridge mode lets Docker pick a free host port. A fixed one would collide:
          # several services share a container port (8000, 80, 4000, 3000) on one host.
          hostPort = local.is_bridge ? 0 : var.container_port
        }
      ]
      logConfiguration = {
        logDriver = "awslogs",
        options = {
          awslogs-group = aws_cloudwatch_log_group.this[0].name,
          awslogs-region = "us-west-2",
          awslogs-stream-prefix = "ecs"
        }
      }
      environment = var.container_environment
      secrets = [for s in var.container_environment_secrets : { name = s.name, valueFrom = s.valueFrom }]
      readonlyRootFilesystem = false
      initProcessEnabled     = true
    }, local.is_fargate ? {} : { memoryReservation = var.container_memory_reservation })
  ])

  # use_own_execution_role defaults to true. false falls back to the shared
  # incubator-prod-ecs-task-role, which is to be deleted -- along with the variable -- once
  # nothing uses it. See hackforla/incubator#201.
  requires_compatibilities = [ var.launch_type == "fargate" ? "FARGATE" : "EC2"]
  network_mode             = local.task_network_mode
  task_role_arn            = aws_iam_role.instance[0].arn
  execution_role_arn       = var.use_own_execution_role ? aws_iam_role.execution[0].arn : "arn:aws:iam::035866691871:role/incubator-prod-ecs-task-role"
  memory                   = local.task_memory
  cpu                      = local.task_cpu

  tags = {
    project = var.project_name
  }
}


resource "aws_ecs_service" "fargate" {
  count                  = var.aws_enabled ? 1 : 0
  name                   = local.envappname
  cluster                = "incubator-prod"
  enable_execute_command = true
  task_definition        = aws_ecs_task_definition.task[0].arn
  launch_type            = var.launch_type == "fargate" ? "FARGATE" : "EC2"
  desired_count          = 1

  deployment_minimum_healthy_percent = local.deployment_min
  deployment_maximum_percent         = local.deployment_max

  # Off because the cluster is one host in one Availability Zone, so there is nothing to
  # rebalance across. While it was on, ECS accepted only placement strategies that spread
  # by Availability Zone and rejected the binpack below at UpdateService (#255).
  availability_zone_rebalancing = "DISABLED"

  dynamic "ordered_placement_strategy" {
    for_each = local.placement_strategies
    content {
      type  = ordered_placement_strategy.value.type
      field = ordered_placement_strategy.value.field
    }
  }

  # awsvpc only; ECS rejects network_configuration for a bridge task.
  dynamic "network_configuration" {
    for_each = local.is_bridge ? [] : [1]
    content {
      subnets         = ["subnet-089e80a53e1522e28", "subnet-03ed55f60a6c28e72"]
      security_groups = [aws_security_group.container[0].id]
    }
  }


  # Deliberately no create_before_destroy here, unlike the target group and security group
  # above. Two services can coexist, but the cluster is one host with about 1 GB of memory to
  # spare. Standing a full duplicate service up alongside the original doubles its memory
  # reservation and risks leaving tasks unplaceable. See hackforla/incubator#184.
  lifecycle {
    ignore_changes = [desired_count]
  }

  load_balancer {
    container_name = local.envappname
    container_port = var.container_port
    target_group_arn = aws_lb_target_group.this[0].arn
  }

  tags = {
    project = var.project_name
  }

  # Copy the service's tags -- project included -- onto the tasks it launches.
  # ecs:ExecuteCommand authorizes against the task ARN and supports ecs:ResourceTag, so
  # this is what makes per-project ECS Exec scoping possible later; without it a task
  # carries no project at all. enable_ecs_managed_tags is deliberately left at its default
  # of false: it adds only aws:ecs:clusterName and aws:ecs:serviceName, which duplicate
  # what is already in the ARN, and nothing reads them.
  propagate_tags = "SERVICE"
}
