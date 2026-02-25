#!/usr/bin/env bash
#
# looker_project.sh — Create or update a Looker LookML project via the REST API.
#
#   1. Authenticate        POST  /login
#   2. Set dev mode        PATCH /session
#   3. Create project      POST  /projects  (+ PATCH for git fields)
#   4. Update project      PATCH /projects/{id}
#   5. Logout              DELETE /logout
#
# Usage (Terraform null_resource):
#   provisioner "local-exec" {
#     command = "./looker_project.sh"
#     environment = {
#       LOOKER_BASE_URL       = var.looker_base_url
#       LOOKER_CLIENT_ID      = var.looker_client_id
#       LOOKER_CLIENT_SECRET  = var.looker_client_secret
#       LOOKER_API_VERSION    = "4.0"
#       PROJECT_NAME          = var.project_name
#       # Action: "create" or "update"
#       ACTION                = "create"
#       # Optional git / project fields (omit or leave empty to skip):
#       GIT_REMOTE_URL              = ""
#       GIT_USERNAME                = ""
#       GIT_PASSWORD                = ""
#       GIT_PRODUCTION_BRANCH_NAME  = ""
#       USE_GIT_COOKIE_AUTH         = ""
#       GIT_USERNAME_USER_ATTRIBUTE = ""
#       GIT_PASSWORD_USER_ATTRIBUTE = ""
#       PULL_REQUEST_MODE           = ""
#       VALIDATION_REQUIRED         = ""
#       VALIDATION_POLICY           = ""
#     }
#   }
#
set -euo pipefail

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
: "${LOOKER_BASE_URL:?Environment variable LOOKER_BASE_URL is required}"
: "${LOOKER_CLIENT_ID:?Environment variable LOOKER_CLIENT_ID is required}"
: "${LOOKER_CLIENT_SECRET:?Environment variable LOOKER_CLIENT_SECRET is required}"
: "${PROJECT_NAME:?Environment variable PROJECT_NAME is required}"
: "${ACTION:=create}"
: "${LOOKER_API_VERSION:=4.0}"
: "${DRY_RUN:=false}"

API_ROOT="${LOOKER_BASE_URL%/}/api/${LOOKER_API_VERSION}"
ACCESS_TOKEN=""

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

log() { echo "[looker_project] $*" >&2; }

is_dry_run() { [[ "${DRY_RUN}" == "true" ]]; }

api_request() {
    local method="$1" path="$2"
    shift 2
    local url="${API_ROOT}${path}"

    if is_dry_run; then
        log "[DRY RUN] ${method} ${path}  $*"
        return 0
    fi

    local http_code body
    body=$(mktemp)

    http_code=$(curl -s -o "$body" -w "%{http_code}" \
        -X "$method" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}" \
        -H "Content-Type: application/json" \
        "$@" \
        "$url")

    if [[ "$http_code" -lt 200 || "$http_code" -ge 300 ]]; then
        log "ERROR: HTTP ${http_code} on ${method} ${path}"
        cat "$body" >&2
        rm -f "$body"
        return 1
    fi

    cat "$body"
    rm -f "$body"
}

# Build a JSON object from key=value pairs, skipping empty values.
# Supports string and boolean values.
build_json() {
    local json="{"
    local sep=""
    while [[ $# -gt 0 ]]; do
        local key="$1" value="$2"
        shift 2
        [[ -z "$value" ]] && continue
        # Booleans and numbers pass through unquoted
        if [[ "$value" == "true" || "$value" == "false" ]]; then
            json+="${sep}\"${key}\":${value}"
        else
            # Escape backslashes and double-quotes in value
            value="${value//\\/\\\\}"
            value="${value//\"/\\\"}"
            json+="${sep}\"${key}\":\"${value}\""
        fi
        sep=","
    done
    json+="}"
    echo "$json"
}

# ---------------------------------------------------------------------------
# 1. Login
# ---------------------------------------------------------------------------
do_login() {
    if is_dry_run; then
        log "[DRY RUN] POST /login (client_id=${LOOKER_CLIENT_ID})"
        ACCESS_TOKEN="dry-run-token"
        return 0
    fi

    log "Authenticating …"
    local body
    body=$(curl -s -X POST \
        -d "client_id=${LOOKER_CLIENT_ID}&client_secret=${LOOKER_CLIENT_SECRET}" \
        "${API_ROOT}/login")

    ACCESS_TOKEN=$(echo "$body" | grep -o '"access_token":"[^"]*"' | head -1 | cut -d'"' -f4)

    if [[ -z "$ACCESS_TOKEN" ]]; then
        log "ERROR: Failed to obtain access token"
        echo "$body" >&2
        exit 1
    fi
    log "Authenticated successfully."
}

# ---------------------------------------------------------------------------
# 2. Set dev mode
# ---------------------------------------------------------------------------
do_set_dev_mode() {
    log "Switching to dev mode …"
    api_request PATCH /session -d '{"workspace_id":"dev"}' > /dev/null
    log "Dev mode enabled."
}

# ---------------------------------------------------------------------------
# 3. Create project
# ---------------------------------------------------------------------------
do_create_project() {
    log "Creating project '${PROJECT_NAME}' …"

    local create_json
    create_json=$(build_json "name" "$PROJECT_NAME")

    local result
    result=$(api_request POST /projects -d "$create_json")
    log "Project created."

    # Apply git / update-only fields via PATCH if any are set
    do_update_project_fields "$PROJECT_NAME"

    echo "$result"
}

# ---------------------------------------------------------------------------
# 4. Update project (PATCH fields)
# ---------------------------------------------------------------------------
do_update_project_fields() {
    local project_id="${1:-$PROJECT_NAME}"

    local patch_json
    patch_json=$(build_json \
        "git_remote_url"              "${GIT_REMOTE_URL:-}" \
        "git_username"                "${GIT_USERNAME:-}" \
        "git_password"                "${GIT_PASSWORD:-}" \
        "git_production_branch_name"  "${GIT_PRODUCTION_BRANCH_NAME:-}" \
        "use_git_cookie_auth"         "${USE_GIT_COOKIE_AUTH:-}" \
        "git_username_user_attribute" "${GIT_USERNAME_USER_ATTRIBUTE:-}" \
        "git_password_user_attribute" "${GIT_PASSWORD_USER_ATTRIBUTE:-}" \
        "pull_request_mode"           "${PULL_REQUEST_MODE:-}" \
        "validation_required"         "${VALIDATION_REQUIRED:-}" \
        "validation_policy"           "${VALIDATION_POLICY:-}" \
    )

    # Only PATCH if there is at least one field to set
    if [[ "$patch_json" != "{}" ]]; then
        log "Updating project '${project_id}' with: ${patch_json}"
        api_request PATCH "/projects/${project_id}" -d "$patch_json" > /dev/null
        log "Project updated."
    else
        log "No update fields provided — skipping PATCH."
    fi
}

do_update_project() {
    log "Updating project '${PROJECT_NAME}' …"
    do_update_project_fields "$PROJECT_NAME"
}

# ---------------------------------------------------------------------------
# 5. Logout
# ---------------------------------------------------------------------------
do_logout() {
    log "Logging out …"
    api_request DELETE /logout > /dev/null 2>&1 || true
    log "Done."
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
main() {
    do_login
    do_set_dev_mode

    case "${ACTION}" in
        create) do_create_project ;;
        update) do_update_project ;;
        *)
            log "ERROR: Unknown ACTION '${ACTION}'. Must be 'create' or 'update'."
            exit 1
            ;;
    esac

    do_logout
}

main "$@"
