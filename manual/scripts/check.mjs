import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { join, relative, sep } from 'node:path';
import { parse } from 'parse5';

const root = 'dist';
const pages = new Map();
const problems = [];
const files = (dir) => readdirSync(dir, { withFileTypes: true })
  .flatMap(entry => entry.isDirectory() ? files(join(dir, entry.name)) : [join(dir, entry.name)]);
function* walk(node) {
  yield node;
  for (const child of node.childNodes ?? []) yield* walk(child);
}
for (const file of files(root).filter(f => f.endsWith('.html'))) {
  const route = '/' + relative(root, file).split(sep).join('/').replace(/index\.html$/, '');
  const doc = parse(readFileSync(file, 'utf8'));
  const ids = new Set();
  const urls = new Set();
  let titles = 0;
  for (const el of walk(doc)) {
    const attrs = Object.fromEntries((el.attrs ?? []).map(a => [a.name, a.value]));
    if (attrs.id) ids.add(attrs.id);
    if (el.tagName === 'h1') titles++;
    if (el.tagName === 'img' && !('alt' in attrs)) problems.push(route + ' image missing alt');
    if (attrs.href) urls.add(attrs.href);
    if (attrs.src) urls.add(attrs.src);
  }
  if (titles !== 1) problems.push(route + ' has ' + titles + ' main headings');
  pages.set(route, { ids, urls });
}
const origin = 'https://manual.invalid';
for (const [route, page] of pages) {
  for (const url of page.urls) {
    const target = new URL(url, origin + route);
    if (target.origin !== origin) continue;
    const path = decodeURIComponent(target.pathname);
    const dest = pages.get(path);
    if (!dest && !existsSync(join(root, path))) problems.push(route + ' → ' + url);
    if (dest && target.hash && !dest.ids.has(decodeURIComponent(target.hash.slice(1)))) {
      problems.push(route + ' missing anchor ' + url);
    }
  }
}
for (const source of files('src/content/docs').filter(f => /\.mdx?$/.test(f))) {
  const slug = relative('src/content/docs', source).split(sep).join('/').replace(/\.mdx?$/, '');
  if (slug === 'index') continue;
  const path = '/' + slug + '/';
  if (!pages.has(path) || !pages.get('/').urls.has(path)) problems.push('Unlisted guide ' + path);
}
if (!existsSync('dist/pagefind/pagefind.js')) problems.push('Missing search index');
if (problems.length) throw new Error([...new Set(problems)].join('\n'));
console.log('Verified ' + pages.size + ' pages, local links, anchors, image labels and search assets.');
