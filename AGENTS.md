# Agent notes

This file is for coding agents. Human docs live in `README.md` and `docs/` - read those instead of copying policy into chat or this file.

## One brief

`AGENTS.md` is the whole rule set. `CLAUDE.md`, `GEMINI.md`, `.cursorrules` and `.github/copilot-instructions.md` are pointers that only say "read `AGENTS.md`" - never put rules in them; add rules here instead. Decisions and history live in `docs/` - build/scan policy in [docs/BUILD.md](docs/BUILD.md), failures in the [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) scars. Scoped briefs stack rather than replace: root rules apply everywhere, the nearest scoped `AGENTS.md` supplements them for its subtree, and on conflict within that scope the nearest brief wins.

## What this repo is

A personal Azure / Microsoft 365 admin toolbox image (Ubuntu 26.04 resolute, PowerShell 7, Azure CLI, Az + curated Microsoft.Graph leaves, IaC and Kubernetes CLIs) - a lab image, not a product. `TOOLBOX_PROFILE=core` is the default; `dotnet` and `functions` add the .NET SDK and Core Tools at build time. Keep verifier, profile helpers, inventory and CI gates aligned when changing layers. No tenant names, subscription IDs, ACR hostnames or other environment facts - examples stay generic (`<org>`, `<acr>`).

## Folder map

| Path | What belongs there |
|---|---|
| [Dockerfile](Dockerfile) | Image definition; core -> dotnet -> functions stages |
| `scripts/` | [Install-PsModules.ps1](scripts/Install-PsModules.ps1), [Verify-Toolbox.ps1](scripts/Verify-Toolbox.ps1) (not baked into the image - bind-mount the repo), scan/test helpers |
| `config/` | PowerShell profile baked into the image |
| `docs/` | [TOOLS.md](docs/TOOLS.md) what is installed and why · [BUILD.md](docs/BUILD.md) build/verify/scan/release · [USAGE.md](docs/USAGE.md) running it · [TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) scars |
| `.github/` | Workflows, composite action, CI scripts; scoped brief [.github/AGENTS.md](.github/AGENTS.md) |
| [Makefile](Makefile) | Optional GNU make shortcuts around Podman |
| [README.md](README.md) | Human overview |
| `.validation/`, `reports/` | Local evidence and generated output, gitignored - never commit |

## Conventions

- Tools float in their configured channels at **build time**; use documented version build arguments for explicit overrides. Do not re-introduce `GRAPH_MODULE_VERSION` / `AZ_MODULE_VERSION`. All Graph leaves install together in one `Install-Module` ([scripts/Install-PsModules.ps1](scripts/Install-PsModules.ps1)).
- Never put `#` comments inside a backslash-continued `pwsh -Command "..."` RUN - the join comments out the rest of the install (scar 18).
- Dockerfile `RUN` uses `/bin/sh` (dash). Use `.` not `source`.
- Comment **why**, not what. Dockerfile layer headers name the feed and gotcha; PowerShell scripts get a short `.SYNOPSIS` / `.DESCRIPTION`. Do not narrate obvious `apt-get install` lines.
- Keep docs in sync with the Dockerfile: adding or removing a tool means TOOLS.md, Verify-Toolbox.ps1, and BUILD.md if the pin/float policy changed. If a build or runtime failure is memorable, append a scar to TROUBLESHOOTING.md in the same session - not only in chat.
- Keep documentation in logical reading order. If files are renamed, moved or removed, update incoming links, navigation, workflow references and literal filenames in the same change.
- Prose: never an em dash - use ` - ` or a colon. No filler: "as an AI", "it's important to note", "delve", "robust", "weaponise".
- Never mention Cursor, AI, or agents in commits, PRs, code comments, or human-facing docs. This file and the pointer files are the exception (tools look for them by name).

## Workflow

Start at the folder map and read only the files the task needs. For a new tool or profile area, follow [TOOLS.md, "Adding a tool"](docs/TOOLS.md#adding-a-tool) first. Stick to the files the user names unless those are not enough. Small diffs, one change at a time; no extra markdown file for a one-line change.

## When something is missing

Say exactly what cannot be reached or verified, then stop. Never guess, mock or invent a substitute - never invent resource IDs, subscription facts, or "I applied it".

## Boundaries

Never without the user explicitly asking: committing, pushing or opening a PR; `terraform apply`; `az deployment`; publishing or promoting an image to GHCR; rotating secrets; changing a live cloud resource; deleting or moving files outside the task scope. Do not upload raw secret matches or image-config environment/history values. Do not add a `pull_request` push-to-GHCR job.

## Reporting

End each task with **Changed**, **Tested**, **Couldn't test**, **Need from me**. Never claim something works unless it was run.

## Checks

Exact commands live in [docs/BUILD.md](docs/BUILD.md) sections 2-3 and the [Makefile](Makefile) (`make verify PROFILE=...`) - link there, do not restate copies here. After changing the image or verifier, say a rebuild + Verify-Toolbox.ps1 is required; do not claim the tagged image is good without that. CI uses Docker Buildx on GitHub-hosted `ubuntu-latest` and must pass verification, Betterleaks Git history scanning, and Trivy source and image scans before pushing to GHCR: publication blocks on OS-package HIGH/CRITICAL (including unfixed), image secret findings and EOL, while vendor language findings warn with evidence retained (see [scripts/scan-image.sh](scripts/scan-image.sh)). Validation-only runs warn on image findings; scanner errors and source secret findings always fail. Local workflow stays Podman; see [docs/BUILD.md](docs/BUILD.md).

## Corrections and learned rules

When the user corrects you, add a one-line rule here with a short reason ("because ..."). If this file passes about 100 lines, say so and suggest what to prune - do not start a second rules file.
