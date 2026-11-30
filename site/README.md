# Landing page

The page at https://cleanerxcode.adrianosouzacosta.com.br/ is this folder, served from the same Cloudflare R2 bucket as the downloads (`cleanerxcode-downloads`).

- `site/index.html` is uploaded as `index.html` and `site/assets/*` as `assets/*`, so the folder maps one to one onto the bucket root. Paths in the page are relative, so it also opens straight from disk.
- R2 has no index document, so a URL Rewrite Rule on the `adrianosouzacosta.com.br` zone serves `/` from `/index.html` for this hostname only. Every other path (`/latest/CleanerXcode.dmg`, `/appcast.xml`, the versioned files) is untouched.
- The version under the download button comes from `/appcast.xml`, the feed the app reads, so the page never needs editing for a release.
- `assets/demo.mp4` and `assets/poster.png` come from `resources/preview.gif` (ffmpeg, H.264, frame 50 for the poster). Regenerate them when the GIF changes.

To publish a change, upload the changed files with `Content-Type` set (`text/html; charset=utf-8`, `video/mp4`, `image/png`) and a short `Cache-Control` for `index.html` (`public, max-age=300`).
