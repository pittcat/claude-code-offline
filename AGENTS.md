# Repository Guidelines

## Branch Policy

Work and commit directly on `main` by default. Creating any local or remote branch requires the user's prior, explicit permission for that branch. This rule also applies to worktrees, skills, and automation that normally create branches. A request to commit or push authorizes that action on the current task and does not grant permission to create a branch.

## Project Structure

This repository builds an offline Claude Code distribution for Ubuntu x86_64 (Ubuntu 20.04+, glibc 2.31+). Claude Code connects to a local LiteLLM adapter, which forwards requests to the configured internal model API.

- `builder/` fetches, verifies, and packages the pinned runtimes and dependencies. Version and checksum pins live in `builder/pins.env`.
- `installer/` contains installation, configuration, and lifecycle commands. Shared shell utilities live in `scripts/`.
- `adapter/` contains the adapter configuration template, health check, and Python dependency lockfile. Sample user settings live in `config/`.
- `tests/` holds executable checks and fixtures. See `docs/` for platform, build, deployment, and release procedures. Build outputs go to `build/` and `dist/`.

## Global Claude Instructions for Bundled Tools

Every bundled skill or CLI must ship with a short entry explaining when Claude should use it and how to invoke the installed entry point. Generate these instructions from the components selected for that release. On the intranet machine, installation and upgrade must synchronize the kit-owned section of the target user's global `CLAUDE.md` in the configuration directory resolved by `installer/cc.sh`. Create the file when missing, preserve user content outside the section, and keep entries aligned with the active release across reinstalls, removals, and rollback. Verify loading in a fresh `cc` session from a directory without project instructions.

Maintain `COMPONENTS.md` in the repository root as the project's inventory of added skills and CLIs. Update it with each verified addition, upgrade, or removal and consult it when asked what the project includes. Keep this inventory in Git. The intranet package carries the global Claude usage instructions described above.

## Component Lifecycle: Addition, Upgrade, and Removal

Use the `package-for-intranet` skill when asked to check bundled skills or CLIs for upstream updates or to upgrade a named component. A version check ends with a report. Change the package when the user requests an upgrade.

Adding, upgrading, and removing a component are symmetric lifecycle operations, and a removal is not done until all four sides are covered: the build (drop the component's pins, fetch, stage-copy, verify, and license steps plus its `builder/generate-tool-guide.py` guidance), the installer (target-machine entries must be reclaimed, not just absent from the new package), the global instructions (dropped components must fall out of the regenerated `CLAUDE.md` section), and acceptance (install the old version, upgrade to the removing release, and confirm the component's skill directories and command links are gone while everything else still works).

The installer reclaims target-machine entries declaratively, so adding or removing a component must not require per-tool edits in `installer/` or `scripts/`: skill directories are garbage-collected by their `.cc-offline-kit-managed` marker when they leave the release's skill manifest, and command-directory links are garbage-collected against the release's `vendor/bundled-tools/cli-tools.txt`, which the build generates from the bundled-tools bin directory. Component data written into the user's configuration directory (caches, models) is retained by default; a removal that should purge it must say so in the delivery notes with explicit paths. Rollback to a release that still ships the component restores it — removal becomes irreversible only once old releases are pruned. The `package-for-intranet` skill documents the full workflow.

## Build and Test

- `make check` validates the build host and its dependencies.
- `make build` assembles the release on a network-enabled Ubuntu x86_64 host. Find the tarball, checksum, and manifest in `dist/`.
- `make verify` checks downloaded build artifacts.
- `make test` runs shell checks for the builder, configuration, offline behavior, security, and installation failures.

Name new shell tests `tests/test-<behavior>.sh` and run them directly from the repository root while developing. API and agent workflow checks run separately from `make test`. Use `tests/test-agent-workflow.sh --help` for the installed Claude Code and adapter requirements.

## Coding Style

Follow the existing Bash style. Use two-space indentation, `set -euo pipefail`, and quoted variable expansions. Keep script filenames lowercase and hyphenated. Reuse helpers from `scripts/lib-common.sh` and preserve executable permissions on entry points. Keep installation free of public network dependencies and use placeholders for credentials in examples and fixtures.

## Commits and Pull Requests

Use the history's short, imperative subjects with prefixes such as `feat:`, `fix:`, `test:`, and `docs:`. In the PR description, summarize the behavior change, link any relevant issue, and record the validation commands and results. For packaging or compatibility changes, include the platform and the relevant artifact or runtime verification.
