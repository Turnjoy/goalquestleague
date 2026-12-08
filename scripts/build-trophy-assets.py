"""Extract, diversify, shuffle, and export GoalQuest trophy base images.

Sources are read only. Outputs are deterministic so rerunning this script does not
change tier assignments unless the seed or source set changes.
Requires Pillow (python -m pip install Pillow).
"""
from pathlib import Path
from PIL import Image, ImageOps, ImageDraw, ImageFont, ImageFilter
import hashlib, json, random, re

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'image' / 'achievement'
OUT = SOURCE / 'processed'
SEED = 20261208
LEAGUES = [
 ('Apex Football League',['Premier','Apex Vanguard','Apex Circuit','Apex Outpost','Apex Arena']),
 ('Crown Super League',['Royal','Sovereign','Throne','Regency','Manor']),
 ('Diamond Elite League',['Elite','Prism','Vault','Core','Facet']),
 ('Platinum Champions League',['Championship','Masters','Citadel','Forge','Crucible']),
 ('Gold Masters League',['Grandmaster','Aurum','Bullion','Ingot','Reserve']),
 ('Silver Stars League',['Sterling','Supernova','Comet','Orbit','Horizon']),
 ('Bronze Victory League',['Valor','Triumph','Legion','Garrison','Conquest']),
 ('Copper Legends League',['Roots','Saga','Mythic','Odyssey','Relic']),
 ('Iron Warriors League',['Iron Fortress','Steel Bulwark','Vanguard Bastion','Armor Citadel','Siege Ground']),
 ('Steel Titans League',['Titan Core','Metal Vanguard','Colossus Ring','Forge Circuit','Alloy Arena']),
]

def slug(s): return re.sub(r'[^a-z0-9]+','-',s.lower()).strip('-')

def phash(image):
    im=ImageOps.grayscale(image).resize((9,8),Image.Resampling.LANCZOS)
    px=list(im.getdata()); bits=0
    for y in range(8):
        for x in range(8): bits=(bits<<1)|(px[y*9+x]>px[y*9+x+1])
    return bits

def features(im):
    im=ImageOps.fit(im.convert('RGB'),(96,96))
    h=phash(im)
    # Coarse color palette, 3x3 composition, and edge/silhouette occupancy.
    hist=im.resize((12,12)).histogram()[:]
    bins=[]
    for channel in range(3):
        vals=hist[channel*256:(channel+1)*256]
        bins.extend(sum(vals[i:i+32]) for i in range(0,256,32))
    composed=im.resize((3,3),Image.Resampling.LANCZOS)
    composition=[value for pixel in composed.getdata() for value in pixel]
    edges=im.convert('L').filter(ImageFilter.FIND_EDGES).resize((8,8),Image.Resampling.LANCZOS)
    silhouette=[value/255 for value in edges.getdata()]
    return h,bins,composition,silhouette

def distance(a,b):
    ah,ac,ap,ashape=a; bh,bc,bp,bshape=b
    hd=(ah^bh).bit_count()/64
    cd=sum(abs(x-y) for x,y in zip(ac,bc))/(2*12*12*3)
    composition=sum(abs(x-y) for x,y in zip(ap,bp))/(255*len(ap))
    silhouette=sum(abs(x-y) for x,y in zip(ashape,bshape))/len(ashape)
    return .4*hd + .3*cd + .15*composition + .15*silhouette

def draw_plaque(canvas, title, subtitle):
    draw=ImageDraw.Draw(canvas)
    draw.rectangle((115,714,785,864),fill=(16,33,59),outline=(232,184,79),width=5)
    try:
        font_path='C:/Windows/Fonts/arialbd.ttf'
        title_font=ImageFont.truetype(font_path,25)
        subtitle_font=ImageFont.truetype(font_path,23)
    except OSError:
        title_font=ImageFont.load_default(); subtitle_font=ImageFont.load_default()
    def fit(text,font,size,min_size):
        while size>min_size and draw.textbbox((0,0),text,font=font)[2]>620:
            size-=1
            try: font=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',size)
            except OSError: break
        return font
    title_font=fit(title,title_font,25,14); subtitle_font=fit(subtitle,subtitle_font,23,14)
    draw.text((450,740),title,font=title_font,fill=(246,215,131),anchor='mm')
    draw.text((450,805),subtitle,font=subtitle_font,fill=(255,255,255),anchor='mm')

def main():
    OUT.mkdir(parents=True,exist_ok=True)
    candidates=[]
    # Distinct standalone source assets.
    for p in sorted(SOURCE.glob('*.png')):
        if p.name.startswith('Ten '): continue
        im=Image.open(p).convert('RGB')
        candidates.append((p.stem,im,p.name))
    # Three distinct collage sources (their duplicate numbered copies are ignored).
    collages=[SOURCE/'Ten Distinct Soccer Trophy Designs.png', SOURCE/'Ten Iconic Soccer Trophy Showcase.png', SOURCE/'Ten Unique Football Trophies in Gold and Blue.png']
    for page in collages:
        if not page.exists(): continue
        im=Image.open(page).convert('RGB')
        w,h=im.size
        for row in range(2):
            for col in range(5):
                # Trim grid borders and preserve one isolated design per cell.
                box=(round(col*w/5+3),round(row*h/2+3),round((col+1)*w/5-3),round((row+1)*h/2-3))
                candidates.append((f'{page.stem}-{row+1}-{col+1}',im.crop(box),page.name))
    if len(candidates)<50: raise SystemExit(f'Need at least 50 candidates, found {len(candidates)}')
    feats=[features(im) for _,im,_ in candidates]
    # Farthest point sampling: seed the most central-looking option only through
    # deterministic random choice, then maximize minimum distance each round.
    rng=random.Random(SEED)
    chosen=[rng.randrange(len(candidates))]
    remaining=set(range(len(candidates)))-set(chosen)
    while len(chosen)<50:
        next_i=max(remaining,key=lambda i:(min(distance(feats[i],feats[j]) for j in chosen),-i))
        chosen.append(next_i); remaining.remove(next_i)
    selected=[candidates[i] for i in chosen]
    # Shuffle the diverse pool across league/tier names, independent of source order.
    rng.shuffle(selected)
    rows=[]
    for (league,divisions), (name,im,source) in zip(((l,d) for l,ds in LEAGUES for d in ds),selected):
        folder,filename=slug(league),slug(divisions)+'.png'
        # Use a square canvas with a neutral backing to retain artwork as supplied.
        image=ImageOps.contain(im.convert('RGB'),(900,900),Image.Resampling.LANCZOS)
        canvas=Image.new('RGB',(900,900),(238,240,244))
        canvas.paste(image,((900-image.width)//2,(900-image.height)//2))
        draw_plaque(canvas,league,divisions)
        path=OUT/folder/filename; path.parent.mkdir(parents=True,exist_ok=True)
        canvas.save(path,optimize=True)
        rows.append({'league_name':league,'division_name':divisions,'league_slug':folder,'division_slug':slug(divisions),'trophy_slug':f'{folder}/{slug(divisions)}','source_asset':source,'candidate':name,'base_image_path':path.relative_to(ROOT).as_posix(),'storage_path':f'{folder}/{slug(divisions)}.png'})
    # Preserve the clearly recognizable hand and boot as dedicated individual awards.
    special_sources = {
        'golden-glove': (SOURCE/'Ten Unique Football Trophies in Gold and Blue.png', 0, 4),
        'golden-boot': (SOURCE/'Ten Iconic Soccer Trophy Showcase.png', 0, 3),
    }
    special=[]
    for award,(page,row,col) in special_sources.items():
        source=Image.open(page).convert('RGB'); w,h=source.size
        crop=source.crop((round(col*w/5+3),round(row*h/2+3),round((col+1)*w/5-3),round((row+1)*h/2-3)))
        image=ImageOps.contain(crop,(900,900),Image.Resampling.LANCZOS)
        canvas=Image.new('RGB',(900,900),(238,240,244)); canvas.paste(image,((900-image.width)//2,(900-image.height)//2))
        draw_plaque(canvas,'GOLDEN GLOVE' if award=='golden-glove' else 'GOLDEN BOOT','CLEAN SHEET AWARD' if award=='golden-glove' else 'TOP GOAL SCORER')
        path=OUT/'special-awards'/f'{award}.png'; path.parent.mkdir(parents=True,exist_ok=True); canvas.save(path,optimize=True)
        special.append({'award_type':award,'source_asset':page.name,'source_crop':f'row-{row+1}-column-{col+1}','base_image_path':path.relative_to(ROOT).as_posix(),'storage_path':f'special-awards/{award}.png'})
    (OUT/'manifest.json').write_text(json.dumps({'seed':SEED,'selection':'farthest-point max-min over perceptual hash, RGB palette, 3x3 color composition, and 8x8 edge silhouette descriptors','tiers':rows,'special_awards':special},indent=2),encoding='utf-8')
    print(f'Exported {len(rows)} tier assets and {len(special)} individual award assets to {OUT}')

if __name__=='__main__': main()
