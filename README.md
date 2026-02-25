# Looker API Client

A standalone bash script for managing [Looker](https://developers.looker.com/api/explorer/4.0) LookML projects via the REST API, designed for use in a Terraform `null_resource` provisioner.

## Usage

```hcl
resource "null_resource" "looker_project" {
  provisioner "local-exec" {
    command = "${path.module}/looker_project.sh"

    environment = {
      LOOKER_BASE_URL            = var.looker_base_url
      LOOKER_CLIENT_ID           = var.looker_client_id
      LOOKER_CLIENT_SECRET       = var.looker_client_secret
      PROJECT_NAME               = var.project_name
      ACTION                     = "create" # or "update"
      GIT_REMOTE_URL             = "https://github.com/org/repo.git"
      GIT_PRODUCTION_BRANCH_NAME = "main"
      PULL_REQUEST_MODE          = "required"
    }
  }
}
```

Supported environment variables:

| Variable | Required | Description |
|----------|----------|-------------|
| `LOOKER_BASE_URL` | yes | Looker instance URL |
| `LOOKER_CLIENT_ID` | yes | API client ID |
| `LOOKER_CLIENT_SECRET` | yes | API client secret |
| `PROJECT_NAME` | yes | LookML project name |
| `ACTION` | no | `create` (default) or `update` |
| `DRY_RUN` | no | `true` to log API calls without executing them |
| `LOOKER_API_VERSION` | no | API version (default `4.0`) |
| `GIT_REMOTE_URL` | no | Git remote URL |
| `GIT_USERNAME` | no | Git username |
| `GIT_PASSWORD` | no | Git password |
| `GIT_PRODUCTION_BRANCH_NAME` | no | Production branch name |
| `USE_GIT_COOKIE_AUTH` | no | `true` / `false` |
| `GIT_USERNAME_USER_ATTRIBUTE` | no | User attribute for git username |
| `GIT_PASSWORD_USER_ATTRIBUTE` | no | User attribute for git password |
| `PULL_REQUEST_MODE` | no | `off` / `links` / `recommended` / `required` |
| `VALIDATION_REQUIRED` | no | `true` / `false` |
| `VALIDATION_POLICY` | no | Validation policy |

## Dry run

Set `DRY_RUN=true` to validate inputs and see which API calls would be made without hitting the Looker API:

```bash
DRY_RUN=true \
  LOOKER_BASE_URL=https://example.looker.com \
  LOOKER_CLIENT_ID=test_id \
  LOOKER_CLIENT_SECRET=test_secret \
  PROJECT_NAME=my_project \
  ACTION=create \
  GIT_REMOTE_URL=https://github.com/org/repo.git \
  GIT_PRODUCTION_BRANCH_NAME=main \
  ./looker_project.sh
```

