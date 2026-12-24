#!/usr/bin/env python3
"""Draws the Espresso logo: Espresso.icon, the two menu bar marks and the overall picture (macOS, Icon Composer).

    python3 src/make_logo.py            # about two minutes; needs numpy, scipy, Pillow
    python3 src/make_logo.py --menu     # only the menu bar marks

crema.py computes the crema (kind and seed), cup.py the cup, its light and the camera (DRAFTS['d'] is this logo;
'e' and 'f' are the two drafts that were not chosen). PLATE below holds the colours behind the cup.
"""
import json, os, subprocess, sys
OUT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PLATE = {'light': ('#F0824A', '#B23C16'), 'dark': ('#3A2720', '#110B09')}
ICTOOL = '/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool'

CUP_FULL = 'M1.6 9.6Q1.6 8.6 2.6 8.6H11.6Q12.6 8.6 12.6 9.6V11.41C12.6 14.68 10.73 16.4 8.64 16.4H5.56C3.47 16.4 1.6 14.68 1.6 11.41Z'
CUP_EMPTY = 'M2.3 9.8Q2.3 9.3 2.8 9.3H11.4Q11.9 9.3 11.9 9.8V11.6C11.9 14.29 10.27 15.7 8.44 15.7H5.76C3.93 15.7 2.3 14.29 2.3 11.6Z'
HANDLE = 'M12.4 10.2H13.6A2.1 2.1 0 0 1 13.6 14.4H12'
STEAM = 'M{0} 6.6C{1:.1f} 5.5 {2:.1f} 4.4 {0} 3.3C{3:.1f} 2.8 {3:.1f} 2.2 {4:.1f} 1.6'

def menu(active):
    line = '<path fill="none" stroke="#000" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round" d="{}"/>'.format
    body = f'<path fill="#000" d="{CUP_FULL}"/>' + ''.join(line(STEAM.format(x, x - 1.1, x + 1.1, x - .5, x - .1)) for x in (5.1, 9.1)) if active else line(CUP_EMPTY)
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 18 18" width="18" height="18">{body}{line(HANDLE)}</svg>\n'

def colour(value): return 'extended-srgb:' + ','.join(f'{int(value[i:i + 2], 16) / 255:.5f}' for i in (1, 3, 5)) + ',1.00000'
def gradient(pair): return {'linear-gradient': [colour(value) for value in pair]}
def group(name):
    return {'layers': [{'hidden': False, 'glass': False, 'image-name': name + '.png', 'name': name, 'position': {'scale': 1, 'translation-in-points': [0, 0]}}],
            'shadow': {'kind': 'none', 'opacity': .5}, 'translucency': {'enabled': False, 'value': .5}, 'specular': False}

def icon():
    import numpy as np
    from PIL import Image
    from scipy.ndimage import gaussian_filter, shift
    import cup
    assets = f'{OUT}/Espresso.icon/Assets'; os.makedirs(assets, exist_ok=True)
    draft = dict(cup.DRAFTS['d']); fit = draft.pop('fit')
    cup.save(cup.render('d', draft.pop('kind'), draft.pop('seed'), cup.Cup(*draft.pop('cup')), size=2000, **draft), f'{assets}/cup.png', fit=fit)
    alpha = np.asarray(Image.open(f'{assets}/cup.png'))[..., 3] / 255.   # the cup's own soft shadow, a layer below it
    soft = .42 * gaussian_filter(shift(alpha, (34, 14), order=1), 30) + .30 * gaussian_filter(shift(alpha, (12, 5), order=1), 9)
    shadow = np.zeros((1024, 1024, 4), 'uint8'); shadow[..., :3] = (28, 10, 4); shadow[..., 3] = np.clip(soft * 255, 0, 255)
    Image.fromarray(shadow, 'RGBA').save(f'{assets}/shadow.png', optimize=True)
    fill = [{'value': gradient(PLATE['light'])}, {'appearance': 'dark', 'value': gradient(PLATE['dark'])}]
    json.dump({'fill-specializations': fill, 'groups': [group('cup'), group('shadow')], 'supported-platforms': {'squares': ['macOS']}}, open(f'{OUT}/Espresso.icon/icon.json', 'w'), indent=2)
    for rendition, name in (('Default', 'espresso-1024.png'), ('Dark', 'espresso-dark-1024.png')):
        subprocess.run([ICTOOL, f'{OUT}/Espresso.icon', '--export-image', '--output-file', f'{OUT}/{name}', '--platform', 'macOS', '--rendition', rendition, '--width', '1024', '--height', '1024', '--scale', '1'], check=True, stdout=subprocess.DEVNULL)

if __name__ == '__main__':
    for state in (True, False): open(f'{OUT}/menu-{"active" if state else "inactive"}.svg', 'w').write(menu(state))
    if '--menu' not in sys.argv: icon()
