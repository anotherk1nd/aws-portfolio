# Git safety

What must never be committed, how to check before you push, and what to do if a secret gets out.

## Never commit

- **Credentials:** AWS access keys, `.aws/`, `.env` files, `*.pem` private keys, tokens of any kind.
- **Terraform variable files:** `terraform.tfvars` and other `*.tfvars`. Commit only a `terraform.tfvars.example` with placeholder values.
- **Terraform state:** `*.tfstate`, `*.tfstate.backup` and `.terraform/`. State holds resource IDs and ARNs, and it can hold sensitive values in plain text.
- **Archives of the project** such as `*.tar.gz`, which can contain any of the above.

Safe to commit: Terraform code, the Jekyll site, the Lambda source and its ZIP (committed on purpose so `terraform validate` works in CI), workflow files and the dev container configuration.

Check that `.gitignore` covers all of it:

```gitignore
*.tfstate
*.tfstate.*
*.tfvars
!*.tfvars.example
.terraform/
.env
*.pem
*.tar.gz
.aws/
```

## Credentials in the dev container

Mounting `~/.aws` into the container makes those files readable by every process inside it, including packages that run install scripts. A mount marked `readonly` stops writes, not reads.

- Put only the limited deploy profile in a dedicated directory and mount that.
- Keep admin credentials out of any directory that gets mounted.
- Check what is mounted: `grep -n -B2 -A6 'mounts' .devcontainer/devcontainer.json`.

## Before every push

```bash
git status --short                 # read it
git add <named files>              # avoid `git add .`
git diff --cached --name-only      # exactly what will be committed
git ls-files | grep -E 'tfstate|tfvars|\.env|\.pem|tar\.gz'   # should list nothing unexpected
```

The Security Scans workflow also runs Gitleaks over the full history on every push, pull request and daily. It is a safety net. It does not replace checking.

Also enable secret scanning and push protection in the repository's Code security settings.

## If a secret was committed

Act in this order. Speed matters more than tidiness.

1. **Revoke it now.** Deactivate and delete the AWS access key in IAM, or revoke the token, and create a new one. Do this before touching Git, because anyone who fetched it already has it.
2. **Check whether it was used.** Look through CloudTrail for activity from that key.
3. **Remove it from history.** Use `git filter-repo` (or BFG Repo-Cleaner). `git filter-branch` is discouraged by Git itself. Then force-push, and ask anyone with a clone to re-clone.
4. **Assume copies exist.** Clones, forks and caches can still hold the old commits. Removing them from history does not undo a leak, and revoking the secret does.

If you have not pushed yet: `git reset --soft HEAD~1`, unstage the file with `git rm --cached <file>`, add it to `.gitignore`, and commit again.

## Pre-push checklist

- [ ] No `*.tfvars` (except `.example`) and no `*.tfstate*`
- [ ] No `.aws/`, `.env` or `*.pem`
- [ ] No credentials, tokens or keys in code, comments or workflow files
- [ ] No archives (`*.tar.gz`, `*.zip`) other than the Lambda ZIP
- [ ] `.gitignore` is up to date

## Optional pre-commit hook

Save as `.git/hooks/pre-commit` and run `chmod +x .git/hooks/pre-commit`. It is a crude local guard, not a replacement for Gitleaks in CI, and it is not committed (hooks live outside version control).

```bash
#!/bin/bash
if git diff --cached --name-only | grep -qE '\.tfvars$|\.tfstate|\.aws/|\.pem$|credentials|\.tar\.gz$'; then
  echo "ERROR: sensitive-looking files are staged:"
  git diff --cached --name-only | grep -E '\.tfvars$|\.tfstate|\.aws/|\.pem$|credentials|\.tar\.gz$'
  exit 1
fi
if git diff --cached | grep -qiE 'aws_access_key_id|aws_secret_access_key|AKIA[0-9A-Z]{16}'; then
  echo "ERROR: possible AWS credentials in staged changes."
  exit 1
fi
