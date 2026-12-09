import { readFile, writeFile, readdir } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import sharp from 'sharp';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const source = path.join(root, 'image', 'achievement', 'processed');

async function fixImage(filePath) {
  const buffer = await readFile(filePath);
  const meta = await sharp(buffer).metadata();
  
  // Remove the plaque area (bottom 150px) — make it transparent so canvas can render
  const plaqueHeight = 150;
  const plaqueStart = meta.height - plaqueHeight;
  
  const topPart = await sharp(buffer)
    .extract({ left: 0, top: 0, width: meta.width, height: plaqueStart })
    .png()
    .toBuffer();
  
  // Create transparent plaque area
  const transparentPlaque = await sharp({
    create: {
      width: meta.width,
      height: plaqueHeight,
      channels: 4,
      background: { r: 0, g: 0, b: 0, alpha: 0 }
    }
  }).png().toBuffer();
  
  const fixed = await sharp({
    create: {
      width: meta.width,
      height: meta.height,
      channels: 4,
      background: { r: 0, g: 0, b: 0, alpha: 0 }
    }
  })
  .composite([
    { input: topPart, top: 0, left: 0 },
    { input: transparentPlaque, top: plaqueStart, left: 0 }
  ])
  .png()
  .toBuffer();
  
  await writeFile(filePath, fixed);
  return true;
}

async function visit(directory) {
  let fixedCount = 0;
  for (const entry of await readdir(directory, { withFileTypes: true })) {
    const local = path.join(directory, entry.name);
    if (entry.isDirectory()) {
      fixedCount += await visit(local);
    } else if (entry.name.endsWith('.png')) {
      if (await fixImage(local)) {
        console.log(`Fixed: ${local}`);
        fixedCount++;
      }
    }
  }
  return fixedCount;
}

const count = await visit(source);
console.log(`Fixed ${count} images with background issues.`);
