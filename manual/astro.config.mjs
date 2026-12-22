import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';
import { sections } from './src/sections.mjs';

export default defineConfig({
  site: process.env.SITE_URL || process.env.CF_PAGES_URL,
  trailingSlash: 'always',
  integrations: [
    starlight({
      title: 'Meshbase',
      description: 'The Meshbase 2.0 Android user manual for MeshCore companion radios.',
      favicon: '/meshbase.png',
      components: {
        Hero: './src/components/GuideHome.astro',
        Search: './src/components/HeaderActions.astro',
        SiteTitle: './src/components/Brand.astro',
      },
      customCss: [
        '@fontsource/ibm-plex-sans/400.css',
        '@fontsource/ibm-plex-sans/400-italic.css',
        '@fontsource/ibm-plex-sans/500.css',
        '@fontsource/ibm-plex-sans/600.css',
        '@fontsource/ibm-plex-mono/400.css',
        './src/styles/guide.css',
      ],
      social: [{ icon: 'github', label: 'Meshbase on GitHub', href: 'https://github.com/driftywinds/meshbase' }],
      sidebar: sections.map(({ label, directory }) => ({
        label, items: [{ autogenerate: { directory } }], collapsed: directory !== 'start',
      })),
    }),
  ],
});
