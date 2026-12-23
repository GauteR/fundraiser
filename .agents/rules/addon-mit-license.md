---
description: Every addon repo carries a LICENSE with copyright GauteR (MIT)
---

# Addon license

Every nested addon repo under `addons/<repo>/` has a `LICENSE` file at its root, copyright holder **GauteR**, with the year of first publication (e.g. `Copyright (c) 2026 GauteR`).

- All addons use the standard MIT text (owner decision 2026-12-23, no exceptions). Keep a custom "personal use" license out of the README.
- File name `LICENSE`, no `.md`.
- README ends with `## License` pointing at the file, e.g. `[MIT](LICENSE) © 2026 GauteR`.
- `.pkgmeta` `ignore` leaves `LICENSE` out, so it ships in the zip.
- Scaffolding a new addon creates `LICENSE` and the README license section together with `README.md` and `docs/CURSEFORGE.md`.
