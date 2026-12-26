// Draws the brand mark in every form the app needs. Run: node scripts/brand.js (needs Playwright with Chromium).
const { chromium } = require('playwright')
const path = require('path')
const assets = path.join(__dirname, '../ios/Collage/Assets.xcassets')

const looks = {
  light: { sky: ['#6aa9ea', '#3f7fcb'], sun: ['#ffb03b', '#f27f1b'], sea: ['#17a09a', '#0f7c82'], disc: '#ffffff', hill: '#d9650f', wave: '#0b6169', line: '#ffffff' },
  dark: { sky: ['#2f5f96', '#1e426e'], sun: ['#c9741a', '#984c0c'], sea: ['#0e6b6c', '#084a50'], disc: '#dfeaf5', hill: '#743706', wave: '#05343a', line: '#f2f5f7' },
  // iOS colors this one itself, from its lightness
  tinted: { sky: ['#8c8c8c', '#707070'], sun: ['#b4b4b4', '#949494'], sea: ['#5c5c5c', '#444444'], disc: '#f4f4f4', hill: '#7c7c7c', wave: '#303030', line: '#ffffff' },
}

// Three slanted panes with inline borders: between the panes, none at the edge.
const mark = (c) => {
  const g = (id, [a, b]) => `<linearGradient id="${id}" x1="0" y1="0" x2="0.3" y2="1"><stop offset="0" stop-color="${a}"/><stop offset="1" stop-color="${b}"/></linearGradient>`
  return `<defs>${g('sky', c.sky)}${g('sun', c.sun)}${g('sea', c.sea)}
    <clipPath id="right"><path d="M630 0H1024V645L512 512Z"/></clipPath></defs>
    <path d="M0 0H630L512 512L0 379Z" fill="url(#sky)"/>
    <circle cx="272" cy="214" r="92" fill="${c.disc}"/>
    <g clip-path="url(#right)"><path d="M500 0H1024V700H500Z" fill="url(#sun)"/><path d="M470 640L742 262L864 420L934 336L1100 560V760H470Z" fill="${c.hill}"/></g>
    <path d="M0 379L1024 645V1024H0Z" fill="url(#sea)"/>
    <path d="M0 822Q256 712 512 822T1024 822V1024H0Z" fill="${c.wave}"/>
    <path d="M-40 368.6L1064 655.4M639.2 -40L512 512" stroke="${c.line}" stroke-width="44" fill="none"/>`
}

;(async () => {
  const browser = await chromium.launch()
  const draw = async (look, side, radius, file) => {
    const page = await browser.newPage({ viewport: { width: side, height: side } })
    await page.setContent(`<body style="margin:0;background:transparent"><svg width="${side}" height="${side}" viewBox="0 0 1024 1024" style="display:block;border-radius:${radius * 100}%">${mark(looks[look])}</svg>`)
    await page.screenshot({ path: path.join(assets, file), omitBackground: radius > 0 })
    await page.close()
  }
  await draw('light', 1024, 0, 'AppIcon.appiconset/icon-1024.png')
  await draw('dark', 1024, 0, 'AppIcon.appiconset/icon-dark-1024.png')
  await draw('tinted', 1024, 0, 'AppIcon.appiconset/icon-tinted-1024.png')
  for (const n of [1, 2, 3]) await draw('light', 96 * n, 0.225, `BrandMark.imageset/mark@${n}x.png`)
  await browser.close()
})()
