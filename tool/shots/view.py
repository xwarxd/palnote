import glob, os, sys
from PIL import Image
os.makedirs('tool/shots/view', exist_ok=True)
for f in glob.glob('tool/shots/out/*.png'):
    im = Image.open(f); im.thumbnail((392, 850)); im.save('tool/shots/view/' + os.path.basename(f))
