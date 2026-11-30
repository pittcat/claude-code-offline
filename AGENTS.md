# Repository Guidelines

## Project Structure

This repository builds an offline Claude Code distribution for Ubuntu x86_64 (Ubuntu 20.04+, glibc 2.31+). Claude Code connects to a local LiteLLM adapter, which forwards requests to the configured internal model API.

- `builder/` fetches, verifies, and packages the pinned runtimes and dependencies. Version and checksum pins live in `builder/pins.env`.
- `installer/` contains installation, configuration, and lifecycle commands. Shared shell utilities live in `scripts/`.
- `adapter/` contains the adapter configuration template, health check, and Python dependency lockfile. Sample user settings live in `config/`.
- `tests/` holds executable checks and fixtures. See `docs/` for platform, build, deployment, and release procedures. Build outputs go to `build/` and `dist/`.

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
