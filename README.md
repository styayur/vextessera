# Vextessera

Source-grounded STEM knowledge retrieval, mathematical verification, and ManimGL visualization.

[简体中文](README.zh-CN.md) · [Web app](https://styayur.github.io/vextessera/) · [Releases](https://github.com/styayur/vextessera/releases) · [ManimGL guide](docs/manimgl.md)

[![CI](https://github.com/styayur/vextessera/actions/workflows/ci.yml/badge.svg)](https://github.com/styayur/vextessera/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/styayur/vextessera?include_prereleases)](https://github.com/styayur/vextessera/releases)
[![AGPL-3.0-only](https://img.shields.io/badge/license-AGPL--3.0--only-blue)](LICENSE)

**Alpha** · [Windows x64 0.6.0-alpha.4](https://github.com/styayur/vextessera/releases/tag/v0.6.0-alpha.4) · Linux/macOS are experimental.

![Actual Vextessera source-grounded model reader](docs/vextessera/model-reader.png)

![Actual Vextessera Windows Studio with a rendered model](docs/vextessera/native-studio.png)

## Capabilities

Vextessera connects a 494-concept ontology with resource discovery, learning paths, external textbook references and three guided numerical lessons: harmonic motion, ellipses and linear transformation/determinant. Search resolves English, Simplified Chinese and Traditional Chinese deterministically. JSXGraph retains numeric-only rendering, keyboard access and Reduced Motion support.

ManimGL Studio adds ordinary multi-file Python projects, five general templates and fourteen reviewed model templates, CodeMirror editing, native OpenGL previews, render tasks, logs and local share packages. Scenes may use standard ManimGL classes, custom modules, updaters and 3D cameras; no Vextessera base class or animation DSL is required.

| Capability | Static Web | Windows desktop |
| --- | --- | --- |
| Concepts, learning paths, JSXGraph lessons | Committed seven-provider snapshot | Native source adapters |
| Settings, favorites and history | [LocalStorage settings and IndexedDB library](docs/STORAGE.md) in source builds | Local SQLite/files |
| External resources | Policy-controlled cards/frames or tabs | Restricted viewers/workspaces |
| Share ZIP, metadata, source and media | Import/export and playback; no Python execution | Yes |
| Projects, editing, assets and source export | View included source only | Yes |
| Standard ManimGL preview/render, cancel and logs | No Python execution | Managed local runtime |
| Cloud renderer, accounts or database | None | None |

Try the [rendered oscillator](https://styayur.github.io/vextessera/?route=studio&example=oscillator). Share import/export is local; it neither uploads files nor creates a permanent URL.

## Install and use

Download an actual Windows installer or portable ZIP from [Releases](https://github.com/styayur/vextessera/releases). Compare its full SHA-256 with that release's [SHA256SUMS.txt](https://github.com/styayur/vextessera/releases/download/v0.6.0-alpha.4/SHA256SUMS.txt) before running. Asset names are `vextessera_<version>_x64-setup.exe` and `vextessera_<version>_windows-x64.zip`. Extract portable files completely. WebView2 is required; the installer handles a missing runtime according to its configuration, while portable use needs an existing runtime. Packages are not code-signed.

Windows 11 x64 is the primary rendering/build target. The full installer upgrade lifecycle remains unverified on this host: no disposable VM/profile runner is available. For the historical product-name change, follow the [uninstall-before-install procedure](docs/migration-vextessera.md), preserving app data and external projects. Linux/macOS remain experimental without native release claims. In **ManimGL Studio**, authorize **Install / repair runtime**, then **Check environment**. Setup manages CPython **3.11.14**, uv **0.13.5** and ManimGL upstream **v1.7.2**, commit `f427fc67df75513be0cd3f3329e327a9a19401c3`. The tag's package/banner says 1.7.1; the immutable source commit identifies this runtime. Dependencies are hash-locked.

First setup needs network, user write/execute permissions and roughly 2–4 GiB free disk plus media storage. It changes neither system Python nor global PATH. Rendering needs OpenGL 3.3. FFmpeg is privately supplied by a pinned wheel; LaTeX/dvisvgm are optional for Tex objects. Native tool directories can be configured explicitly. The bundled templates require no LaTeX. See [runtime/platform details](docs/manimgl.md).

Create a template project, open an ordinary ManimGL directory, or import a project ZIP into a new directory. Edit/save source, select entry/class, review trust for the current revision, then preview or render. Native preview uses a separate window and upstream controls; IPython embed receives console line input. Render results provide playback, thumbnails, final frames and actual output paths. Tasks support bounded logs/history, cancellation and retry. Project dependencies require a separate authorization.

## Projects and sharing

Ordinary projects contain Python modules, assets, `custom_config.yml` and optional `requirements.txt`. Optional `panostem.json` v1 links entry scenes with concept IDs, objectives, prerequisites, sources, checkpoints and typed parameters. Parameters arrive as explicit `PANOSTEM_PARAMETERS` JSON; Python globals are not inferred as sliders.

Share ZIPs contain `manifest.json`, allowlisted media and optional selected source/notices. Entries have paths, sizes, MIME types and SHA-256. Import validates versions, traversal, symlinks, case conflicts, sizes/counts and hashes. HTML/SVG is rejected; Python is escaped text. Source is opt-in; venvs, environment files, private caches and logs are excluded. Full project export is a separate operation that explicitly includes project source/assets. See [project structure and package format](docs/manimgl.md).

## Trust, privacy and limitations

Python has the current user's file/network/system permissions. Execution trust is explicit for each canonical path/hash project revision; runs verify and execute a captured local tree, and shared source is checked against that render. Captures remain private project content, not automatic share attachments; dependency installation has a separate grant. Venvs, AST inspection, child processes and Job Objects are **not security sandboxes**. Windows Job Objects/Unix process groups manage lifetime; secrets and proxy credentials are not inherited. App-managed tasks have one-hour timeouts, bounded logs/history and explicit render cleanup. Arbitrary Python can write outside those limits.

Experimental Windows Sandbox export creates a separate VM configuration with network/clipboard disabled and read-only inputs; vGPU and a dedicated writable output folder remain shared. That OS component is absent on the local test host, so VM execution/GPU compatibility is unverified. Use disposable OS isolation for unknown code. Ordinary Run buttons do not provide it.

The application has no accounts, telemetry or cloud database. User Python/dependencies can make their own network requests. Desktop discovery contacts sources; The web app uses a snapshot from seven providers. See the [index manifest](public/index/manifest.json) for entry counts and update dates. Translation is off by default; enabling it sends non-glossary text to MyMemory, and configured proxies receive page requests. External sources/snapshots can fail or become stale. CSP/X-Frame-Options, login and anti-bot restrictions are not bypassed. The app is not an installable offline PWA; reopening offline depends on browser asset caching. MOV playback depends on codecs; MP4 is the preferred share format. See [SECURITY.md](SECURITY.md).

## Migration, license and contribution

Vextessera follows **STEM Visual Explorer → Panostem → Vextessera**. The Tauri identifier, SQLite path, browser keys and version-one project/share protocols remain unchanged. Read [migration and installation limits](docs/migration-vextessera.md). The target Web path is `https://styayur.github.io/vextessera/`; actual new/old HTTP results are recorded after deployment. Historical release/audit documents keep their original identity.

Application source remains [AGPL-3.0-only](LICENSE). ManimGL and CodeMirror are MIT; downloaded Python/native libraries retain their licenses. Actual inventories and notice texts are included in `licenses/` and summarized in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). The app license does not automatically determine rights in user scenes, videos, textbooks or external assets.

Next work includes wider native-platform validation, stronger OS isolation, editor tooling and provider/index maintenance. Read [CONTRIBUTING.md](CONTRIBUTING.md), report reproducible [Issues](https://github.com/styayur/vextessera/issues), and use private security reporting for vulnerabilities. Releases follow protected PRs, successful checks, real binaries and per-asset checksums.

[Architecture](docs/architecture.md) · [Knowledge pipeline](docs/knowledge-pipeline.md) · [Sources and licenses](docs/audits/vextessera/sources.md)

Corpus visualization is incomplete. Public media exclude private collections and third-party texts and images. Regular PhET HTML simulations use CC BY-NC 4.0. Other NC/SA or unclear grants remain outside the public media.
