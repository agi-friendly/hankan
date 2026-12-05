import json,csv
from pathlib import Path
from output_root import output_root
R=output_root()
def read(p): return json.loads((R/p).read_text())
def save(p,obj): (R/p).write_text(json.dumps(obj,ensure_ascii=False,indent=2)+'\n')
save('scoring.json',{
 'schema_version':1,'status':'proposed_acceptance_criteria_not_measured','not_an_oracle':'현재 구현·옛 필터·특정 엔진 출력은 정답이 아니다. 원본 합성 콘텐츠와 의미를 기준으로 평가한다.',
 'categories':{
  'ocr_source':{'metric':'Unicode NFC 및 CRLF→LF 정규화 후 CER/문자 재현율. 줄바꿈·공백 정규화 점수는 별도 보고.', 'standard_gate':'일반 크기 CER ≤1%, 각 블록 문자 재현율 ≥98%. 부정·숫자·단위·버전·식별자 중요 토큰은 100%.', 'small_type_gate':'12px 스트레스 사례는 CER ≤5%, 재현율 ≥95%; 중요 토큰 손실은 별도 실패. 일반 크기 점수와 합산하지 않는다.', 'copy_gate':'인식된 모든 비어 있지 않은 원문은 번역 제외 여부와 무관하게 복사에 포함. 원문 인식 실패와 복사 파이프라인 누락을 분리.', 'exact_checks':'이메일·URL·@handle·코드의 기호/대소문자/숫자는 정확 비교. 번역문에는 이 규칙을 일반화하지 않는다.'},
  'reading_order':{'gate':'reading_order의 선후관계 100%, 각 블록 내부 line 순서 100%; 다단은 왼쪽 열 위→아래, 다음 오른쪽 열. 공백만 다르면 별도 형식 차이로 보고.', 'mapping':'OCR 박스 분할·합침은 허용. 텍스트 대응을 먼저 정한 뒤 블록별 OCR 박스 union과 순서를 평가.'},
  'geometry':{'coordinates':'PNG 픽셀, 좌상단 원점. actual image dimensions와 scale로 변환, macOS point와 혼용 금지.', 'ground_truth':'bounds_px는 타이포그래피 상자, ink_boxes_px는 실제 글리프 잉크. OCR의 느슨한 박스와 잉크를 동일한 것으로 가정하지 않는다.', 'gate':'텍스트 대응 후 블록 잉크 union 대비 OCR union IoU ≥0.70; 중심 오차 ≤max(3px, font_size_px*0.25). 회전 없음. 단일 줄·12px 사례는 경계 오차와 포함률도 함께 보고.', 'critical':'다른 블록과 잘못 매칭되면 실패. 좌표 평가에서 이미지 크기 초과·음수 크기 허용 안 함.'},
  'eligibility':{'gate':'expected_action=translate인 지원 언어쌍 문장은 100% 대상. same-language, standalone identifiers, code, uncertain single product name은 유지.', 'inline_links':'문장 안 링크·이메일·멘션 때문에 본문 전체가 빠지면 회귀 후보. 본문 번역과 식별자 보존을 함께 평가.', 'mixed':'서로 다른 언어를 한 언어로 강제하지 않는다. 혼합 문장도 의미 있는 본문이면 처리 또는 명시적 불확실 안내. 자동 제외를 정답으로 고정하지 않는다.'},
  'translation_meaning':{'comparison':'문자열 완전 일치 금지. Apple/Gemma 각각 의미 체크리스트로 평가하고 허용되는 의역을 인정한다.', 'scale':{'2':'의미와 모든 중요 제약 보존','1':'의미는 대체로 유지하나 비핵심 뉘앙스 손실','0':'부정 반전, 숫자/단위/버전/고유명사 훼손, 환각, 핵심 누락'}, 'gate':'각 meaning_check 충족, 중요 오류 0개; 블록 평균 ≥1.8/2. 판정자는 이유와 해당 구간을 기록.', 'unsupported':'실제 엔진 언어쌍 조회에서 미지원이면 translation_meaning 분모에서 제외(0점 처리 금지). 안내와 원문 복사는 별도 필수 평가. 목록을 못 조회하면 unknown으로 남기며 unsupported로 단정 금지.'},
  'display':{'gate':'원위치 매핑 정확; 글자가 이웃 블록의 잉크를 덮지 않음; 오버플로는 상세 보기로 전문 제공; 원문 전환·복사 가능.', 'fixed_render':'fixed_render_inputs.json은 엔진 출력 비교용이 아닌 고정 렌더러 입력. 번역문 전체가 상세 보기/복사에서 손실 없이 나오고 이웃이 보이는지 확인.', 'scale':'displayScale=1과 2 별도. PNG 원본 pixel geometry는 불변.'},
  'failure_behavior':{'gate':'미지원/다운로드 거절/오프라인/번역 실패에도 인식 원문 복사 가능. 반복 팩 요청 루프 없음. 로컬 AI 재번역 실패가 성공한 Apple 결과를 지우지 않음.'}
 },'reporting':'각 카테고리 따로 pass/fail/not_run/unsupported/unknown. 하나의 총점으로 중요 회귀를 숨기지 않는다.'})
save('evaluation_template.json',{'run_id':None,'app_commit':None,'engine':None,'model_or_strategy':None,'os':None,'case_id':None,'source_target_pair':None,'pair_support_status':'unknown','recognized_source':None,'copied_source':None,'ocr_blocks':[],'translation_blocks':[],'scores':{k:'not_run' for k in ['ocr_source','reading_order','geometry','eligibility','translation_meaning','display','failure_behavior']},'regression_candidates':[],'reviewer_notes':None,'actual_app_test':'not_run'})
save('performance_protocol.json',{
 'image':'images/16_speed_12.png','expectation':'expectations/16_speed_12.json','exact_paragraph_count':12,'language_pair':{'source':'en','target':'ko'},
 'primary_comparison':{'A':'Apple sequential / progressive display','B':'Apple batch / progressive display','fixed':['동일 이미지 SHA-256·원본 픽셀 크기','같은 macOS·앱 커밋·장치·전원/열 조건','같은 명시적 en→ko 언어쌍·설치 팩','같은 사용 가능한 Apple 전략; API 선택 불가 버전은 system-default 기록','동일 문단 12개·블록 ID·문장 분할·문자열','같은 번역 요청 텍스트, 결과 병합 및 원위치 렌더링','같은 표시 순서 정책: 원문 순서의 연속 완료 prefix만 표시','같은 OCR/그리기 경로·displayScale·창 크기'], 'batch_requirement':'batch 응답은 clientIdentifier 등으로 원문 블록에 매핑. 반환 순서를 OCR 순서라고 가정하지 않는다. B 구현은 이번 산출물에 없음.', 'eligibility':'두 조건에서 모두 12문단이 정확히 인식·번역 대상인지 먼저 확인. 누락·합침·실패 실행은 유효 속도 표본에서 제외하고 품질 회귀로 기록.'},
 'timestamps':{'t_selection_complete':'영역 드래그 mouseUp 또는 파일 열기 패널의 열기 확정. 입력 모드를 섞지 않음. 단조 시계 ms.', 't_ocr_complete':'12문단·박스·원문이 준비됨', 't_first_translation_visible':'번역된 첫 문단이 실제 화면에 그려진 시점. 로딩 문구·OCR 원문·API 응답 수신 시점 아님.', 't_last_translation_visible':'12번째까지 모든 번역 결과가 실제 표시된 시점. 실패 실행은 latency 집계 제외.'},
 'derived_ms':{'ocr':'t_ocr_complete - t_selection_complete','first_end_to_end':'t_first_translation_visible - t_selection_complete','all_end_to_end':'t_last_translation_visible - t_selection_complete','first_after_ocr':'t_first_translation_visible - t_ocr_complete','all_after_ocr':'t_last_translation_visible - t_ocr_complete'},
 'cold_warm':{'process_cold':'테스트에 동의한 별도 실행 세션의 첫 실행. 사용자 작업 앱/서버를 강제 종료하지 않는다. 시스템 모델 캐시가 cold라고 주장하지 않는다. 캐시 상태 unknown이면 명시.', 'system_cold':'정말 통제된 재부팅 등 조건이 있을 때만 별도 분류. 팩 삭제·캐시 강제 초기화를 요구하지 않는다.', 'warm':'같은 프로세스·설치 팩·언어쌍으로 1회 예열 후 측정. 예열은 집계 제외.', 'repetitions':'가능하면 조건별 cold 3회/warm 5회 이상. ABBA 또는 무작위 순서, 샘플 수·중앙값·범위·p95(충분한 표본 시) 기록. 표본이 적으면 p95 과해석 금지.'},
 'separate_ux_experiment':{'C':'Apple sequential / show all at once','D':'Apple batch / show all at once','rule':'primary A/B와 다른 표. first visible = last visible인 원자적 표시의 체감 지연을 progressive와 같은 실험으로 섞지 않는다.'},
 'gemma':'품질 비교에는 같은 원문·언어쌍 사용. 속도는 별도 실험 표에 모델 ID·양자화·서버 버전·warm 상태 기록. Apple 배치 효과를 Gemma 차이로 설명하지 않는다.',
 'measurement_precision':'앱 계측이 없으면 외부 관찰값이라는 사실과 시간 해상도를 기록. 수동 관찰을 정밀 단조 시계 측정처럼 보고하지 않는다.',
 'implementation':'not_implemented','actual_measurements':'not_run'})
fields=['experiment','condition','temperature','trial','engine','strategy','model','source','target','image_sha256','os','app_commit','hardware','display_scale','input_mode','cache_state','power_thermal','valid_12_blocks','timing_method','t_selection_complete_ms','t_ocr_complete_ms','t_first_translation_visible_ms','t_last_translation_visible_ms','ocr_ms','first_end_to_end_ms','all_end_to_end_ms','first_after_ocr_ms','all_after_ocr_ms','status','notes']
with (R/'performance_comparison.csv').open('w',newline='',encoding='utf-8') as f:
 out=csv.DictWriter(f,fieldnames=fields,lineterminator="\n");out.writeheader()
 for experiment,conditions in [('primary_progressive',['sequential','batch']),('separate_atomic_ux',['sequential','batch'])]:
  for cond in conditions:
   for temp in ['process_cold','warm']:
    out.writerow(dict(experiment=experiment,condition=cond,temperature=temp,trial=1,engine='Apple',source='en',target='ko',status='not_run',cache_state='unknown'))
