import { createClient } from '@supabase/supabase-js';
import { readFile, readdir } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const source = path.join(root, 'image', 'achievement', 'processed');
const url = process.env.VITE_SUPABASE_URL || process.env.SUPABASE_URL;
const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
if (!url || !key) throw new Error('Set SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY in the environment before uploading.');
const supabase = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });

async function visit(directory, prefix = '') {
  for (const entry of await readdir(directory, { withFileTypes: true })) {
    const local = path.join(directory, entry.name);
    const objectPath = prefix ? `${prefix}/${entry.name}` : entry.name;
    if (entry.isDirectory()) await visit(local, objectPath);
    else if (entry.name.endsWith('.png')) {
      const { error } = await supabase.storage.from('trophy-cups').upload(objectPath, await readFile(local), {
        contentType: 'image/png', cacheControl: '31536000', upsert: true,
      });
      if (error) throw new Error(`Upload failed for ${objectPath}: ${error.message}`);
      console.log(`Uploaded ${objectPath}`);
    }
  }
}

await visit(source);
