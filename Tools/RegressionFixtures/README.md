# 회귀 fixture 도구

저장소 루트에서 `python3 Tools/RegressionFixtures/generate.py`를 실행한다.
Python 3.9+와 macOS Swift 컴파일러·CoreText가 필요하다. 외부 패키지나 네트워크는 사용하지 않는다.
매번 새 시스템 임시 디렉터리에 생성하며 저장소 안의 출력 경로는 거절한다. 하위 생성 모듈은 직접 실행하지 않는다.
v1에는 자동 복사하지 않으며 기존 기준 변경은 별도 리뷰 대상이다. OS·폰트 버전이 다르면 PNG 바이트와 좌표가 달라질 수 있다.

`python3 Tools/RegressionFixtures/verify.py Tests/Fixtures/TranslationRegression/v1`으로 고정 자료를 검증한다.
검증기는 데이터 구조·참조·좌표·PNG 무결성을 확인하며 OCR·번역·속도를 측정하지 않는다.
ZIP 검증 옵션은 새 임시 폴더로 추출하고 외부 보고서를 생성한다. ZIP 및 보고서는 커밋하지 않는다.

문구는 합성이며 생성기·검증기는 저장소 MIT 라이선스를 따른다. 폰트 바이너리는 배포하지 않는다.
