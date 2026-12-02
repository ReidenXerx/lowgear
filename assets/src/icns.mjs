#!/usr/bin/env node
/**
 * Builds Resources/AppIcon.icns from icon.svg (128 px and up) and icon-small.svg (16 and 32 px),
 * plus assets/icon-512.png for the README.
 *
 *   node icns.mjs            (run from assets/src; needs Playwright, see README.md)
 *
 * Each size is drawn from the vector at that size, not scaled down from 1024, so small sizes stay sharp.
 */
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { execFileSync } from "node:child_process";
import { createRequire } from "node:module";

const here = path.dirname(new URL(import.meta.url).pathname);
const repo = path.resolve(here, "../..");
function loadPlaywright() {
  for (const from of [process.env.PLAYWRIGHT_MODULE, here].filter(Boolean)) {
    try { return createRequire(path.join(path.resolve(from), "package.json"))("playwright"); } catch { /* next */ }
  }
  console.error("✗ playwright not found: `npm i --no-save playwright` here, or set PLAYWRIGHT_MODULE");
  process.exit(1);
}
// iconset name → [pixels, source]
const SIZES = [
  ["icon_16x16", 16, "icon-small.svg"], ["icon_16x16@2x", 32, "icon-small.svg"],
  ["icon_32x32", 32, "icon-small.svg"], ["icon_32x32@2x", 64, "icon.svg"],
  ["icon_128x128", 128, "icon.svg"], ["icon_128x128@2x", 256, "icon.svg"],
  ["icon_256x256", 256, "icon.svg"], ["icon_256x256@2x", 512, "icon.svg"],
  ["icon_512x512", 512, "icon.svg"], ["icon_512x512@2x", 1024, "icon.svg"],
];
const set = fs.mkdtempSync(path.join(os.tmpdir(), "lowgear-")) + "/AppIcon.iconset";
fs.mkdirSync(set);
const { chromium } = loadPlaywright();
const browser = await chromium.launch();
try {
  for (const [name, px, src] of SIZES) {
    const page = await browser.newPage({ viewport: { width: px, height: px } });
    const svg = fs.readFileSync(path.join(here, src), "utf8");
    await page.setContent(`<html><body style="margin:0;background:transparent">${svg.replace(/width="1024" height="1024"/, `width="${px}" height="${px}"`)}</body></html>`);
    await page.screenshot({ path: `${set}/${name}.png`, omitBackground: true, clip: { x: 0, y: 0, width: px, height: px } });
    await page.close();
  }
} finally {
  await browser.close();
}
fs.mkdirSync(path.join(repo, "Resources"), { recursive: true });
execFileSync("iconutil", ["-c", "icns", set, "-o", path.join(repo, "Resources/AppIcon.icns")]);
fs.copyFileSync(`${set}/icon_256x256@2x.png`, path.join(repo, "assets/icon-512.png"));
console.log(`✓ Resources/AppIcon.icns (${SIZES.length} sizes) and assets/icon-512.png`);
