# Azure-to-AWS credential sidecar

Gives an app running on Azure App Service temporary AWS credentials from its managed
identity, with no code changes. Apps that call Cognito, SES, Amazon Location or anything
else in AWS keep working after they move from ECS to Azure. Built for
[hackforla/incubator#312](https://github.com/hackforla/incubator/issues/312).

The image is `hflaincubator.azurecr.io/utilities/azure-aws-oidc-sidecar:<short sha>`. It
is pushed by `.github/workflows/build-azure-aws-oidc-sidecar.yml` on every merge to
`main` that changes this folder. There is no `latest` tag: pin a commit.

## How it works

1. The app's AWS SDK finds `AWS_CONTAINER_CREDENTIALS_FULL_URI` and asks the sidecar for
   credentials, as it would ask ECS.
2. The sidecar gets a managed identity token from App Service (`IDENTITY_ENDPOINT`) for
   the incubator's shared audience, the app registration
   `incubator-aws-credential-audience` (`terraform/platform/azure-main.tf`).
3. It exchanges the token for AWS credentials with STS `AssumeRoleWithWebIdentity`. AWS
   trusts the token through the IAM OIDC provider for the Hack for LA Entra tenant, which
   [hackforla/devops-security](https://github.com/hackforla/devops-security) manages
   (`terraform/aws-entra-oidc-provider.tf`).
4. It returns `AccessKeyId`, `SecretAccessKey`, `Token` and `Expiration`, the format the
   SDKs' container credential provider expects.

It asks STS for one-hour credentials and serves the same ones until less than 20 minutes
are left, then fetches new ones on the next request. SDKs refresh about 15 minutes before
expiry, so they always receive credentials with more time left than that.

It listens on `127.0.0.1` only, logs errors (an STS error code and message, never a token
or credential), and keeps no access log.

## Using it

Add it to the Web App as a sidecar container, and give the app a user-assigned managed
identity. App settings are shared by every container in the app, so set these once:

| Setting | Needed | Value |
|---|---|---|
| `AWS_CONTAINER_CREDENTIALS_FULL_URI` | yes | `http://127.0.0.1:8001/` (read by the app's SDK, not the sidecar) |
| `SIDECAR_ROLE_ARN` | yes | ARN of the AWS role to assume |
| `SIDECAR_IDENTITY_CLIENT_ID` | yes, with a user-assigned identity | the identity's client ID |
| `AWS_REGION` | no | region for the STS endpoint; default `us-west-2` |
| `SIDECAR_PORT` | no | default `8001`; change `AWS_CONTAINER_CREDENTIALS_FULL_URI` to match |
| `SIDECAR_AUDIENCE` | no | default `bb422364-5f6c-4950-bc83-170463db0a53`, the shared audience's client ID |
| `SIDECAR_SESSION_NAME` | no | default `azure-<WEBSITE_SITE_NAME>`; shows in CloudTrail |

The sidecar's own settings start with `SIDECAR_` because every container sees every app
setting: plain names like `PORT`, `AWS_ROLE_ARN` or `AZURE_CLIENT_ID` already mean
something to App Service or to the AWS and Azure SDKs in the app.

Leave `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` and `AWS_PROFILE` unset. SDKs check
them before the container provider, so any of them would win over the sidecar.

`IDENTITY_ENDPOINT` and `IDENTITY_HEADER` are set by App Service when the app has a
managed identity.

## The AWS role

The role's trust policy allows `sts:AssumeRoleWithWebIdentity` from the Entra OIDC
provider and checks both the audience and the identity:

```json
{
  "Effect": "Allow",
  "Principal": {
    "Federated": "arn:aws:iam::035866691871:oidc-provider/sts.windows.net/8d4de52f-0fe7-43d5-a950-f268f4a09ead/"
  },
  "Action": "sts:AssumeRoleWithWebIdentity",
  "Condition": {
    "StringEquals": {
      "sts.windows.net/8d4de52f-0fe7-43d5-a950-f268f4a09ead/:aud": "bb422364-5f6c-4950-bc83-170463db0a53",
      "sts.windows.net/8d4de52f-0fe7-43d5-a950-f268f4a09ead/:sub": "<the managed identity's principal ID>"
    }
  }
}
```

Checking `sub` matters: every identity in the tenant can get a token for the shared
audience, so without it any Azure app could assume the role. The role's maximum session
duration must be at least one hour (the default).

## Running the tests

Standard library only, no dependencies:

```bash
cd utilities/azure-aws-oidc-sidecar
python -m unittest -v
```

The tests run the sidecar against a fake managed identity endpoint and a fake STS. The
`build` workflow runs them on every pull request that touches this folder.
