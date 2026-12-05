# 번역 회귀 자료 통합과 검증

고정 기준은 `Tests/Fixtures/TranslationRegression/v1/`이다. 승인된 원본 ZIP의 SHA-256은 manifest에 기록했다. PNG 17개 및 기대 JSON 17개는 원본과 바이트 단위로 동일하다. 문구는 합성이고 자료·도구는 저장소 MIT 라이선스 적용 대상이다. 폰트 파일, ZIP, 실측 결과, 개인 경로, 계정 정보, 작업 로그는 포함하지 않는다.

## 테스트 전용 연결

- SwiftPM: HankanTests의 `.copy("Fixtures")`만 사용하며 `Bundle.module`에서 로딩한다.
- Xcode: HankanTests의 Copy Bundle Resources에 폴더 참조를 추가하고 `Bundle(for:)`에서 로딩한다. 앱 타깃에는 추가하지 않는다.
- CLT: `test-clt.sh`가 실행 시 fixture 루트를 전달한다. 기존 9개 검증과 새 자료 검증 3개를 같은 실행기로 수행한다.
- 새 테스트는 17개 PNG의 실제 디코딩·크기·SHA-256, 기대값·좌표·읽기 순서 참조, 영어 12문단/24줄, 링크 포함 본문의 번역 정책 및 고정 오버플로 입력을 확인한다. 자료 로딩 성공은 실제 번역 품질 합격을 의미하지 않는다.

## 실행한 검증

2026-12-05, Apple M1 Pro / macOS 27.2.1 / Xcode 27.2에서 확인했다.

```sh
python3 Tools/RegressionFixtures/verify.py Tests/Fixtures/TranslationRegression/v1
python3 Tools/RegressionFixtures/generate.py
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test --scratch-path build/fixture-swiftpm
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project Hankan.xcodeproj -scheme Hankan -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath build/FixtureXcode test
./test-clt.sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project Hankan.xcodeproj -scheme Hankan -configuration Release -derivedDataPath build/FixtureRelease CODE_SIGNING_ALLOWED=NO build
```

- SwiftPM XCTest 12개, Xcode 앱 호스트 XCTest 12개: 모두 실패 0개.
- CLT assertion 실행기 12개 통과(XCTest와 구분).
- 데이터 검증: PNG 17개, 기대 블록 56개, 렌더링 줄 82개, 속도용 영어 문단 12개/24줄.
- 새 임시 폴더 재생성 후 같은 OS/폰트에서 PNG 17개와 기대 JSON 17개가 v1과 바이트 단위로 같음을 확인했다. 저장소 내부로의 생성 요청은 거절되고 v1이 바뀌지 않음을 확인했다.
- 두 테스트 러너의 실제 리소스 디렉터리에 PNG 17개가 존재한다. 별도 Release 앱의 모든 파일에서 fixture 경로와 17개 PNG 해시가 없음을 확인했다.
- PNG의 eXIf는 색 공간과 픽셀 크기 태그만 포함하며 위치·날짜·사용자 정보가 없음을 확인했다. 비교표 CSV는 LF 줄바꿈으로 정규화했다.
- 원본 ZIP의 작업 보고서는 가져오지 않았다. 검증 로그와 xcresult는 무시되는 build 아래에만 남긴다.

실제 Apple/Gemma 번역 품질 채점, 17개 이미지에 대한 앱 OCR 회귀 평가, 배치 최적화 구현, 속도 실측, macOS 15/M5 실기, 화면 캡처·권한 대화상자 시험은 이번 범위에서 실행하지 않았다. 기존 합성 OCR 단위 테스트는 테스트 스위트에 포함되어 실행됐다.
