import { useEffect, useRef, useState } from 'react';

function fitFont(ctx, text, maxWidth, startingSize, minSize = 12) {
  let size = startingSize;
  while (size > minSize) {
    ctx.font = `700 ${size}px Arial, sans-serif`;
    if (ctx.measureText(text).width <= maxWidth) break;
    size -= 1;
  }
  return size;
}

export async function renderTrophyCanvas({ imageUrl, league, division, club, manager, season }) {
  const image = new Image();
  image.crossOrigin = 'anonymous';
  image.src = imageUrl;
  await new Promise((resolve, reject) => {
    image.onload = resolve;
    image.onerror = () => reject(new Error('Trophy image could not be loaded for download.'));
  });
  const canvas = document.createElement('canvas');
  canvas.width = 900;
  canvas.height = 900;
  const ctx = canvas.getContext('2d');
  ctx.drawImage(image, 0, 0, 900, 900);
  const plaque = { x: 115, y: 714, w: 670, h: 150 };
  ctx.fillStyle = '#10213b';
  ctx.fillRect(plaque.x, plaque.y, plaque.w, plaque.h);
  ctx.strokeStyle = '#e8b84f';
  ctx.lineWidth = 5;
  ctx.strokeRect(plaque.x + 2.5, plaque.y + 2.5, plaque.w - 5, plaque.h - 5);
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillStyle = '#f6d783';
  const title = `${league}${division ? ` · ${division}` : ''}`;
  ctx.font = `700 ${fitFont(ctx, title, 620, 25, 15)}px Arial, sans-serif`;
  ctx.fillText(title, 450, 740, 620);
  ctx.fillStyle = '#ffffff';
  const subtitle = [club, manager].filter(Boolean).join(' · ');
  ctx.font = `700 ${fitFont(ctx, subtitle, 620, 20, 12)}px Arial, sans-serif`;
  if (subtitle) ctx.fillText(subtitle, 450, 785, 620);
  ctx.fillStyle = '#e6eaf0';
  ctx.font = '600 18px Arial, sans-serif';
  ctx.fillText(String(season), 450, 832, 620);
  return canvas;
}

export default function TrophyCanvas({ imageUrl, league, division, club, manager, season, canDownload = false }) {
  const canvasRef = useRef(null);
  const [error, setError] = useState('');
  useEffect(() => {
    let mounted = true;
    renderTrophyCanvas({ imageUrl, league, division, club, manager, season }).then(rendered => {
      if (!mounted || !canvasRef.current) return;
      const canvas = canvasRef.current;
      canvas.width = rendered.width;
      canvas.height = rendered.height;
      canvas.getContext('2d').drawImage(rendered, 0, 0);
      setError('');
    }).catch(reason => mounted && setError(reason.message || 'Trophy artwork is not available yet.'));
    return () => { mounted = false; };
  }, [imageUrl, league, division, club, manager, season]);

  async function download() {
    try {
      setError('');
      const canvas = await renderTrophyCanvas({ imageUrl, league, division, club, manager, season });
      const link = document.createElement('a');
      link.download = `goalquest-${String(league).toLowerCase().replace(/[^a-z0-9]+/g, '-')}-${season}.png`;
      link.href = canvas.toDataURL('image/png');
      link.click();
    } catch (reason) {
      setError(reason.message || 'Could not download this trophy.');
    }
  }

  return <div className="space-y-2">
    <canvas ref={canvasRef} aria-label={`${league} ${division} trophy`} className="w-full rounded-lg" />
    {canDownload && <button type="button" onClick={download} className="w-full rounded-lg bg-amber-500 px-3 py-2 text-sm font-black text-slate-950 hover:bg-amber-400">Download Trophy PNG</button>}
    {error && <p role="status" className="text-xs font-semibold text-rose-600">{error}</p>}
  </div>;
}
