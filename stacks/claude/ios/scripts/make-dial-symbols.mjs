// Draws the Control Center button's dial icons into Shared/Dial.xcassets. iOS accepts only symbol
// images there, and Apple's own gauge symbols are empty on the left, the opposite of this dial.
// Run it after changing the drawing: node stacks/claude/ios/scripts/make-dial-symbols.mjs
import { mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const catalog = join(import.meta.dirname, '../Shared/Dial.xcassets');

// `DialGeometry` in NotchCore's FuelGauge.swift: E at 60° and F at −60°, clockwise from 12 o'clock.
const center = { x: 100, y: 104 };
const radius = 78;
const angle = (left) => 60 - 120 * left;

// Heavier than Notch's dial, to stay readable at the smallest size.
const arcWidth = 13;
const needleWidth = 17;
const needleLength = 55;
const hubRadius = 14;

// The dial's box in the units above, and how large it is drawn in the symbol template.
const box = { left: 18, right: 182, top: 19.5, bottom: 118 };
const scale = 1;

const point = (deg, r, from = center) => {
  const rad = (deg * Math.PI) / 180;
  return { x: from.x + r * Math.sin(rad), y: from.y - r * Math.cos(rad) };
};
const show = ({ x, y }) => `${((x - box.left) * scale).toFixed(2)} ${((y - box.bottom) * scale).toFixed(2)}`;

/** Curves along a circle, continuing from the point at `from` degrees. */
function curve(from, to, r, middle = center) {
  const count = Math.ceil(Math.abs(to - from) / 30);
  const step = (to - from) / count;
  const reach = (4 / 3) * Math.tan((step * Math.PI) / 720) * r;
  return Array.from({ length: count }, (_, i) => {
    const [a, b] = [from + step * i, from + step * (i + 1)];
    const [start, end] = [point(a, r, middle), point(b, r, middle)];
    const [out, back] = [point(a + 90, reach, start), point(b - 90, reach, end)];
    return `C${show(out)} ${show(back)} ${show(end)}`;
  }).join('');
}

// Symbols are filled shapes, so each line is drawn as its outline.
function arc() {
  const [from, to, half] = [angle(1), angle(0), arcWidth / 2];
  return [
    `M${show(point(from, radius + half))}`,
    curve(from, to, radius + half),
    curve(to, to + 180, half, point(to, radius)),
    curve(to, from, radius - half),
    curve(from + 180, from + 360, half, point(from, radius)),
    'Z',
  ].join('');
}

function needle(left) {
  const [deg, half] = [angle(left), needleWidth / 2];
  const tip = point(deg, needleLength);
  return [
    `M${show(point(deg - 90, half))}`,
    `L${show(point(deg - 90, half, tip))}`,
    curve(deg - 90, deg + 90, half, tip),
    `L${show(point(deg + 90, half))}`,
    'Z',
  ].join('');
}

const hub = `M${show(point(0, hubRadius))}${curve(0, 360, hubRadius)}Z`;

/** F or E as a block letter, 20 wide and 32 high. */
function letter(name, x) {
  const [y, w, h, t] = [86, 20, 32, 7];
  const mid = y + (h - t) / 2;
  const corners = [
    [x, y],
    [x + w, y],
    [x + w, y + t],
    [x + t, y + t],
    [x + t, mid],
    [x + w - 3, mid],
    [x + w - 3, mid + t],
    [x + t, mid + t],
    ...(name === 'E'
      ? [
          [x + t, y + h - t],
          [x + w, y + h - t],
          [x + w, y + h],
        ]
      : [[x + t, y + h]]),
    [x, y + h],
  ];
  return `M${corners.map(([cx, cy]) => show({ x: cx, y: cy })).join('L')}Z`;
}

/** Apple's symbol template. A symbol with fewer than these three weights compiles, but Control
 * Center then draws nothing. All three hold the same dial. */
function template(title, paths) {
  const [baseline, capHeight] = [696, 70.459];
  // Centers the dial on the height of a capital letter, as Apple's symbols are.
  const bottom = baseline + ((box.bottom - box.top) * scale - capHeight) / 2;
  const line = (id, d) => `  <path id="${id}" fill="none" stroke="#27AAE1" stroke-width="0.5" d="${d}"/>`;
  const guides = Object.entries({ S: baseline, M: 1126, L: 1556 }).flatMap(([size, y]) => [
    line(`Baseline-${size}`, `M263 ${y}L3036 ${y}`),
    line(`Capline-${size}`, `M263 ${y - capHeight}L3036 ${y - capHeight}`),
  ]);
  const weights = Object.entries({ 'Ultralight-S': 500, 'Regular-S': 1400, 'Black-S': 2300 });
  const margins = weights.flatMap(([weight, x]) => {
    const right = (x + (box.right - box.left) * scale).toFixed(2);
    return [
      line(`left-margin-${weight}`, `M${x} 600L${x} 720`),
      line(`right-margin-${weight}`, `M${right} 600L${right} 720`),
    ];
  });
  const outlines = paths.map((d) => `   <path d="${d}"/>`);
  const glyphs = weights.flatMap(([weight, x]) => [
    `  <g id="${weight}" transform="matrix(1 0 0 1 ${x} ${bottom.toFixed(2)})">`,
    ...outlines,
    '  </g>',
  ]);
  return `<?xml version="1.0" encoding="UTF-8"?>
<svg version="1.1" xmlns="http://www.w3.org/2000/svg" width="3300" height="2200">
 <title>${title}</title>
 <g id="Notes">
  <text id="template-version" x="3036" y="1933" text-anchor="end">Template v.3.0</text>
 </g>
 <g id="Guides">
${[...guides, ...margins].join('\n')}
 </g>
 <g id="Symbols">
${glyphs.join('\n')}
 </g>
</svg>
`;
}

const json = (value) => `${JSON.stringify(value, null, 2)}\n`;
const info = { author: 'xcode', version: 1 };

function write(name, paths) {
  const folder = join(catalog, `${name}.symbolset`);
  mkdirSync(folder, { recursive: true });
  writeFileSync(join(folder, `${name}.svg`), template(name, paths));
  writeFileSync(
    join(folder, 'Contents.json'),
    json({ info, symbols: [{ filename: `${name}.svg`, idiom: 'universal' }] }),
  );
}

rmSync(catalog, { recursive: true, force: true });
mkdirSync(catalog, { recursive: true });
writeFileSync(join(catalog, 'Contents.json'), json({ info }));

const face = [arc(), letter('F', 18), letter('E', 162)];
write('dial-no-needle', face);
for (let percent = 0; percent <= 100; percent += 10) {
  write(`dial-${percent}`, [...face, needle(percent / 100), hub]);
}
