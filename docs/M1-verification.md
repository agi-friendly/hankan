# 첫 마일스톤 검증 기록

## 변경 범위

- Apple Translation의 macOS 15 `translationTask` 경로를 기본으로 사용한다. macOS 26 직접 세션 초기화는 사용하지 않는다.
- OCR 전체 원문은 번역 대상 필터보다 먼저 별도 문서에 저장한다. 번역 결과는 문서 UUID + 요청 세대 + 블록 ID로 확인한다.
- TranslateGemma/oMLX는 명시적인 로컬 AI 재번역에서만 호출한다. Apple 결과와 별도로 보관한다.
- 언어 팩이 필요하면 사용자가 준비/건너뛰기를 선택한다. 준비 실패·거절 시 반복 다운로드 요청을 중단한다.
- 팩 준비 시 선택창을 일반 창 레벨로 낮추고, 앱 비활성화 시 화면에서 숨기되 호스트 소유권을 유지한다. 실제 시스템 팩 대화상자 검증은 별도다.
- 캡처 좌표 변환, Carbon 전역키, 첫 클릭·Esc 경로는 유지한다.
- 제품 빌드에는 원문·이미지를 출력하는 기존 CLI 진단 경로를 포함하지 않는다.

## 빌드

기존 build.sh 진입점은 유지한다. Apple 번역 도입으로 최소 타깃은 macOS 15로 높였다.
기존 build/한칸.app을 덮어쓰지 않고 다음 경로로 빌드한다.

```sh
SCREEN_TRANSLATE_APP="$PWD/build/M1-preview/한칸.app" SCREEN_TRANSLATE_PREVIEW=1 ./build.sh
```

미리보기는 기존 preview 번들 ID와 ad hoc 서명을 사용한다. 정식 배포 ID나 인증서는 선택하지 않았다.
`--no-global-hotkey`로 실행하면 사용 중인 앱의 단축키와 경쟁하지 않고 파일 입력을 시험할 수 있다.

## 자동 검증

- CLT: `./test-clt.sh` — XCTest가 없는 환경에서 같은 합성 테스트를 작은 assertion 실행기로 수행한다. XCTest 통과로 표기하지 않는다.
- Xcode 설치 후: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test --scratch-path build/xcode-tests`
- 앱 프로젝트: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project Hankan.xcodeproj -scheme Hankan -configuration Debug -derivedDataPath build/Xcode CODE_SIGNING_ALLOWED=NO build`
- Xcode 테스트 호스트에서는 앱 창과 전역키 등록을 시작하지 않는다.

검증 대상: 원문 보존, 결과 세대, Apple 기본 결과 유지, crop 배율·잘린 영역, 보수적 언어 판별, 엔진 교체, 취소, 미지원 언어쌍, SwiftUI 호스트 숨김·명시적 해제.
합성 텍스트와 이미지 외에 사용자 화면·클립보드·oMLX 설정을 테스트 입력으로 읽지 않는다.

## 아직 필요한 실기 확인

1. macOS 15 실제 기기: 호스트 시작→반복 번역→취소→새 캡처. SDK에서 15 타깃으로 컴파일한 것만으로 런타임 지원을 확정하지 않는다.
2. 실제 미설치 언어 팩: 준비 버튼→시스템 대화상자→허용/거절/오프라인. 포커스 전환 중 검은 가림 화면이나 영구 대기가 없는지 확인한다. 기존 팩을 테스트 때문에 삭제하지 않는다.
3. 화면 기록 권한: 미리보기 앱의 실제 화면 캡처를 사용자가 요청할 때만 허용한다. 권한 초기화나 기존 앱 설정 변경은 하지 않는다.
4. 실제 M1/M5 ⌘⇧7, 다중 화면, 팝오버 Esc, Cmd-Tab, 빠른 취소·재시도.
5. 사용자가 준비한 oMLX에서 명시적 재번역 성공과 실패. 서비스 종료·설정 변경으로 실패를 유도하지 않는다.
6. Apple 번역의 대표 화면 품질·동작과 미설치 팩을 각각 검증한다. 설치된 언어로 성공해도 15 지원·다운로드 UI 검증을 대신하지 않는다.

## 되돌리기

변경은 커밋하지 않은 로컬 diff로 남긴다. 기존 실행 앱과 oMLX는 종료하지 않는다.
되돌릴 때 사용자 변경과 이 변경을 구별해 검토 후 적용한다. 자동 git reset 또는 권한 초기화를 하지 않는다.

## 이번 작업의 실행 결과 (2026-12-05)

- 실행 환경: arm64, macOS 27.2.1. macOS 15 실기 검증을 대신하지 않는다.
- 기존 CLT 환경으로 macOS 15 타깃의 미리보기 앱 빌드 성공.
- CLT assertion 실행기로 합성 검증 8개 통과. 이후 원문 편집 보존 테스트 1개를 추가했다.
- 실제 Apple 번역: 설치된 영어→한국어 팩으로 화면 밖 SwiftUI 호스트에서 연속 2회 성공. 다운로드·전역키·화면 캡처 없이 합성 문장만 사용했다.
- App Store 공식 Xcode 27.2 설치 완료. 설치 전 여유 공간 약 219GiB 확인. 사용자 직접 약관/초기 설정 완료 후 Xcode 프로젝트 빌드 성공.
- 전체 Xcode의 SwiftPM XCTest: 8개, 실패 0개. OCR 합성 시험 약 58초로 초기 Vision 지연은 후속 성능 확인이 필요하다.
- Xcode 프로젝트의 앱 호스트 XCTest: 원문 편집 보존을 포함해 9개, 실패 0개, `TEST SUCCEEDED` 확인. 약 59초.
- 최종 CLT 미리보기 앱 재빌드 성공. arm64 / 최소 macOS 15.0 / ad hoc / TeamIdentifier 없음 확인.
- `git diff --check` 통과. ScreenCapture.swift, GlobalHotKey.swift, TranslationCore.swift는 기준선과 동일하다.
- 시스템 `xcode-select`는 `/Library/Developer/CommandLineTools` 그대로이며, 전체 Xcode는 각 명령의 `DEVELOPER_DIR`로 지정했다.

로그: `build/xcode-build.log`, `build/xcode-tests.log`, `build/xcode-project-tests.log`.
프로젝트 테스트 결과 번들: `build/M1-tests.xcresult`.
