import { createClient } from '@supabase/supabase-js';
import { readFile, mkdir, readdir, writeFile } from 'node:fs/promises';
import { spawn } from 'node:child_process';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const manifest = JSON.parse(await readFile(path.join(root, 'image/achievement/processed/manifest.json'), 'utf8'));
const objects = [...manifest.tiers, ...manifest.special_awards].map(item => item.storage_path);
const envText = await readFile(path.join(root, '.env'), 'utf8');
const url = process.env.SUPABASE_URL || process.env.VITE_SUPABASE_URL || envText.match(/^VITE_SUPABASE_URL=(.*)$/m)?.[1]?.trim();
const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
if (!url || !key) throw new Error('Set SUPABASE_SERVICE_ROLE_KEY and VITE_SUPABASE_URL before running.');

const work = path.join(root, '.tmp', 'trophy-background-removal');
const sourceDir = path.join(work, 'source');
const outputDir = path.join(work, 'output');
await mkdir(sourceDir, { recursive: true });
const supabase = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });

for (const objectPath of objects) {
  const { data, error } = await supabase.storage.from('trophy-cups').download(objectPath);
  if (error) throw new Error(`Could not download ${objectPath}: ${error.message}`);
  const target = path.join(sourceDir, objectPath);
  await mkdir(path.dirname(target), { recursive: true });
  await writeFile(target, Buffer.from(await data.arrayBuffer()));
}

await new Promise((resolve, reject) => {
  const child = spawn('python', [path.join(root, 'scripts/remove-transparent-backgrounds.py'), sourceDir, outputDir], {
    cwd: root,
    stdio: 'inherit',
    env: { ...process.env, U2NET_HOME: path.join(root, '.tmp', 'u2net-models') },
  });
  child.once('error', reject);
  child.once('exit', code => code === 0 ? resolve() : reject(new Error(`Background removal exited with code ${code}`)));
});

async function visit(directory, prefix = '') {
  for (const entry of await readdir(directory, { withFileTypes: true })) {
    const local = path.join(directory, entry.name);
    const objectPath = prefix ? `${prefix}/${entry.name}` : entry.name;
    if (entry.isDirectory()) await visit(local, objectPath);
    else if (entry.name.endsWith('.png')) {
      const { error } = await supabase.storage.from('trophy-cups').upload(objectPath, await readFile(local), {
        contentType: 'image/png', cacheControl: '31536000', upsert: true,
      });
      if (error) throw new Error(`Could not overwrite ${objectPath}: ${error.message}`);
      console.log(`Overwrote ${objectPath}`);
    }
  }
}
await visit(outputDir);
console.log(`Completed transparent background removal for ${objects.length} bucket images.`);
