# Image sources

The app icon and the README images are drawn here and rendered with Playwright (Chromium). Fonts are
bundled in `fonts/` (Geist and JetBrains Mono, SIL Open Font License, see the `LICENSE-*.txt` files).

| Output | Source | What it is |
|---|---|---|
| `Resources/AppIcon.icns`, `assets/icon-512.png` | `icon.svg`, `icon-small.svg` via `icns.mjs` | The icon: a tortoise whose shell is a gauge with its needle at the low end. Same tile, grey and blue as the Quick Open, Editor and Git panel logos. `icon-small.svg` drops the ticks and needle for 16 and 32 px. `icon-sizes.html` shows every size on dark and light. |
| `preview.png` | `preview.html` | A **mock**, not a screenshot: the menu bar panel drawn in HTML, laid out as `Sources/Lowgear/MenuView.swift` lays it out. The processes, paths and numbers are made up. |
| `assets/rules.png` | `rules.html` + `rules-snapshot.png` | A **real** render of the rules window (`Lowgear --snapshot`), framed with a title bar. |

The menu bar and panel icons in the preview are SF Symbols. They are Apple's, so they aren't stored here:
`swift symbols.swift` draws them into `symbols/`, which is git-ignored. The app icon doesn't use them.

## Re-render

Playwright isn't a dependency of this repo. Install it just for this folder (node_modules is
git-ignored), or point `PLAYWRIGHT_MODULE` at a folder that has it:

```sh
cd assets/src
npm i --no-save playwright && npx playwright install chromium
swift symbols.swift                                      # SF Symbols for the preview
node icns.mjs                                            # Resources/AppIcon.icns + assets/icon-512.png
node render.mjs preview.html ../../preview.png 1600 1000
node render.mjs rules.html   ../rules.png      1600 auto
```

`render.mjs` waits for the page to set `window.__ready = true` and exits 1 on a page error or a broken
image. `preview.html` also fails the render when a command line would be clipped (shorten it in the
middle, as the app does) or when the panel doesn't fit the screen.

## A new rules snapshot

`Lowgear --snapshot <dir>` changes nothing, but it shows what is running on your Mac. Run made-up dev
servers first, so the "Matches now" line names them instead of your own processes:

```sh
PAD=$(printf 'x%.0s' $(seq 1 200))   # process.title can't be longer than the original command line
for t in "node /Users/dev/code/acme-shop/node_modules/.bin/craco start" \
         "node /Users/dev/code/acme-docs/node_modules/vite/bin/vite.js dev"; do
  node -e "process.title='$t'; setTimeout(()=>{}, 40000) // $PAD" &
done
build/Lowgear.app/Contents/MacOS/Lowgear --snapshot /tmp/lowgear-snap
cp /tmp/lowgear-snap/rules-dark.png assets/src/rules-snapshot.png
```

Look at the result before using it. The menu snapshots (`menu-*.png`) list your busiest processes, so
they aren't published.
