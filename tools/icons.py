"""Rebuild the tiny monochrome glyphs with librsvg and ImageMagick."""
from pathlib import Path
import subprocess

glyphs = {
    'mark': '<path fill="currentColor" stroke="none" d="M1 3h7v3H4v7l8 6 8-6V6h-4V3h7v12L12 23 1 15zM12 0l2 7 5 2-5 2-2 6-2-6-5-2 5-2z"/>',
    'run': '<path fill="currentColor" stroke="none" d="M5 3Q5 1 7 2L22 11Q23 12 22 13L7 22Q5 23 5 21Z"/>',
    'bag': '<rect x="3" y="7" width="18" height="14" rx="3"/><path d="M8 7V5a4 4 0 0 1 8 0v2M3 11q9 5 18 0M12 13v3"/>',
    'compare': '<path d="M2 7h19l-5-5M22 17H3l5 5"/>',
    'close': '<path d="M5 5l14 14M5 19L19 5"/>',
    'minus': '<path d="M4 12h16"/>',
    'plus': '<path d="M4 12h16M12 4v16"/>',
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
