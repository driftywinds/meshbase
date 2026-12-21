import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';

const sections = [
  ['Start here', 'start'],
  ['Connect & tune', 'radio'],
  ['Chats & channels', 'chats'],
  ['Contacts & nodes', 'contacts'],
  ['Maps & Field mode', 'maps'],
  ['Telemetry', 'telemetry'],
  ['Insights & troubleshooting', 'insights'],
  ['Radio tools & administration', 'tools'],
  ['App settings & data', 'settings'],
  ['Reference', 'reference'],
];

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
      customCss: ['./src/styles/guide.css'],
      social: [{ icon: 'github', label: 'Meshbase on GitHub', href: 'https://github.com/driftywinds/meshbase' }],
      sidebar: sections.map(([label, directory]) => ({
        label, items: [{ autogenerate: { directory } }], collapsed: directory !== 'start',
      })),
    }),
  ],
});
