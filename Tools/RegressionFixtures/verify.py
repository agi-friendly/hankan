# coding: utf-8
"""Validate an extracted bundle or a ZIP. No app, OCR, translation or network calls."""
import json,sys,hashlib,struct,zlib,zipfile,tempfile,math
from pathlib import Path,PurePosixPath

def check_exif(payload, width, height):
 # CoreGraphics emits only color space and pixel dimensions. Reject other metadata.
 assert len(payload)==68 and payload[:2] in (b'II', b'MM')
 order='<' if payload[:2]==b'II' else '>'
 def u16(offset):return struct.unpack_from(order+'H',payload,offset)[0]
 def u32(offset):return struct.unpack_from(order+'I',payload,offset)[0]
 assert u16(2)==42 and u32(4)==8 and u16(8)==1
 assert (u16(10),u16(12),u32(14),u32(18),u32(22))==(0x8769,4,1,26,0)
 assert u16(26)==3
 values={}
 for i in range(3):
  offset=28+i*12;tag=u16(offset);kind=u16(offset+2)
  assert u32(offset+4)==1 and tag not in values
  assert (tag,kind) in ((0xa001,3),(0xa002,4),(0xa003,4))
  values[tag]=u16(offset+8) if kind==3 else u32(offset+8)
 assert values=={0xa001:1,0xa002:width,0xa003:height} and u32(64)==0

def png_info(path):
 data=path.read_bytes();assert data[:8]==b'\x89PNG\r\n\x1a\n'
 p=8;compressed=[];end=False
 while p<len(data):
  n=struct.unpack('>I',data[p:p+4])[0];kind=data[p+4:p+8];payload=data[p+8:p+8+n]
  assert len(payload)==n
  crc=struct.unpack('>I',data[p+8+n:p+12+n])[0]
  assert zlib.crc32(kind+payload)&0xffffffff==crc,(path,'CRC')
  if kind==b'IHDR': w,h,depth,color,comp,fil,interlace=struct.unpack('>IIBBBBB',payload)
  assert kind in (b'IHDR',b'IDAT',b'IEND',b'sRGB',b'eXIf'),('unexpected PNG metadata',kind)
  if kind==b'eXIf':check_exif(payload,w,h)
  if kind==b'IDAT':compressed.append(payload)
  p+=12+n
  if kind==b'IEND':end=True;break
 assert end and p==len(data)
 assert depth==8 and color in (2,6) and interlace==0 and comp==fil==0
 channels={2:3,6:4}[color];stride=w*channels
 raw=zlib.decompress(b''.join(compressed));assert len(raw)==h*(stride+1)
 assert all(raw[y*(stride+1)]<=4 for y in range(h))
 return w,h,len(data)

def validate(root):
 files={str(p.relative_to(root)):p for p in root.rglob('*') if p.is_file()}
 parsed={name:json.loads(p.read_text(encoding='utf-8')) for name,p in files.items() if name.endswith('.json')}
 def refs(obj):
  if isinstance(obj,dict):
   for v in obj.values():refs(v)
  elif isinstance(obj,list):
   for v in obj:refs(v)
  elif isinstance(obj,str) and obj.endswith(('.png','.json','.csv','.md')) and ' ' not in obj and '\n' not in obj:
   assert obj in files,('missing reference',obj)
 for obj in parsed.values():refs(obj)
 m=parsed['manifest.json'];assert m['baseline_commit']=='a3db417e1ed70d212fb5e31f44c12909f182a315'
 pngs=[n for n in files if n.endswith('.png')]
 assert len(pngs)==m['image_count']==17
 assert set(pngs)=={c['image'] for c in m['cases']}
 total_blocks=0;total_lines=0
 def check_box(box,w,h):
  assert len(box)==4 and all(math.isfinite(v) for v in box)
  x,y,bw,bh=box;assert x>=0 and y>=0 and bw>0 and bh>0
  assert x+bw<=w+1e-6 and y+bh<=h+1e-6,(box,w,h)
 for entry in m['cases']:
  c=parsed[entry['expectation']];assert c['image']==entry['image'] and c['id']==entry['id']
  w,h,n=png_info(files[c['image']]);assert (w,h)==(c['width'],c['height'])
  assert n==entry['png_bytes']
  assert hashlib.sha256(files[c['image']].read_bytes()).hexdigest()==entry['png_sha256']
  ids=[b['id'] for b in c['blocks']];assert len(ids)==len(set(ids)) and set(ids)==set(c['reading_order']) and len(ids)==len(c['reading_order'])
  assert c['source_text']=='\n\n'.join(b['source_text'] for b in c['blocks'])
  for b in c['blocks']:
   assert b['source_text']=='\n'.join(b['lines'])
   assert len(b['lines'])==len(b['line_boxes_px'])==len(b['ink_boxes_px'])
   check_box(b['bounds_px'],w,h)
   for box in b['line_boxes_px']+b['ink_boxes_px']:check_box(box,w,h)
   x,y,bw,bh=b['bounds_px']
   for lx,ly,lw,lh in b['line_boxes_px']:
    assert x-1e-6<=lx and y-1e-6<=ly and lx+lw<=x+bw+1e-6 and ly+lh<=y+bh+1e-6
   assert b['copy_required'] and b['actual_font_runs']
   assert all(run['missing_glyphs']==0 and run['glyph_count']>0 for run in b['actual_font_runs'])
   total_lines+=len(b['lines'])
  total_blocks+=len(ids)
 speed=parsed['expectations/16_speed_12.json']
 assert len(speed['blocks'])==12 and sum(len(b['lines']) for b in speed['blocks'])==24
 assert [b['id'] for b in speed['blocks']]==[f'p{i:02}' for i in range(1,13)]
 assert all(b['source_language']=='en' and b['expected_action']=='translate' for b in speed['blocks'])
 assert all(f'Test item {i:02}:' in b['source_text'] for i,b in enumerate(speed['blocks'],1))
 fixed=parsed['fixed_render_inputs.json'];overflow=parsed[fixed['expectation']]
 assert fixed['image']==overflow['image'] and fixed['image_size_px']==[overflow['width'],overflow['height']]
 assert fixed['translations'][0]['paragraph']['bounds']==overflow['blocks'][0]['bounds_px']
 assert fixed['translations'][0]['paragraph']['lineBounds']==overflow['blocks'][0]['line_boxes_px']
 assert fixed['translations'][0]['text']==fixed['detail_full_text']
 assert hashlib.sha256(fixed['detail_full_text'].encode()).hexdigest()==fixed['detail_full_text_sha256']
 assert fixed['detail_full_text'].endswith('OVERFLOW-END-927') and len(fixed['detail_full_text'])>400
 assert parsed['performance_protocol.json']['exact_paragraph_count']==12
 assert all(c['app_execution']=='not_run' for c in [parsed[e['expectation']] for e in m['cases']])
 return dict(status='passed',files=len(files),json_files=len(parsed),png_images=len(pngs),blocks=total_blocks,rendered_lines=total_lines,speed_paragraphs=12,speed_lines=24,checks=['UTF-8 JSON parse','all PNG/JSON/CSV/README references','PNG chunk CRC and IDAT decompression','PNG metadata allowlist: color space and dimensions only','PNG dimensions and sizes','PNG SHA-256','finite in-bounds block/line/ink coordinates','line box containment','reading order IDs','zero missing glyph reports','12 English paragraphs / 24 lines','fixed overflow text and coordinates'],app_test='not_run',speed_measurement='not_run')

if __name__=='__main__':
 source=Path(sys.argv[1]).resolve()
 if source.suffix=='.zip':
  out=Path(tempfile.mkdtemp(prefix='hankan-verified-',dir=source.parent))
  with zipfile.ZipFile(source) as archive:
   assert archive.testzip() is None
   for name in archive.namelist():
    p=PurePosixPath(name);assert not p.is_absolute() and '..' not in p.parts
   archive.extractall(out)
  report=validate(out)
  report.update(zip_path=str(source),zip_bytes=source.stat().st_size,zip_sha256=hashlib.sha256(source.read_bytes()).hexdigest(),extracted_to=str(out),zip_roundtrip='passed')
  (source.parent/'archive-validation.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
 else:report=validate(source)
 print(json.dumps(report,ensure_ascii=False,indent=2))
