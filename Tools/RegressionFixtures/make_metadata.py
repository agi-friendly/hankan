# coding: utf-8
from pathlib import Path
import json,hashlib
from output_root import output_root
r=output_root()
def read(p): return json.loads((r/p).read_text(encoding='utf-8'))
def save(p,data): (r/p).write_text(json.dumps(data,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
c=read('expectations/15_overflow.json');p=c['blocks'][0]
long=(' '+read('expectations/01_ko.json')['source_text'].replace('\n',' '))*8+' OVERFLOW-END-927'
long=long.strip()
save('fixed_render_inputs.json',{'schema_version':1,'image':c['image'],'expectation':c['expectation'],'purpose':'Deterministic long Korean renderer input, NOT a reference translation. General app cannot import this JSON.', 'source_language':'en','target_language':'ko','image_size_px':[c['width'],c['height']], 'variants':[{'id':'scale_1','displayScale':1},{'id':'scale_2','displayScale':2}], 'translations':[{'paragraph':{'id':0,'fixture_block_id':'overflow','source':p['source_text'],'sourceLanguage':'en','bounds':p['bounds_px'],'lineBounds':p['line_boxes_px']},'text':long}], 'must_keep_visible':['neighbor'],'expected_overflow_ids':[0], 'detail_full_text':long,'detail_full_text_sha256':hashlib.sha256(long.encode()).hexdigest(),'checks':['Full text available in details and copy, including OVERFLOW-END-927','Neighbor ink must remain unobscured','If even overflow hint cannot fit, preserve source and provide another full-text access route'],'execution':'not_run'})
m=read('manifest.json');m['protocol_files']=['scoring.json','evaluation_template.json','performance_protocol.json','fixed_render_inputs.json','performance_comparison.csv','README.md']
for item in m['cases']:
 p=r/item['image'];item['png_bytes']=p.stat().st_size;item['png_sha256']=hashlib.sha256(p.read_bytes()).hexdigest()
save('manifest.json',m)
m=read('manifest.json');m['license']='MIT';m['synthetic']=True;save('manifest.json',m)
