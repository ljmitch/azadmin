# .github scope

Scope: `.github/` workflows, actions and scripts only. The root `AGENTS.md` still applies; this brief supplements it for this subtree.

- Publication runs only from the trusted main-branch path in `build-push.yml`. Never add a `pull_request` job with registry credentials or push rights.
- Scan policy lives in `scripts/scan-image.sh` and `.github/scripts/` - change behaviour and the regression fixtures in `.github/scripts/test-scan-policy.sh` together.
- Keep actions SHA-pinned (Dependabot bumps them) and `permissions:` minimal per job.
