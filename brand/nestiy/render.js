// Renders every svg/*.svg to png/<name>.png (transparent) at SIZE px.  node render.js [size] [name-prefix]
// e.g. node render.js 2048 nestiy-holiday-   renders only the holiday poses.
const { chromium } = require('/opt/node-tools/node_modules/playwright');
const fs = require('fs'), path = require('path');
const size = +(process.argv[2] || 2048);
const only = process.argv[3] || '';
(async () => {
  const dir = path.join(__dirname, 'svg'), out = path.join(__dirname, 'png');
  fs.mkdirSync(out, { recursive: true });
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: size, height: size } });
  for (const f of fs.readdirSync(dir).filter(f => f.endsWith('.svg') && f.startsWith(only))) {
    const svg = fs.readFileSync(path.join(dir, f), 'utf8').replace('width="1024" height="1024"', `width="${size}" height="${size}"`);
    await page.setContent(`<html><body style="margin:0;background:transparent">${svg}</body></html>`);
    await page.screenshot({ path: path.join(out, f.replace('.svg', '.png')), omitBackground: true, clip: { x: 0, y: 0, width: size, height: size } });
  }
  await browser.close();
})();
