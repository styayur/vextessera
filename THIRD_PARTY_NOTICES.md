# Third-party notices

Vextessera application source remains **AGPL-3.0-only**. The desktop bundle identifier
and existing copyright notices are preserved. The complete application license is
in `LICENSE`, and the corresponding source is available in this repository/tag.

Notice paths under `licenses/` refer to the repository and portable ZIP.
In the Windows installer layout, look under `licenses/dependencies/` for
the same files. Keep the supplemental notices with any separately copied
runtime that uses them.

## Distributed frontend and native application

- The Linux GTK3 dependency GLib 0.18.5 uses a local **MIT** source backport;
  upstream `LICENSE` and `COPYRIGHT` are retained in `vendor/glib` and the notice
  copy in `licenses/supplemental/glib-0.18.5-MIT.txt`. The public API/version stay
  0.18.5; GNOME native library licenses remain separate. Exact source identities,
  target reachability and advisory status are in `security/glib-backport.md` and
  `security/glib-provenance.json`. The imported verification/regression helpers
  are Apache-2.0, with their original full terms in
  `licenses/supplemental/glib-backport-tools-APACHE-2.0.txt`.

- React, CodeMirror 6, @uiw/react-codemirror, Zustand and fflate use MIT.
- Lucide React 1.82.0 uses ISC. The Feather-derived icons listed in its
  license also carry the MIT notice for Cole Bemis. Both texts and the icon
  list appear in [the collected notices](licenses/KNOWLEDGE_DEPENDENCY_LICENSE_TEXTS.txt).
- JSXGraph 1.14.3 (see [package-lock.json](package-lock.json)) is offered under
  LGPL-3.0-or-later OR MIT. This application uses the MIT option.
  Its executable expression parsers are excluded from the production bundle.
- KaTeX 0.19.1 code uses MIT. Its fonts use the SIL Open Font License 1.1.
  The [font notices and license](licenses/supplemental/KaTeX-0.19.1-OFL.txt)
  list the reserved names for all twelve families.
- Tauri and the Rust dependency graph: see the actual package license expressions
  and notices in `licenses/rust-build-inventory.json` and the consolidated texts.
  That inventory includes build and platform-specific dependencies as well as
  linked dependencies; it does not imply every crate is shipped on every platform.
  For ring 0.17.14, see the [once_cell and fiat notices](licenses/supplemental/ring-0.17.14-nested.txt)
  from subdirectories of the locked crate.

`licenses/npm-inventory.json` records installed production package versions,
registry origins, integrity fields and notice filenames. `Cargo.lock` records Rust
registry checksums. `licenses/THIRD_PARTY_LICENSE_TEXTS.txt` contains the actual
original collection of copyright and license texts. Additional notices appear
in `licenses/KNOWLEDGE_DEPENDENCY_LICENSE_TEXTS.txt`. These files and the inventories
record earlier collections and may refer to older versions. For a new build, follow
the [collection instructions](licenses/README.md) and check the resulting inventories
against both lockfiles.
Missing/UNDECLARED metadata is disclosed; do not infer a license from a name.
Some published archives omit their notice files. For the Windows distribution,
the missing CodeMirror wrapper, alloc-stdlib, defmt-parser, selectors and WebView2
texts are supplied in `licenses/supplemental/`; exact upstream commits, SHA-256
and package mappings are in `licenses/supplemental-sources.json`. The selectors
MPL-2.0 corresponding source is the exact public crate/source commit recorded
there. Experimental-platform build dependencies are inventoried but not shipped
as native release binaries.

## Separately installed ManimGL runtime

The normal installer does not contain Python, uv, ManimGL, FFmpeg, Pango or LaTeX.
Runtime installation is a separate explicit download action.

- ManimGL is **3b1b/manim**, MIT, immutable tag v1.7.2 at
  `f427fc67df75513be0cd3f3329e327a9a19401c3`. Its tagged package metadata and banner
  report 1.7.1; the immutable source identity, not the banner, identifies this build.
- uv 0.13.5: MIT OR Apache-2.0. Its Windows download is checked against a pinned
  SHA-256 before execution. It downloads verified python-build-standalone CPython
  3.11.14; the Python distribution retains PSF and bundled-library notices.
- Python dependencies are pinned with source/wheel hashes in
  `src-tauri/runtime/requirements.lock`. Actual installed package metadata and
  license file references are in `licenses/python-runtime-inventory.json`.
- The mapbox-earcut 2.1.0 Windows CPython 3.11 wheel includes the ISC notice
  for the Python bindings. The [Mapbox library notice](licenses/supplemental/mapbox-earcut-2.1.0-ISC.txt)
  comes from the matching source archive. Keep both if you copy the runtime.
- imageio-ffmpeg 0.6.0's Python wrapper is BSD-2-Clause. Its included FFmpeg binary
  is GPL-licensed and separately governed; the GPL/source/build references shipped
  by the wheel are retained. FFmpeg is copied only into the managed runtime's
  private `bin` directory. See [imageio-ffmpeg](https://github.com/imageio/imageio-ffmpeg)
  and the binary's own `ffmpeg -L` / `ffmpeg -buildconf` output.
- manimpango and its bundled native Pango/Cairo-related components have their own
  LGPL/MIT/BSD notices. Their actual wheel license files are retained and collected.
- The PyOpenGL 3.1.10 wheel omits a standalone license text. Its exact PyPI source
  archive was checked with SHA-256 and its license files are supplied separately
  as `licenses/PyOpenGL-3.1.10-LICENSE.txt`; provenance is recorded in
  `licenses/supplemental-sources.json`. Full GPLv3 text for the downloaded FFmpeg
  binary is supplied as `licenses/FFmpeg-GPL-3.0.txt`. Runtime setup also collects
  installed notices and the binary's own license/build output locally.
- LaTeX/dvisvgm are optional user-selected native tools, not application assets.

Downloaded wheels retain their `.dist-info` license files. Do not remove those
directories when copying an environment. Runtime diagnostics expose package and
source identities; installing project dependencies requires separate authorization.

## User content and external sources

The application license does **not** automatically determine the rights in user
Python scenes, rendered videos, private resources, external simulations or textbooks.
Share metadata must state the applicable content license and preserve third-party
attribution. An unspecified license is not permission to redistribute. Textbook
references are external metadata; textbooks are not bundled.

The bundled demonstration video is generated from this repository's example
source. Its share manifest explicitly states the example's license. Screenshots
show the actual application and do not certify third-party service uptime.
