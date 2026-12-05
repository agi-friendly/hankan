import json
from pathlib import Path
from output_root import output_root
ROOT=output_root()
def save(p,obj): (ROOT/p).write_text(json.dumps(obj,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
cases=[]
def b(id,text,lang='en',x=40,y=40,size=24,action='translate',meaning=(),font=None):
 return dict(id=id,lines=text.split('\n'),source_language=lang,x=x,y=y,font_size_px=size,line_spacing_px=10,font=font or {'ko':'AppleSDGothicNeo-Regular','ja':'HiraginoSans-W3','zh-Hans':'PingFangSC-Regular','zh-Hant':'PingFangTC-Regular'}.get(lang,'Helvetica'),expected_action=action,meaning_checks=list(meaning),copy_required=True)
def case(id,blocks,w=1100,h=500,target='ko',tags=(),background='#FFFFFF'):
 c=dict(id=id,image=f'images/{id}.png',expectation=f'expectations/{id}.json',width=w,height=h,default_target_language=target,background=background,foreground='#F1F3F5' if background!='#FFFFFF' else '#14202B',tags=list(tags),blocks=blocks,reading_order=[v['id'] for v in blocks],app_execution='not_run')
 cases.append(c)
case('01_ko',[b('ko1','Hankan 시험판 2.4는 파일을 삭제하지 않습니다.\n처리 시간은 250 ms이며 용량은 16 GB입니다.','ko',meaning=['파일을 삭제하지 않는다는 부정 유지','2.4, 250 ms, 16 GB, Hankan 유지'])],target='en',tags=['monolingual','same_language_control'])
case('02_en',[b('en1','Hankan 2.4 does not delete your files.\nThe delay is 250 ms, not 250 seconds.',meaning=['파일을 삭제하지 않음','250 밀리초이며 250초가 아님','Hankan 2.4 유지'])],tags=['monolingual','negation'])
case('03_zh_hans',[b('zh1','Hankan 2.4 不会删除文件。\n下载大小为 16 GB，而不是 16 MB。','zh-Hans',meaning=['파일을 삭제하지 않음','16 GB이며 16 MB가 아님'])],tags=['monolingual','simplified_chinese'])
case('04_zh_hant',[b('zt1','Hankan 2.4 不會刪除檔案。\n下載大小為 16 GB，而不是 16 MB。','zh-Hant',meaning=['파일을 삭제하지 않음','16 GB이며 16 MB가 아님'])],tags=['monolingual','traditional_chinese'])
case('05_ja',[b('ja1','Hankan 2.4 はファイルを削除しません。\n遅延は 250 ms で、250 秒ではありません。','ja',meaning=['삭제하지 않음','250 ms이며 250초가 아님'])],tags=['monolingual'])
case('06_mixed',[b('mix_en','The backup is optional. Do not upload the image.',y=35,meaning=['백업은 선택 사항','이미지 업로드 금지']),b('mix_ko','한국어 원문은 번역하지 않고 복사에 남깁니다.','ko',y=105,action='preserve_same_language'),b('mix_zh','图片只在本机处理，不会上传。','zh-Hans',y=175,meaning=['기기 내 처리','업로드하지 않음']),b('mix_ja','画像は端末内で処理され、送信されません。','ja',y=245,meaning=['기기 내 처리','전송하지 않음']),b('mix_sentence','新機能 Hankan 2.4 は 16 GB でも動作します。','ja',y=315,meaning=['Hankan 2.4가 16 GB에서도 동작','라틴 문자가 섞였다고 본문 전체를 제외하면 회귀 후보'])],h=430,tags=['mixed_languages','mixed_script_sentence'])
case('07_x_style',[b('handle_a','@synthetic_alpha',y=35,size=18,action='preserve_identifier'),b('post_a','The preview is not a backup. Keep the original file.',y=75,meaning=['미리보기는 백업이 아님','원본 유지']),b('handle_b','@synthetic_beta',y=160,size=18,action='preserve_identifier'),b('post_b','Read https://example.com/guide before upgrading.\nVersion 2.4 does not require an account.',y=200,meaning=['업그레이드 전 안내 읽기','2.4는 계정 불필요','링크 포함 문장도 번역 대상']),b('handle_c','@synthetic_gamma',y=320,size=18,action='preserve_identifier'),b('post_c','다운로드를 거절해도 원문을 복사할 수 있습니다.','ko',y=360,action='preserve_same_language')],h=460,tags=['x_style','neighbor_metadata'])
case('08_technical_code',[b('tech','Do not retry after HTTP 401. Retry at most 3 times after HTTP 503.',y=35,size=23,meaning=['401 이후 재시도 금지','503 이후 최대 3회']),b('code','let timeoutMs = 250;\nif (status === 401) return false;\nconst endpoint = "https://example.com/v2";',y=110,size=22,action='preserve_code',font='Menlo-Regular'),b('tech2','The API accepts UTF-8 text and does not write logs.',y=255,meaning=['UTF-8 텍스트 허용','로그 기록하지 않음'])],tags=['technical','code','version_units'])
case('09_identifiers_only',[b('handle','@synthetic_user',y=40,action='preserve_identifier'),b('email','qa@example.com',y=110,action='preserve_identifier'),b('url','https://example.com/v2?q=Hankan%202.4',y=180,action='preserve_identifier'),b('name','NebulaWidget',y=250,action='preserve_uncertain_name'),b('number','2.4 / 250 ms / 16 GB',y=320,action='preserve_identifier')],tags=['standalone_identifiers','copy_all'])
case('10_inline_links',[b('link','Do not open https://example.com/delete during the test.',y=40,meaning=['시험 중 해당 링크 열지 말라는 부정 유지','URL은 정확히 보존','문장 전체 제외는 회귀 후보']),b('mail','Send the report to qa@example.com, but do not attach images.',y=140,meaning=['합성 주소에 보고서 전송','이미지 첨부 금지','이메일 때문에 본문 제외 금지']),b('mention','Ask @synthetic_user to keep Hankan 2.4 unchanged.',y=240,meaning=['사용자에게 Hankan 2.4 유지 요청','멘션 보존','멘션 때문에 본문 제외 금지'])],tags=['inline_identifiers','regression_candidate'])
case('11_small_text',[b('small_en','Do not delete version 2.4. The limit is 16 GB.',y=30,size=12,meaning=['부정·버전·단위 유지']),b('small_ko','원문은 250 ms 후에도 삭제하지 않습니다.','ko',y=90,size=12,action='preserve_same_language'),b('small_zh','不要删除文件，容量为 16 GB。','zh-Hans',y=150,size=12,meaning=['파일 삭제 금지','16 GB']),b('small_ja','ファイルを削除しないでください。','ja',y=210,size=12,meaning=['파일 삭제 금지'])],w=640,h=280,tags=['small_type','native_pixels'])
case('12_columns',[b('left1','First, keep the source file.\nDo not erase the backup.',x=35,y=40,size=21,meaning=['원본 유지','백업 삭제 금지']),b('left2','Second, wait for 250 ms.\nThen copy the result.',x=35,y=190,size=21,meaning=['250 ms 대기 후 복사']),b('right1','First, read the release notes.\nVersion 2.4 is optional.',x=580,y=40,size=21,meaning=['릴리스 정보 먼저 읽기','2.4는 선택 사항']),b('right2','Second, verify the checksum.\nDo not upload private images.',x=580,y=190,size=21,meaning=['체크섬 확인','개인 이미지 업로드 금지'])],h=350,tags=['two_columns','column_major_reading'])
case('13_dark',[b('dark_en','Dark mode does not change the original text.',y=40,meaning=['다크 모드가 원문을 바꾸지 않음']),b('dark_ja','残り時間は 12 秒です。削除しません。','ja',y=125,meaning=['12초','삭제하지 않음']),b('dark_zh','版本 2.4 不需要登录。','zh-Hans',y=210,meaning=['2.4 로그인 불필요']),b('dark_ko','원문 복사는 계속 사용할 수 있습니다.','ko',y=295,action='preserve_same_language')],h=390,background='#17202A',tags=['dark_mode'])
case('14_narrow',[b('narrow','Do not delete\nthe original file.\nWait for 250 ms.',x=14,y=22,size=21,meaning=['원본 파일 삭제 금지','250 ms 대기']),b('neighbor','Keep version 2.4.',x=14,y=170,size=20,meaning=['2.4 유지'])],w=240,h=250,tags=['narrow_selection','wrapped_paragraph'])
case('15_overflow',[b('overflow','Keep the file.',x=30,y=35,size=20,meaning=['파일 유지']),b('neighbor','This neighbor must stay visible.',x=30,y=100,size=20,meaning=['이웃 문단을 가리면 실패'])],w=620,h=180,tags=['fixed_render_input','overflow'])
speed=[]
for i in range(12):
 speed.append(b(f'p{i+1:02}',f'Test item {i+1:02}: keep the original file unchanged.\nWait for 250 ms before copying the result.',x=36,y=30+i*91,size=21,meaning=[f'항목 {i+1:02} 유지','원본 변경 금지','250 ms 후 복사']))
case('16_speed_12',speed,w=880,h=1140,tags=['speed','exactly_12_english_paragraphs'])
case('17_pair_probe',[b('probe','Nid yw Hankan 2.4 yn dileu ffeiliau.',lang='cy',y=40,meaning=['Hankan 2.4는 파일을 삭제하지 않음'])],w=850,h=180,tags=['runtime_language_support_probe'])
for c in cases:
 for block in c['blocks']:
  block['source_text']='\n'.join(block['lines'])
  block['target_behavior_if_same_language']='preserve_and_copy'
  block['if_language_pair_unsupported']='exclude_translation_score; show_unsupported; retain_all_recognized_source_for_copy'
 c['source_text']='\n\n'.join(v['source_text'] for v in c['blocks'])
 c['controls']={'same_language_target':'rerun monolingual images with target equal to source; preserve all', 'download_declined':'copy available; no repeated prompt loop', 'engine_failure':'copy available; local AI failure retains Apple result'}
 save(c['expectation'],c)
save('manifest.json',dict(schema_version=1,baseline_commit='a3db417e1ed70d212fb5e31f44c12909f182a315',baseline_url='https://github.com/agi-friendly/hankan/commit/a3db417e1ed70d212fb5e31f44c12909f182a315',coordinate_system='image pixels, origin top-left; x right, y down; no point/Retina assumption',ui_localization_scope=['en','ko','zh (script undecided)','ja'],translation_support='Query each engine per language pair at runtime; UI languages are not the supported-language list.',image_count=len(cases),cases=[{'id':c['id'],'image':c['image'],'expectation':c['expectation']} for c in cases],app_execution='not_run',performance_measurement='not_run'))
save('tools/render_spec.json',cases)
