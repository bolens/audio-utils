# Docker

[Documentation](README.md)

Build from the repository root:

```sh
docker build --pull -t audio-utils:local .
docker run --rm audio-utils:local --help
make test-docker
```

The image uses digest-pinned Debian 13 and distribution runtime packages.
Package versions resolve at build time. Rebuild with `--pull --no-cache` to pick
up package security updates, and review base digest updates separately.
The published image targets Linux amd64. Other Linux architectures may build
from this Dockerfile, but are not validated by the current CI.

## CI organization

Use the [shared CI vocabulary](https://github.com/bolens/.github/blob/main/docs/woodpecker-transition.md#ci-organization): `validate`, `test`, `site` and `publish` describe purpose; existing workflow names and required status identities stay unchanged. Run commands from the repository root with the documented toolchain.

| Phase / group | Canonical local entrypoint | Native mapping / retained owner |
| --- | --- | --- |
| `validate` / shell and contracts | `make check`; `bash scripts/ci/check-fleet.sh` | `woodpecker` / `verify`, `fleet-contracts`; `tools` / `tool-shellcheck`; `fedora` / `fedora-shellcheck` retains its distribution toolchain. |
| `test` / unit, smoke and MCP | `make test`; `make coverage`; `cd mcp/npm && npm ci --ignore-scripts && npm test && npm audit --omit=dev` | Core `verify`; `mcp-minimum` / `mcp-minimum-node` repeats MCP checks on the Node 20 floor. |
| `test` / codec compatibility | `bash scripts/ci/check-functional.sh` with the documented codec dependencies | `functional-apt` and `functional-latest` use distribution and verified rolling FFmpeg respectively; tests use disposable media and isolated state. |
| `test` / development environment | `devenv test` with the locked environment | Native `development-environment` runs the admitted offline toolchain against the current source; macOS and actual Docker/editor validation remain hosted. |
| `publish` / runtime container | `make docker-build`; `make test-docker` for local build/fixture acceptance only | Native `publishing` waits for all six validation workflows, builds an immutable candidate, and dispatches the retained hosted exact-digest runtime/promotion bridge. PR/manual/cron events never publish. |
| `publish` / source release | The separately authorized signed-tag procedure in [RELEASING.md](../RELEASING.md) | Maintainer-owned; runtime container delivery does not create a product release or change `VERSION`. |

Duplicate hosted CI, Source lint and Workflow lint workflows are retired. The active development-environment, actual Docker and managed security/metadata workflows retain their distinct responsibilities. The profile, flag, credential and drain rules below remain authoritative; validation commands do not authorize publication or access to a real media library.

## Published images

Main delivery publishes `ghcr.io/bolens/audio-utils:latest` and
`ghcr.io/bolens/audio-utils:sha-<full-commit>` after exact-image runtime acceptance.
PRs and the weekly scheduled check validate only. The
[Woodpecker cutover contract](#woodpecker-publication-cutover) defines the native
candidate, hosted acceptance bridge and publication-disabled fallback owners.
No host tools, release tags or personal access tokens are installed by the image.
Use a registry digest for deployment pinning because tags can move.

```sh
docker pull ghcr.io/bolens/audio-utils:latest
```

GHCR package visibility is managed separately from repository visibility. If the
package is private, authenticate with an account that can read it before pulling.
The active owner uses the scoped registry authorization described in the cutover
contract; ordinary validation needs no publishing credentials. See [GitHub's registry guide](https://docs.github.com/en/packages/working-with-a-github-packages-registry/working-with-the-container-registry).

### CI toolchain artifact and consumer

The native development gate consumes a separate CI toolchain artifact from this
package by immutable manifest digest. It uses `network_mode: none` and invokes
the image's checker against the current checkout. No host Nix store, writable
shared cache or publishing credential enters the job.

The [offline CI environment guide](offline-ci-environment.md) owns its guarded
preparation and admission. First, content verification, all six full-gate cases
and both fault cases must pass. Then publish only immutable `ci-env-KEY`, resolve
and verify the public digest and anonymous pull, and finally select that digest
through a normal protected source change. Runtime `latest` and commit aliases,
product tags and `VERSION` remain separate.

Preserve all six native identities and publishing dependencies, regenerate the
validation profile, and verify protected GitHub and Gitea PR/main delivery.
Rollback selects an accepted prior digest with compatible inputs. The manual
macOS, Docker export and devcontainer fallback and the main-branch runtime
acceptance bridge keep their own responsibilities.

## Files and ownership

The runtime image defaults to UID/GID 10001. On Linux, use your UID/GID so new files belong
to you. Create writable output directories before mounting them. Container paths,
including paths in configuration and manifests, must refer to the mounted paths.
Supply media through explicit mounts. The build context allows runtime source
directories only.

Audio converters write verified outputs beside their input. Mount a disposable
working copy read-write for conversion. Existing audio flags retain their meaning:
`-n` previews, normal conversion writes, and deletion still requires the tool's
explicit deletion flag. A read-only mount works for audits, but cannot receive
sibling conversion outputs.

```sh
mkdir -p work
docker run --rm --network=none --read-only --tmpfs /tmp \
  --cap-drop=ALL --security-opt=no-new-privileges \
  --user "$(id -u):$(id -g)" \
  --mount "type=bind,src=$PWD/work,dst=/data" \
  audio-utils:local wav-to-flac -n -j 1 /data
```

Remove `-n` to convert the working copy. Tool names match their directory names,
such as `wav-to-flac`, `flac-verify` and `audio-compare`. Arguments are passed
unchanged. The image entrypoint accepts installed tool names only.

Included extras: Chromaprint, Musepack, BPM, ReplayGain, SoX, MediaInfo,
cdparanoia, dvdbackup, minisign, par2, ICU tools, jq and curl. Monkey's Audio
encoding, TAK encoding/Wine, keyfinder-cli, MakeMKV and libdvdcss are not bundled.
Their dependent features still require those tools in a derived image. See the
[requirements matrix](requirements.md). Optical-drive access needs explicitly
mapped devices and group permissions. DRM/decryption credentials are not included.
Network enrichment requires an explicit network-enabled run and existing opt-in
flags. The sample command has networking disabled.

The Bash stdio MCP server is included and can be selected with
`--entrypoint /opt/audio-utils/mcp/server.sh`; use `-i` without `-t`. Its existing
execution/configuration policy still applies. The optional Node HTTP gateway is
not bundled and no port is exposed.

## Runtime state and validation

HOME and XDG directories default under writable `/tmp`, so an arbitrary numeric
UID works with a read-only root filesystem. State and logs disappear with the
container. For persistent state, mount a writable directory and set
`XDG_STATE_HOME` to that path. Mount configuration read-only and set
`XDG_CONFIG_HOME` when needed. Filesystem permissions still apply to all mounts.

`make docker-build` builds only. `make test-docker` also runs real disposable
conversions, source/output comparisons, unusual filenames, ownership checks,
non-root defaults, dry runs and failures with a read-only root and no network.
Host Python 3.11+ is needed for tests. Rootless Podman can run the same checks via
`make test-docker CONTAINER_ENGINE=podman`. Existing native suites remain separate.

For a remote Docker 26+ daemon, the optional volume transport transfers only the
same disposable fixtures through `docker cp`, without daemon-host bind paths:

```sh
python3 scripts/test-docker.py --image audio-utils:local --transport volume
```

It uses private named volumes, a read-only input mount, a writable output mount,
and the same numeric UID/GID and acceptance checks. Exported input snapshots must
preserve every path, kind, permission and file byte before outputs are accepted.
Output snapshots verify daemon-exported numeric UID/GID and reflect deletions.
Local fixture copies belong to the controller user; owner evidence is retained
across runs so a wrong container-created UID cannot be relabeled by a later seed. Each volume holds a seeded `data` child
directory; subpath mounts preserve its UID/GID instead of reusing the daemon-owned
volume root. Test containers and volumes are removed
on success and failure; cleanup failure fails the run. The default bind transport
is unchanged. Volume transport is tested with Docker; Podman keeps its existing
bind-mode validation. CI must use an isolated build/runtime engine rather than
exposing a general host Docker socket to repository jobs.

To roll back, run the previously verified registry digest. Never overwrite source
media as a recovery step. Publishing containers does not change CLI VERSION or
create a versioned source release.

## Woodpecker publication cutover

The staged `.woodpecker/publishing.yml` selects only canonical GitHub protected-main
pushes. The server broker must approve the event and the canonical repository
variable `WOODPECKER_PUBLISHING` must explicitly enable delivery. Until native
checks, broker policy and the hosted bridge pass acceptance, keep that flag off
and retain the legacy GitHub Docker owner. PR, manual, cron and Gitea events do not
select publisher steps or credentials. Gitea mirrors retain validation only.
Coordinate the flag and publishing-owner transition before merging this active
configuration; a missing broker credential fails closed.

The pinned socket-free Kaniko plugin builds one immutable candidate using only
image-filtered `ghcr_username` and `ghcr_password`. They are not repository
secrets: the Woodpecker stack's `publisher-broker` serves them, and the lease below,
through repo 11's secret extension. The operator's own GHCR credential is
`GHCR_USERNAME` and `GHCR_TOKEN` in the `prod` environment of the `audio-utils`
Infisical project. A protected-ref broker lease
`github_publish_lease` provides a short-lived App token in memory for the exact
source. The native helper verifies archive and registry config/source/platform,
then dispatches the thin hosted Docker bridge and exits with a pending receipt.

That bridge requires the approved App actor, exact current-main commit and native
repo 11 pipeline, and all seven successful native workflow contexts from the
configured `WOODPECKER_STATUS_CREATOR_ID`. The context prefix defaults to
`ci/woodpecker`. It pulls the candidate digest, checks its immutable identity,
and runs the complete existing runtime fixture suite without rebuilding. It then
copies the same digest to `sha-<full-commit>` and `latest`, rechecking protected
main immediately before each write and refusing a conflicting immutable tag.
Hosted Docker runtime acceptance runs on main pushes and in this bridge; pull
requests lint and build the image in Woodpecker instead.

Before reverting the publishing flag, stop new publishing triggers and cancel or
drain every active native candidate and hosted runtime/promotion bridge. Confirm
that queued dispatches cannot still write aliases, then clear the flag and restore
the prior workflow/check ownership together. This prevents an in-flight bridge
from publishing after the legacy publisher resumes. Preserve immutable tags and
inspect pending receipts before retrying. Failed validation PR checks do not need
publication credentials or a flag change.

## Retiring duplicate portable Linux validation

Both repository variables `WOODPECKER_LINUX_CI=true` and
`WOODPECKER_PUBLISHING=true` are required to retire the duplicate portable Linux
jobs. Keep `WOODPECKER_LINUX_CI` absent or false until exact PR and merged-main
native checks pass, the broker and publishing owner are accepted, and required
checks migrate to the tested native contexts. The publishing flag follows its
separate coordinated owner cutover; it can be enabled first while duplicate Linux
validation remains active. Publication rollback restores these hosted checks when its flag
is cleared; cancel or drain active publishers before changing that owner flag.
Native macOS, actual Docker/runtime/devcontainer validation, and metadata/update
automation remain hosted. The separate default-off `WOODPECKER_NIX_CI` flag controls
only the duplicate hosted Linux `devenv test` step after exact native PR and
genuine merged-main parity proof; see [development environments](development-environments.md). The validation flag does not authorize credentials or publication.

Before retiring the legacy weekly CI schedule, trigger and verify the actual
native weekly cron: `weekly-full-validation`, Monday 11:17 UTC (`17 11 * * 1`),
branch `main`. All six native validation lanes must pass; cron never selects the
publisher. The hosted Docker Monday 12:43 UTC schedule remains. Preserve required
Docker/development-environment checks while migrating portable CI/source checks.

### Workflow discovery profiles

Keep Woodpecker's repository `config_file` set to `.woodpecker-validation/`
while publishing is disabled, including on Gitea mirrors. This directory is a
byte-for-byte generated validation allowlist; matching basenames retain required
check identities. Canonical validation lives in `.woodpecker/`. Run
`python3 scripts/ci/sync-woodpecker-validation.py --write` after editing it;
`--check` fails on drift, missing files or extra discovered workflows. Never add
publishers to the validation profile. The check runs in both discovery profiles.

For publication cutover, first drain the legacy publisher and all queued hosted
publication bridges. Read back the prior discovery and cancellation settings.
Remove only `push` from Woodpecker `cancel_previous_pipeline_events`, preserving
PR cancellation and every unrelated event, so a later main push cannot cancel a
data-changing publisher. Enable GitHub's `WOODPECKER_PUBLISHING=true`, then select
Woodpecker `config_file=.woodpecker/`. Read back all three controls in order. The selection is an independent operator
control, not a credential grant; the broker still enforces the GitHub flag and
exact protected source. Wrong or unavailable credentials fail closed. Do not run
the full profile with publishing disabled: unresolved secret references fail at
compilation, before helper commands run.

For rollback, stop new publication triggers and cancel or drain every native and
hosted publisher first. Switch Woodpecker to `.woodpecker-validation/` before
clearing the GitHub publishing flag and restoring legacy publishing. Verify both
readbacks; only after the drain may validation-only mode restore the previous
push-cancellation setting if desired. Queued or
restarted pipelines may retain stored workflow configurations, so cancel those
explicitly; changing discovery does not sanitize an existing pipeline. Keep the
Linux retirement flag off until its separate acceptance requirements are met.

Profile changes apply to newly created pipelines. Select the full profile before
merging the reviewed branch so its genuine main push tests validation and delivery
in one pipeline. A new manual run can prove validation-only discovery; it cannot
start publication. Restart reuses saved definitions and cannot activate a changed
profile or sanitize an old publisher configuration.
