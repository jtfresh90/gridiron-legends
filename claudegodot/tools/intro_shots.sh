cd /tmp/godotgame; G=$(ls /tmp/godotbin/Godot*arm64); rm -rf /tmp/h83/gi; mkdir -p /tmp/h83/gi
timeout 590 xvfb-run -a -s "-screen 0 1280x590x24" $G --rendering-driver opengl3 --fixed-fps 30 --path . -- --intro=/tmp/h83/gi 2>&1 | grep -A3 "SCRIPT\|Parse Error" | head -20; ls /tmp/h83/gi | tr '\n' ' '
cat > /tmp/h83/sheet.py <<'P'
import glob
from PIL import Image,ImageDraw
fs=sorted(glob.glob('/tmp/h83/gi/*.png'));order=['open','warm','out_away','out_home','toss','kick','zz']
fs.sort(key=lambda f:(next(i for i,o in enumerate(order) if '/i_'+o in f), int(f.rsplit('_',1)[1][:-4]) if f.rsplit('_',1)[1][:-4].isdigit() else 0))
W,H=640,295
for n in range(0,len(fs),8):
  part=fs[n:n+8];s=Image.new('RGB',(W*2,H*((len(part)+1)//2)))
  for i,f in enumerate(part):
    im=Image.open(f).convert('RGB').resize((W,H));ImageDraw.Draw(im).text((8,130),f.split('/')[-1],fill=(0,255,255));s.paste(im,((i%2)*W,(i//2)*H))
  s.save('/tmp/h83/intro%d.png'%(n//8))
P
python3 /tmp/h83/sheet.py; ls /tmp/h83/intro*.png
