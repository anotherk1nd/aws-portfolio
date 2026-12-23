# Usage: source .devcontainer/tf-login.sh, then tf_login / tf_logout
tf_login() {
  local creds
  [ -d "${TF_HOME:-}" ] || export TF_HOME="$(mktemp -d)"
  if ! creds="$(HOME=$TF_HOME aws configure export-credentials --profile tf --format env 2>/dev/null)"; then
    HOME=$TF_HOME aws login --profile tf --remote --region eu-central-1 || return 1
    creds="$(HOME=$TF_HOME aws configure export-credentials --profile tf --format env)" || return 1
  fi
  eval "$creds"
  aws sts get-caller-identity --query Arn --output text
}

tf_logout() {
  if [ -d "${TF_HOME:-}" ]; then
    HOME=$TF_HOME aws logout --profile tf
    rm -rf "$TF_HOME"
  fi
  unset TF_HOME AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_CREDENTIAL_EXPIRATION
}
