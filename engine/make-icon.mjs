// Draws the launcher icon: a house with an open, sunlit door.
import sharp from 'sharp';
import { mkdir, writeFile } from 'node:fs/promises';

const RES = new URL('../android/app/src/main/res/', import.meta.url);
const house = '<path d="M54 29 82 52v5h-5v22H31V57h-5v-5z" fill="#fff"/><path d="M47 79V60h14v19z" fill="#f2b134"/><path d="M61 60l7-4v26l-7-3z" fill="#d3dce3"/>';
const svg = (body) => Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 108 108">${body}</svg>`);
const save = async (dir, name, image) => {
  await mkdir(new URL(`${dir}/`, RES), { recursive: true });
  await image.png().toFile(decodeURIComponent(new URL(`${dir}/${name}.png`, RES).pathname.slice(1)));
};
for (const [d, k] of Object.entries({ mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 })) {
  await save(`mipmap-${d}`, 'ic_launcher', sharp(svg(`<rect x="8" y="8" width="92" height="92" rx="20" fill="#17324d"/>${house}`), { density: 300 }).resize(48 * k));
  await save(`mipmap-${d}`, 'ic_launcher_foreground', sharp(svg(house), { density: 300 }).resize(108 * k));
}
await mkdir(new URL('mipmap-anydpi-v26/', RES), { recursive: true });
await writeFile(new URL('mipmap-anydpi-v26/ic_launcher.xml', RES), `<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/icon_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
`);
await writeFile(new URL('values/icon.xml', RES), `<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="icon_background">#17324D</color>
</resources>
`);
