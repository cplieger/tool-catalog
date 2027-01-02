# tool-catalog

[![License](https://img.shields.io/github/license/escarcelle/tool-catalog)](LICENSE)

tool-catalog publishes `tool-catalog.json`, a list of about 900 developer tools and how to install each one, for the [toolbelt](https://github.com/cplieger/toolbelt) Go engine. It joins the mise and aqua registries into one file and rebuilds it after each release of either registry. Any program can download the file, and it uses toolbelt's `Catalog` format. The repository is licensed under Apache-2.0.

## What a release contains

Each release holds one file of about 1.1 MB. Consumers fetch the newest one from a stable URL:

```text
https://github.com/escarcelle/tool-catalog/releases/latest/download/tool-catalog.json
```

The file holds:

- About 900 tools that run on Linux, each with its mise registry name, description, aliases and one install source: `aqua:`, `release:`, `npm:`, `pip:`, `go:` or `cargo:`. The source is the first one in the tool's mise registry list that toolbelt can install. Tools the registry marks for other systems only are left out.
- The cplieger tools the mise registry does not list, from [`first-party.json`](first-party.json). Each installs from its GitHub release, checked against the `.sha256` file published beside each binary: through its aqua registry definition when aqua lists it, otherwise directly.
- For each `aqua:` tool, the aqua registry's install definition. When aqua records it, the definition also says where the tool's release checksums are published.
- The registry tools that have no usable install source, each with the reason, such as a mise `vfox:` plugin or no Linux build.
- The tool each package source needs installed first: `node` for `npm:`, `uv` for `pip:`, `go` for `go:` and `rust` for `cargo:`. `npm` and `yarn` are Node.js programs, so [`first-party.json`](first-party.json) adds that each needs `node`. When you add one of them, toolbelt installs its own Node.js first.
- For `kotlin`, which of the several archives of its release holds the compiler, from [`first-party.json`](first-party.json) too. It needs Java on the machine.
- The registry versions it was compiled from, the MIT license texts of both registries and the time it was compiled.

The format is the `Catalog` type of the toolbelt Go module, documented on [pkg.go.dev](https://pkg.go.dev/github.com/cplieger/toolbelt/v3#Catalog). Each release is compiled by the toolbelt version that `.github/workflows/publish.yaml` pins, so the file matches that version's format. An older toolbelt engine ignores the fields it does not know. If one install source has a form that engine cannot read, it refuses the whole downloaded file and keeps the catalog it was using. A release carries no signature or separate checksum file.

## Using it with toolbelt

Set `Config.Refresh.URL` to toolbelt's `DefaultCatalogURL`, which leads to the file above. The engine then queues a download when you call `RefreshCatalog` and, with a positive `Interval`, on a schedule. It checks each download and keeps the catalog it was using when the download or a check fails. toolbelt's [catalog guide](https://github.com/cplieger/toolbelt/blob/dev/docs/catalog.md#runtime-refresh) lists the checks, where the engine saves a download and which catalog it loads at start. The [toolbelt README](https://github.com/cplieger/toolbelt) shows the setup.

Consider mise's [`registry_floating` setting](https://mise.jdx.dev/configuration/settings.html) if you want mise itself to use the newest registries. It fetches the latest mise and aqua registries and falls back to the copies bundled with your mise release.

## How each release is built

[`registries.env`](registries.env) pins both registries by tag and commit. [Renovate](https://docs.renovatebot.com/) opens a pull request to bump a pin when its registry releases, and each merged bump runs `scripts/publish.sh`. The script runs these steps in order:

- It stops early, publishing nothing, when the newest release already has the same registry commits, toolbelt version, `required-floor.txt` and `first-party.json`.
- It downloads each registry by commit, so a moved upstream tag cannot change what a run reads.
- It compiles the catalog with toolbelt's `toolcatalog` command, at the toolbelt version the workflow pins as `TOOLCATALOG_VERSION`, and lays `first-party.json` over it, which adds tools and completes entries.
- It checks that every tool in [`required-floor.txt`](required-floor.txt) has install data for Linux on amd64 and arm64. The file lists `go`, `node` and `uv`, which toolbelt needs to install `go:`, `npm:` and `pip:` tools. It also lists `rust-analyzer`, the only one of toolbelt's starter tools that the registries carry.
- It stops, publishing nothing, when the new catalog matches the latest release's apart from its build time and the registry tags and commits it was compiled from.
- It publishes a release tagged with the date, such as `v2026.10.03`, or with the time added for a second release that day, such as `v2026.10.03.1309`. Then it checks that the latest URL points at the new release.

Each release's notes record the registry tags and commits, the toolbelt version, digests of `required-floor.txt` and `first-party.json`, and the number of tools. If a download, the compile or the floor check fails, nothing is published and the previous release stays the latest. A daily run at 05:17 UTC publishes again when an earlier publish failed and publishes nothing otherwise.

## Whether the tools can be installed

The steps above check that a tool has install data, not that the data is right. So a run every day at 01:41 UTC takes a 28th of the tools, installs each for real on Linux amd64 with toolbelt, starts it once and removes it. One issue with the label `broken-tools` names those that could not be installed, with the reason, except the ones in [`not-installable.txt`](not-installable.txt), whose reason stands there. The run tries each tool of the issue again every day, and takes it off the list as soon as it installs. On a night when most tools fail at once, the run itself is at fault: it ends red and the issue stays as it is. The run uses the image `buildpack-deps:trixie`, Debian 13 with many system libraries. So a tool that installs there can still lack a library in a smaller image.

A tool that could not be installed stays in the catalog.

## Building locally

From the repository root:

```sh
TOOLCATALOG_VERSION=$(sed -n 's/.*TOOLCATALOG_VERSION: //p' .github/workflows/publish.yaml) DRY_RUN=1 bash scripts/publish.sh
```

`TOOLCATALOG_VERSION` is the toolbelt version whose compiler runs, and the command reads the one the workflow pins. `DRY_RUN=1` compiles and checks the pinned registry versions and writes `./tool-catalog.json` without creating a GitHub release. It needs `curl`, `jq`, `tar` and a Go toolchain. The `gh` CLI is needed only for publishing.

## Credits

The tool names, descriptions, aliases and install-source choices come from the [mise registry](https://mise.jdx.dev/registry.html). The install definitions come from the [aqua registry](https://github.com/aquaproj/aqua-registry). Both are MIT-licensed. toolbelt's `toolcatalog` command, by the same author, compiles them into one file.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## Disclaimer

This project is built with care and follows security best practices, but it is intended for personal / self-hosted use. No guarantees of fitness for production environments. Use at your own risk.

This project was built with AI assistance. The human maintainer defines architecture, supervises implementation, and makes all final decisions.

## License

Apache-2.0. See [LICENSE](LICENSE).

The published `tool-catalog.json` embeds data derived from the mise and aqua registries (both MIT); their copyright and permission notices travel inside the artifact itself, as MIT requires.
