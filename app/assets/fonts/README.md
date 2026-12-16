# Bundled fonts

All three are SIL Open Font License 1.1 (see `OFL.txt`), from google/fonts:
- **Spectral** (serif — titles, group headers) — ofl/spectral
- **IBM Plex Mono** (data — quantities, units, scale factors, mono-caps labels) — ofl/ibmplexmono
- **Inter** (interface text) — provided by Forui (`packages/forui/Inter`), not bundled here

**Spectral's single quotes are redrawn.** As published, Spectral draws `’` and
`‘` as a straight wedge that reads as a prime at heading sizes (*What′s*).
`scripts/curl_spectral_quotes.py` replaces both, in every weight, with the
face's own full stop and a curled tail; the double quotes are composites of the
singles and follow. OFL 1.1 with no Reserved Font Name, so the files keep their
name. Run the script again after replacing any Spectral file;
`test/structure/serif_quotes_are_curled_test.dart` fails until you do.

Bundled (not fetched at runtime) because the app is offline-first. Wired into
the type roles in `lib/core/theme/ansi_theme.dart`.
