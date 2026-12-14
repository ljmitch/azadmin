# Azure Admin Toolbox

A personal Azure / Microsoft 365 administration workstation in a container:
PowerShell 7, Azure CLI, Az, curated Graph modules, IaC, Kubernetes and
network troubleshooting tools. Pull a tested image instead of maintaining
all those installations on the Windows host.

This is useful as a local Cloud Shell-like toolbox. Microsoft's
[Azure Cloud Shell](https://learn.microsoft.com/en-us/azure/cloud-shell/overview)
also supplies managed hosting and automatic authentication. This repository
supplies the container; you manage its engine, updates, credentials, networking
and mounted files. A container is not a separate tenant or a complete sandbox
for untrusted scripts.

## Choose the tools you need

| Profile | Includes | Choose it for |
|---|---|---|
| `core` (default) | Azure/M365, IaC, Kubernetes, database and network tools | Normal administration; no standalone .NET SDK or Functions Core Tools |
| `dotnet` | Core plus the .NET 10 SDK | Restore, build, test and publish .NET projects without a host SDK |
| `functions` | Dotnet plus Azure Functions Core Tools v4 | Local .NET Functions development; run Azurite separately if needed |

The SDK was useful for building Functions projects, but it need not be in every
admin shell. PowerShell already carries the runtime it needs; removing the
standalone SDK does not remove PowerShell.

Profiles are **build-time layers**. Pull a different profile image or rebuild
with `TOOLBOX_PROFILE`; `podman run -e TOOLBOX_PROFILE=dotnet ...` cannot add the
SDK to a core image or remove bytes from an existing functions image.

After this revision is merged and a green publishing run completes, `:latest`
and `:core` select core; `:dotnet` and `:functions` select the optional profiles.
Existing local images do not change until pulled/rebuilt. Select `:functions`
to retain the previous SDK/Core Tools bundle.

## Pull and run

From host PowerShell + Podman, choose one image:

```powershell
$image = 'ghcr.io/ljmitch/azadmin:core'
# Alternatives: ghcr.io/ljmitch/azadmin:dotnet or :functions
podman pull $image
if ($LASTEXITCODE -ne 0) { throw 'Image pull failed' }

# Stateless credentials: log in again for this session.
podman run -it --rm -v "${PWD}:/work" -w /work $image
```

For repeated work, credential caches can persist in named volumes:

```powershell
podman run -it --rm `
  -v "${PWD}:/work" -w /work `
  -v admin_az:/root/.azure `
  -v admin_azps:/root/.Azure `
  -v admin_kube:/root/.kube `
  $image
```

Those volumes contain reusable credentials. Keep separate caches for different
trust contexts, mount only the workspace you need and prefer a read-only
workspace for inspection. Do not mount the host container socket or pass
`--privileged` for ordinary administration. Root inside this toolbox and
write access to a mounted folder can modify that folder's files.

Device-code login, cache cleanup, Functions ports and one-shot commands:
[docs/USAGE.md](docs/USAGE.md). Swap `podman` for `docker` if that is your engine.
The supported image platform is Linux/amd64.

## Build a selected profile locally

```powershell
$profile = 'dotnet' # core, dotnet, functions
$tag = "admin-toolbox:$profile"
podman build --pull=always `
  --build-arg "TOOLBOX_PROFILE=$profile" `
  --build-arg "BUILD_DATE=$(Get-Date -Format o)" `
  -t $tag .
if ($LASTEXITCODE -ne 0) { throw 'Build failed' }

# The verifier lives in the repository, so mount the repo read-only.
podman run --rm -v "${PWD}:/work:ro" -w /work $tag `
  pwsh -NoProfile -File ./scripts/Verify-Toolbox.ps1 -ExpectedProfile $profile
if ($LASTEXITCODE -ne 0) { throw 'Toolbox verification failed' }
```

A rebuild plus `Verify-Toolbox.ps1` is required after image/verifier changes.
The checks prove selected tools execute and modules load; an intended Functions
project still needs its own build, trigger/dependency and application tests.
Full build, scan and release process: [docs/BUILD.md](docs/BUILD.md).

## Security and updates

The [18 November profile review](docs/BUILD.md#validated-profile-candidates-18-november-2026)
passed runtime smoke checks but found upstream dependency findings and bundled
secret samples. The scan gate has since split (see
[scar 25](docs/TROUBLESHOOTING.md#25-the-blocking-gate-stopped-every-weekly-publish-for-a-month)):
publication blocks on HIGH/CRITICAL findings in the OS package layer, image
secret findings and end-of-life OS results. Findings inside vendor language
ecosystems warn with full evidence retained - those tools already float to
their latest vendor channels, so they clear on vendor releases, not rebuilds.
The one secret exception is the expired 2020 test-tenant JWT sample in the
Az.Attestation help file, excluded by path and rule and counted in the
retained summary.

Betterleaks scans Git history for secrets before the build. Trivy scans the
checkout and built images, and produces a vulnerability report and SBOM per
profile. Each profile has separate build, smoke test and image scan steps.
PR and validation runs report image findings as warnings. Source secret
findings, failed smoke tests and scanner errors fail validation. Publication
requires all profiles to pass smoke tests and clear the blocking OS, secret
and EOL policy.

Tools intentionally float at **build time** through package feeds and upstream
releases. CI refreshes them by default. This does not update a running container
or the image already stored on your laptop. Pull an approved replacement and
start a new container. Record a digest for an exact rollback reference: readable
date/SHA tags alone are not registry-enforced immutability.

Fresh builds use the current release from each tool's feed. Select exact
versions with build arguments such as `TF_VERSION` or `KUBECTL_VERSION`.
Graph leaves remain one coordinated Gallery install.
[Tool version selectors and CI overrides](docs/BUILD.md#choose-tool-versions)

## Repository map

| Path | Purpose |
|---|---|
| [Dockerfile](Dockerfile) | Shared core and optional dotnet/functions stages |
| [scripts/Install-PsModules.ps1](scripts/Install-PsModules.ps1) | Coordinated Az, Graph and Exchange install |
| [scripts/Verify-Toolbox.ps1](scripts/Verify-Toolbox.ps1) | Selected-profile executable/module checks |
| [docs/BUILD.md](docs/BUILD.md) | Builds, scan gates, cache policy and publication |
| [docs/USAGE.md](docs/USAGE.md) | Credentials, mounted projects and daily use |
| [docs/TOOLS.md](docs/TOOLS.md) | Included tools and why they are here |
| [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) | Recorded failures and their fixes |
| [.github/workflows/build-push.yml](.github/workflows/build-push.yml) | Trusted build, verification, scanning and publication |
| [.github/workflows/validate-pr.yml](.github/workflows/validate-pr.yml) | Unprivileged PR image checks |
| [AGENTS.md](AGENTS.md) | Repository rules for any coding tool |
| [CLAUDE.md](CLAUDE.md), [GEMINI.md](GEMINI.md), [.cursorrules](.cursorrules), [.github/copilot-instructions.md](.github/copilot-instructions.md) | Pointer files - they only say "read AGENTS.md" and hold no rules |
| [Makefile](Makefile) | Optional GNU make shortcuts around Podman |

## Working with coding tools

The rules live in [AGENTS.md](AGENTS.md) only; the pointer files above just
point at it, so every tool reads the same brief. Start a fresh session per
task, and expect each task to end with a short Changed / Tested /
Couldn't test / Need from me report. The human docs stay here and in
[docs/](docs/BUILD.md) - the brief links to them instead of restating them.
