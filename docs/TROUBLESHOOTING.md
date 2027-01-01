# TROUBLESHOOTING

The war stories that shaped this image. Every entry earned its place;
add new ones as you hit them.

## 1. The original 5.1 `TypeLoadException` (why this repo exists)

**Symptom** - on Windows PowerShell 5.1:

```
Import-Module : Method 'GetTokenAsync' in type
'Microsoft.Graph.PowerShell.Authentication.Core.Utilities.UserProvidedTokenCredential'
from assembly 'Microsoft.Graph.Authentication.Core, Version=2.39.0.0 ...'
does not have an implementation.
```

**Cause** - Microsoft.Graph Authentication ≥ 2.34.0 broke loading under
Windows PowerShell 5.1 / .NET 4.8 (`TypeLoadException` against updated
Azure.Core token types). Regressed from 2.34 onwards; PS 7 is unaffected.
Upstream issue: microsoftgraph/msgraph-sdk-powershell#3479 (open).

**Fix in toolbox** - everything runs in PowerShell 7 (pwsh). On a Windows
5.1 host, pin Graph at 2.33.0 or migrate to pwsh.

## 2. Mixed Graph leaf versions → assembly hell

**Symptom** - alternating `TypeLoadException` / `FileNotFoundException` /
token-type mismatches across `Import-Module Microsoft.Graph.*`, even on pwsh 7.

**Cause** - installing two leaves at *different* `-RequiredVersion`s
(drifting one time, pinning another time by hand). Leaves share transitive
dependencies; mismatched versions produce partial-load states where exactly
the wrong assembly loads first.

**Fix in toolbox** - all Graph leaves install in one unpinned `Install-Module`
call so they resolve together at gallery latest. Do not add `-RequiredVersion`
per-leaf. Rebuild with `BUILD_DATE` when you want a fresh set.

## 3. PMC feed lag on new Ubuntu/Debian releases

**Symptom** - `Unable to locate package powershell` during `podman build`
straight after switching `FROM` to a new base.

**Cause** - Microsoft publishes the `powershell` apt package into
`packages.microsoft.com` per codename and usually lags a new release by weeks.

**Confirmed scar:** on 14-Sep-2026, two things happened that together showed
why this scar is subtle:

- A 26.04/resolute base built fine through most steps - confirmed *viable*.
- The same build died at a `RUN source /etc/os-release` line with
  `source: not found` - a dash/POSIX regression that *masked* whether PMC
  resolute actually had `powershell`. We never got a clean read.

So: 26.04 isn't confirmed-broken, it's confirmed-*unknown*, and this scar is
evidence you should distrust "works today" conclusions drawn from a build that
never reached the pwsh layer.

**Flipped 2026-12-14:** PMC resolute carries `powershell` (7.7.1). Run 33 the
same day was core-clean on `ubuntu:26.04`; run 34 was the first full
triple-profile clean build and publish. Base is `ubuntu:26.04` (resolute) from
here on - still distrust any single green layer as proof for the next codename.
Paired rule: the dotnet stage's ICU soname follows the base codename
(`libicu74` on noble, `libicu78` on resolute); a mismatch fails at apt time,
not at runtime.

**Fix if you hit it again:** universal `.deb` fallback in BUILD.md; keep
azure-cli block intact.

## 4. `azure-cli` is NOT in the general PMC feed

**Symptom** - `E: Unable to locate package azure-cli` even though
`packages-microsoft-prod.deb` installed fine.

**Cause** - Azure CLI has its own apt feed:
`https://packages.microsoft.com/repos/azure-cli/`, suite keyed from the
codename-resolved variable. The PMC feed only carries PowerShell (etc.).

**Fix in toolbox** - separate azure-cli feed block in the Dockerfile.
Expect PMC to never deliver azure-cli.

## 5. PEP-668 `externally-managed-environment`

**Symptom** - `pip3 install checkov` fails with
`error: externally-managed-environment` on Ubuntu 24.04+ / Debian 12+.

**Cause** - PEP-668 hard-blocks pip's system-site-packages on modern
Debian/Ubuntu.

**Current fix** - Checkov installs in an isolated `/opt/checkov` virtual
environment, exposed through `/usr/local/bin/checkov`. Earlier versions used
`--break-system-packages`; that workaround is no longer needed and should not
be copied onto a shared host.

## 6. tflint upstream pulled the auto-install script (Sept 2026)

**Symptom** - `tflint --version` reports command-not-found despite the
`install_linux.sh | sh` line having built.

**Cause** - commit `cea78fd` (12-Sep-2026): terraform-linters removed
`install_linux.sh` from the repo. The pipe to `sh` was executing an
empty/404 response and reported success because `sh` happily executes nothing.

**Fix in toolbox** - resolve the latest release once, then fetch its zip and
checksums from that same release. Verify the selected archive with `sha256sum -c`
before unzipping into `/usr/local/bin`. Fetching the archive and checksums through
separate moving `latest` URLs can race a new upstream release.

## 7. Module version drift across rebuilds

**Symptom** - import/runtime crashes against token types (`GetTokenAsync`,
accelerated-network data models…) even though "everything built".

**Cause** - floating `Install-Module` pulls module bundles at rebuild time;
mixing Az built in June with Graph built in September is a known
assembly-mismatch seed.

**Fix in toolbox** - Az, Graph, and ExchangeOnlineManagement float to gallery
latest in one build layer. Rebuild with `--build-arg BUILD_DATE=<ts>` (or
`--no-cache`) when you want today's gallery, not last week's cache. Do not
pin Graph leaves independently of each other.

## 8. OneDrive-synced module folders on the Windows host

**Symptom** - module files reappearing after uninstall; stale copies under
`Documents\PowerShell\Modules\`.

**Cause** - OneDrive "Known Folder Move" on corp machines co-locates
`Documents`.

**Fix** - uninstall all versions (`Uninstall-Module X -AllVersions`), prune
leftovers under both `PowerShell\Modules` and `WindowsPowerShell\Modules`,
then `Install-Module` again. In the container this is irrelevant.

## 9. Graph scopes need re-consent, not more `-Scopes` repetition

`Connect-MgGraph -Scopes "Sites.Read.All"` caches consent per session token.
Adding a scope later is additive - decide then, don't preempt:

```powershell
Disconnect-MgGraph
Connect-MgGraph -UseDeviceAuthentication -Scopes "Sites.Read.All","Sites.ReadWrite.All","Files.Read.All"
```

(`-UseDeviceAuthentication` is mandatory in the container; plain
`Connect-MgGraph` tries to launch a browser you don't have there.)

## 10. `/bin/sh: 1: source: not found`

**Symptom** - Docker/Podman RUN fails at `source /etc/os-release`.

**Cause** - RUN executes with `/bin/sh` (dash on Ubuntu), not bash; `source`
isn't POSIX. It will also happily fail *after* substantial earlier work,
so the failing layer isn't where the bug lives.

**Fix** - use `.` (dot). POSIX: `. /etc/os-release`. Or set
`SHELL ["/bin/bash", "-c"]` at the top of the Dockerfile if you really need
bash-only syntax elsewhere.

**Confirmed scar 14-Sep-2026** - hit exactly this during a noble build
port after the PowerShell/PMC block was regenerated. Cost: a full
13-minute rebuild to reach step 9 and watch it die there. Defensive habit:
after any big re-layout, run `podman build` on an intermediate tag and
eyeball the first ~30 lines out loud before walking away.

## 11. Ubuntu's `postgresql-client` is old

**Symptom** - `psql --version` reports an older major (16.x on noble when
this was written) even though you swear you installed the latest.

**Cause** - Ubuntu's own archive ships an older pg client than PGDG. Azure
Database for PostgreSQL targets commonly ship a newer major, and the pg
client back-compat only goes so far forwards.

**Fix in toolbox** - bootstrap the PGDG apt feed via
`/usr/share/postgresql-common/pgdg/apt.postgresql.org.sh -y` first
(installs `postgresql-common` ahead), then `apt-get install postgresql-client`
from the added repo pulls current upstream (19.x on resolute at time of
writing).

## 12. pip-as-root warning in the earlier system-wide installation

**Symptom** - build logs end with `WARNING: Running pip as the 'root' user...`

**Current approach** - Checkov now runs in a dedicated virtual environment.
The earlier root/system-package workaround is historical. Do not transplant
the pattern to hosts.

## 13. `az aks get-credentials` writes where?

To `/root/.kube/config` inside the container - **ephemeral** unless the
kubeconfig lives in a volume. Add `-v admin_kube:/root/.kube` to the run
line if you want cluster access to survive container exits (see USAGE.md).
If you're running in stateless mode this is working-as-intended.

## 14. `podman images --filter "tag=latest"` is invalid

**Symptom** - `Error: invalid image filter "tag": must be in the format
"filter=value or filter!=value"`.

**Cause** - podman's filter grammar uses `reference` (glob-accepting), not
`tag`. The intuitive spelling was taught by dockers' own help text but fetched
against a podman CLI, so they disagree.

**Fix** - `podman images --filter "reference=*:latest" ...`. The glob
`reference` filter is the podman spelling; `tag=` is not valid.

## 15. Locked-ACR pull failure masks other failures in a loop

**Symptom** - a `ForEach-Object { podman pull $_ }` refresh loop errors on
ONE registry (e.g. a network-restricted `<acr>.azurecr.io` with
`denied: client with IP ... not allowed access`) and the other pulls silently
don't happen.

**Cause** - the PowerShell pipeline keeps stepping through elements; what
actually stalls is your reason to finish.

**Fix** - the error is truthful and self-healing: re-run after either
(1) adding your client IP to the ACR allowlist, or (2) untagging + removing
the offending image locally, and the rest proceed. Expectable pattern for
any ACR-restricted image on a home-run refresh loop.

## 16. RPM vs DEB on Ubuntu: `.rpm` files won't install

**Symptom** - `Unable to locate package <something>.rpm` or
`dpkg-deb: error: not a deb format archive`.

**Cause** - RPM is a RedHat-family packaging format. Ubuntu uses DEB; they
don't cross-install.

**Fix** - look for the same tool's `.deb` or a binary tarball. If upstream
ships only RPM, either find a third-party PPA (tread carefully) or check if
they publish archives on their GitHub releases page (most tool ecosystems do,
yq/helm/tflint do).

## 17. The "file not found" trio that afflicts the download panel

If a freshly-saved file doesn't show up inside the container at the expected
path:

1. **Name drift** - files copied in from a download sometimes land as
   `scripts Verify-Toolbox.ps1` (folder name glued in), `Dockerfile.dockerfile`,
   or `thing.ps1.txt` (Windows Explorer hides extensions).
2. **Missing `config/powershell/` target** - the pwsh profile COPY only works
   if `Microsoft.PowerShell_profile.ps1` exists under `config/powershell/`
   in the repo root.
3. **Bind-mount paths are case-sensitive extensions** - `.txt` vs `.ps1`
   matters even if Explorer hides it.

Diagnose with `Get-ChildItem -Recurse .\scripts | Select Name` on the host;
re-check with `ls -la /work/<dir>` in the container.

## 18. `#` comments inside a backslash-continued `pwsh -Command "..."`

**Symptom** - `podman build` dies at the Graph `Install-Module` RUN with
`exit status 1` and no gallery error. A previous image may still show only
`Microsoft.Graph.Authentication` and `Microsoft.Graph.Sites`.

**Cause** - Dockerfile `\` continuation joins the pwsh string onto one line.
The first `# Get-MgUser...` then comments out the rest of that line, including
`Install-Module` itself. `$leaves` is truncated; the command parse-fails.

**Fix in toolbox** - the module layer is `scripts/Install-PsModules.ps1` run
with `pwsh -File`. Real newlines, so PowerShell comments stay comments. The
script throws if any named leaf is missing after install, so a partial gallery
pull cannot tag as success. Do not put `#` comments inside a backslash-continued
`pwsh -Command "..."` RUN.

## 19. `apt list --upgradable` inside a running container

**Symptom** - after `apt update`, three Ubuntu packages show as upgradable
(`base-files`, `libc6`, `libc-bin`) even though the image just built.

**Cause** - `FROM ubuntu:26.04` freezes those packages. `apt-get install` of
toolbox tools does not upgrade already-installed base packages. `apt update`
in a running container only refreshes indexes; `--rm` throws the upgrade away.

**Fix in toolbox** - the first apt `RUN` does `apt-get upgrade` after `update`.
A `BUILD_DATE` or `--no-cache` rebuild takes current resolute-security. Do not
`apt upgrade` as a day-to-day habit inside the container.

## 20. A version command existed, but verification still needed to fail

The old verifier reported a native CLI as present after catching its error,
and did not consistently check native exit codes or empty JSON results.
An unusable binary could therefore produce a green smoke test. The verifier
now checks exit status, expected output and usable extension metadata. Its
regression tests deliberately exercise nonzero exits, empty output and invalid
version output; their expected FAIL lines do not mean the regression test failed.

## 21. `ping -V` cannot execute after dropping every capability

The November review's first smoke run used `--cap-drop ALL`. Ubuntu's ping binary
has a file capability for `NET_RAW`, so the kernel rejected execution with
`Operation not permitted` even for its version flag. The constrained CI smoke
container now drops all capabilities and adds only `NET_RAW`, with no network,
no credential mounts, a read-only source mount and no-new-privileges. Do not
turn this into `--privileged` or ignore the verifier's error.

## 22. New image scans can block otherwise working tools

The 18 November review's initial images passed runtime checks but contained
release-blocking dependency findings. Some were inside the current vendor
releases of Azure CLI, azd, kubectl, kubelogin and Functions Core Tools; a
Checkov dependency also had an unfixed advisory. Replacing dependencies inside
Microsoft's private Python tree or editing dependency manifests is not a tested
fix for those tools. Keep the gate blocking and follow the publisher's fixes.

One setuptools finding came from vendor SBOM metadata while the active Azure
CLI package metadata reported a newer version. Investigate that discrepancy;
do not automatically treat every scanner record as proof of an active exploitable
package, and do not silently discard it either.

Secret scanning also found the unused self-signed TLS key generated by package
setup. The PostgreSQL install layer removes that key and its public certificate
before the layer is committed. This client toolbox does not run a TLS server
that needs the generated key. Two JWT-shaped samples in bundled Az.Attestation
help remain findings for separate provenance review; raw matched values are not
written to retained CI reports. Source scanning found no credential matches.

The scan policy is recorded in `scripts/scan-image.sh`. A failed gate leaves
the existing released image untouched; it does not automatically grant a waiver
or replace the running toolbox. Rebuild and rescan after an upstream fix.

Superseded in part 2026-12-14 by scar 25: the gate now splits - vendor
language findings warn, publication blocks on OS/secret/EOL only, and the JWT
provenance question above is closed there.

## 23. A clean source scan failed report validation

The first hosted scan stopped before building: Trivy 0.76.2's `fs` subcommand
reported `ArtifactType: repository`, but the wrapper expected `filesystem`.
The scan had zero secret matches; the report-contract check was wrong. The
wrapper now checks the observed repository type and accepts either null or
empty-array Results for a clean scan. Regression fixtures use that real shape
and still reject malformed reports and the wrong artifact type. Check the
actual scanner report when updating its contract, rather than inferring JSON
types from the command name.

## 24. A successful smoke test appeared red beside an image finding

The PR workflow originally combined the smoke test and image policy into one
step for each profile. Current vendor packages triggered findings, which made
the combined check fail even when the runtime checks passed. CI now reports
builds, smoke tests and scans separately. Validation runs show image findings
as warnings with full reports. Publication then required a clean result from
the blocking policy (split on 2026-12-14 - see scar 25). A broken scanner or
invalid report fails either workflow.

## 25. The blocking gate stopped every weekly publish for a month

The last published image was 2026-11-16. Every weekly run after the audit
merge failed at the image scan while builds and smoke tests passed: core 41,
dotnet 42 and functions 102 HIGH/CRITICAL findings, plus 2 secret matches in
each profile. Breaking the findings down by Trivy result class showed the OS
package layer clean on all three profiles (0 HIGH/CRITICAL in Ubuntu
packages). Every blocking vulnerability sat in a language ecosystem inside a
vendor artifact: the azd Go binary (Go standard library and golang.org/x/net
pins), kubelogin, .NET dependency manifests in the Graph leaves,
ExchangeOnlineManagement, the .NET SDK image and the Functions Core Tools
bundles. Each tool already installs at its latest vendor channel, so no
rebuild of this repo could clear them; only a vendor release can.

The two secret matches were provenance-checked by decoding them: both are
the same expired test-tenant JWT sample inside the Az.Attestation help XML
shipped by the Az module (issued 2020-03-16, `pshtest` tenant). The setuptools
70.3.0 record flagged in scar 22 was traced to pip's vendored SBOM snapshot
inside the Azure CLI tree; the installed setuptools is 84.2.1 and clean. The
checkov `ecdsa` advisory has no patched release to upgrade to.

The gate in `scripts/scan-image.sh` now splits the counts. Publication still
blocks on OS-package HIGH/CRITICAL (including unfixed), image secret findings
and EOL results. Vendor language findings are reported as warnings with the
full evidence retained, and the run summary shows OS and vendor counts
separately. The Az.Attestation help sample is excluded by exact path and rule
only, and the exclusion is counted in `secrets-summary.json`. Trade-off: the
functions profile currently carries vendor CRITICALs in its bundled worker
runtime. It publishes with warnings now; only run local Functions code with
that profile, and expect the counts to move as vendors release fixes. Scanner
errors, invalid reports and source secret findings still fail every run.

## 26. Betterleaks `latest` moved to v2 and the history scan refused to start

**Symptom** - weekly publication on 21 and 28 December 2026 failed in about
20 seconds. `scan-history.sh` printed
`The Betterleaks CLI contract has changed. Review the new major version or select a stable v1 tag.`
and exited 2. Later build and scan steps were skipped.

**Cause** - the wrapper asked GitHub for `releases/latest`. That had been
v1.10.1. Betterleaks v2.0.3 became latest on 16 December 2026. The v1 guard
did its job: v2 renamed flags (`--log-opts`, `--report-path`,
`--ignore-gitleaks-allow`), replaced the JSON findings array with a
`{findings, scan}` envelope, dropped the scan `--timeout`, and made `-v`
mean live credential validation.

**Fix in toolbox** - pin the history scan to `v1.10.1` and keep accepting
only stable v1 tags. `latest` aliased that pin so a leftover
`BETTERLEAKS_VERSION=latest` could not pull v2. Do not disable the scan to get
CI green. The later trial v2 wrapper is scar 27.

**v2 migration notes from that pin** - rewrite the wrapper for the v2 CLI,
keep `--revision=HEAD` so the scan stays on commits reachable from HEAD,
force `--validate=false --analyze=false`, parse `.findings` and require
`.scan.state == "complete"`, and review new findings. A local v2.0.3 scan of
this history reported one low-confidence `generic-api-key` match on the
documented assembly `Version=2.39.0.0` string in scar 1. v1.10.1 reports
zero findings on the same history.

## 27. Betterleaks v2 reports the documented Graph assembly version as a key

**Symptom** - a v2.0.3 history scan of this repository reports one
low-confidence `generic-api-key` finding on `docs/TROUBLESHOOTING.md`.
v1.10.1 reports zero findings on the same HEAD history.

**Cause** - scar 1 quotes the Graph assembly version from the original
`TypeLoadException`. v2's `generic-api-key` rule treats that version token
as a secret. Raising `--confidence` would hide that match and any other
low-confidence finding. A path filter that repeats the same token is itself
a history finding.

**Fix in toolbox** - the trial v2 wrapper keeps default confidence and
ignores only the SHA-256 fingerprint of that exact value. Recheck the
finding after a later v2 release before treating the trial as mergeable.
