# Meshbase user manual

This independent Astro Starlight site documents the Meshbase 2.0.2 Android app. [Start reading](src/content/docs/start/first-radio.md) or see the [screenshot checklist](SCREENSHOTS.md). The production site is generated from the Markdown guides, not from Flutter. No Android SDK is needed.

## Local development

Use the Node version in `.node-version` and its bundled npm. Run the following from the repository root.

```sh
cd manual
npm ci
npm run dev
```

Open the local URL printed by Astro. Before submitting a change, stop development mode and run the production checks.

```sh
npm run build
npm run preview
```

The build creates a static `dist/` directory, indexes pages with Pagefind, then verifies local links, heading anchors, image alt attributes, page titles, search assets and homepage coverage. Test search in the production preview. Without a site origin, local builds skip the optional sitemap.

## Cloudflare Pages

Create a Pages project connected to the Meshbase repository. Choose the production branch `main` and these settings.

| Setting | Value |
| --- | --- |
| Root directory | `manual` |
| Build command | `npm run build` |
| Build output directory | `dist` |
| Node version | `24.20.0` via `.node-version` or `NODE_VERSION` |
| Optional `SITE_URL` | Full canonical origin with scheme, e.g. `https://manual.example.org` |

Allow the normal npm dependency installation including development dependencies. If no canonical origin is configured the site uses `CF_PAGES_URL` for the deployment when available. Serve from the domain root. Do not add a single-page app rewrite. A direct upload can use the generated `dist/` contents. The repository does not contain the generated site or Cloudflare credentials.

After deployment check a deep link like `/insights/health/`, search for “waypoint”, switch themes, and try the mobile navigation. Confirm an unknown URL shows the custom 404 page.

## Editing and screenshots

- Guides live in `src/content/docs/<chapter>/<slug>.md`. Include a unique title, a brief description and a numerical `sidebar.order`. The homepage lists the guides in each chapter. To add a chapter, add it to `src/sections.mjs`; the sidebar and homepage contents both read that list.
- Keep routes stable. Link with root-relative paths ending in a slash. Verify labels and workflows against the released Android UI and its tests.
- Colours in `src/styles/guide.css` mirror the app palette in `lib/app/theme/meshbase_theme.dart`. Change a token there, not a raw colour in a component, and keep it in step when the app palette changes. Text uses self-hosted IBM Plex Sans and Mono from `@fontsource`.
- Use the [capture list](SCREENSHOTS.md) to track missing images. Place only approved assets in `public/screens/` and embed a Markdown image such as `![Description](/screens/example.webp)` in the matching guide near the step it explains. Write alternative text that describes the relevant state. Keep the instructions complete without the image. Review both themes and small phones.
- The header, favicon and homepage reuse `public/meshbase.png`, copied from Android’s `mipmap-xxxhdpi/ic_launcher_round.png`. Refresh it when branding changes. The version label is in `src/components/GuideHome.astro`. Update version-specific install links and the package version with stable releases.
