"""Rebuild the tiny monochrome glyphs with librsvg and ImageMagick."""
from pathlib import Path
import subprocess

glyphs = {
    'resim': '<path d="M3 10a9 9 0 1 1 1 7M3 4v6h6" stroke-width="2.6"/>',
    'eco': '<path d="M5 19C-2 7 11 6 21 3C21 14 18 23 5 19ZM3 22L15 10"/>',
    'balanced': '<path d="M3 18a10 10 0 1 1 18 0M12 15l5-6M4 10l2 1M12 5v2"/><circle cx="12" cy="15" r="1.6" fill="white"/>',
    'fast': '<path d="M14 2L4 14h7l-1 8 10-13h-7Z" fill="white" stroke-width="1.4"/>',
    'monitor': '<path d="M2 12h5l3-9 4 18 3-9h5" stroke-width="2.5"/>',
    'save': '<path d="M4 3h12l5 5v12a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1ZM8 3v6h7V3M7 21v-7h10v7"/>',
    'down': '<path d="M5 9l7 7 7-7" stroke-width="2.6"/>',
    'run': '<path fill="currentColor" stroke="none" d="M5 3Q5 1 7 2L22 11Q23 12 22 13L7 22Q5 23 5 21Z"/>',
    'bag': '<rect x="3" y="7" width="18" height="14" rx="3"/><path d="M8 7V5a4 4 0 0 1 8 0v2M3 11q9 5 18 0M12 13v3"/>',
    'compare': '<path d="M2 7h19l-5-5M22 17H3l5 5"/>',
    'close': '<path d="M5 5l14 14M5 19L19 5"/>',
    'minus': '<path d="M4 12h16"/>',
    'plus': '<path d="M4 12h16M12 4v16"/>',
    'buffs': '<path d="M3 11L12 3L21 11M3 20L12 12L21 20" stroke-width="2.8"/>',
    'potion': '<path d="M8 2h8M9 2v5a7.6 7.6 0 1 0 6 0V2M5 13q3-2 7 0t7 0"/><circle cx="10" cy="17" r="1.3" stroke="none" fill="white"/>',
    'flask': '<path d="M8 2h8M9 2v7L3 19q-1 2 2 2h14q3 0 2-2L15 9V2M7 13h10"/>',
    'skull': '<path d="M7 21v-4a5 5 0 0 1-4-5v-1a9 9 0 0 1 18 0v1a5 5 0 0 1-4 5v4ZM12 18v3"/><path fill="white" stroke="none" d="M6 10l5 1q0 4-4 3-2-1-1-4M18 10l-5 1q0 4 4 3 2-1 1-4"/>',
    'damage': '<path d="M4 20V12M12 20V4M20 20V9" stroke-width="4"/>',
    'stop': '<rect x="5" y="5" width="14" height="14" rx="2" fill="white" stroke="none"/>',
    'check': '<path d="M3 12l6 6L21 5" stroke-width="3"/>',
}
out = Path('Media')
out.mkdir(exist_ok=True)
for name, path in glyphs.items():
    svg = ('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 24 24" '
           'stroke="white" color="white" fill="none" stroke-width="2.2" stroke-linecap="round" '
           'stroke-linejoin="round">'+path+'</svg>')
    png = subprocess.check_output(['rsvg-convert'], input=svg.encode())
    subprocess.run(['magick','png:-','-depth','8','-type','TrueColorAlpha','-flip','-orient','BottomLeft',
                    '-compress','none',str(out/(name+'.tga'))],input=png,check=True)

# WoW reads the uncompressed 32-bit TGA bottom-up. Keep the mascot in full color.
subprocess.run(['magick','assets/ezsim-owl-side.png','-resize','128x128',
                '-depth','8','-type','TrueColorAlpha','-flip','-orient','BottomLeft',
                '-compress','none',str(out/'mark.tga')],check=True)
