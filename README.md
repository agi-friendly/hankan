# 한칸 · Hankan

Mac 화면에서 영역을 고르면 Apple Vision으로 글자를 읽고, Apple 기본 번역으로 원래 위치에 보여주는 앱입니다. 현재 첫 제품화 마일스톤을 개발 중이며, 실제 macOS 15 및 권한·언어 팩 대화상자 검증은 남아 있습니다.

## 빌드

Apple Silicon, macOS 15 이상과 Swift 컴파일러가 필요합니다. 기본 번역에는 oMLX가 필요하지 않습니다. 필요한 Apple 언어 팩은 앱에서 준비 여부를 안내합니다.

```sh
./build.sh
```

기존 앱을 덮어쓰지 않는 개발용 빌드:

```sh
SCREEN_TRANSLATE_APP="$PWD/build/M1-preview/한칸.app" SCREEN_TRANSLATE_PREVIEW=1 ./build.sh
```

전체 Xcode에서는 `Hankan.xcodeproj`의 Hankan 스킴을 사용합니다. 현재 프로젝트는 기존 미리보기 식별자와 ad hoc 개발 서명을 사용하며 공개 배포용이 아닙니다. 시스템의 개발 도구 선택을 변경하지 않고 `DEVELOPER_DIR`로 Xcode를 지정할 수 있습니다.

## 사용

앱 실행 중 **⌘⇧7**, 영역 번역 버튼, 메뉴 막대에서 시작합니다. 드래그 후 OCR 원문은 번역 대상 여부와 관계없이 복사할 수 있습니다. 동일 언어·불확실한 짧은 이름은 유지합니다. 언어 팩 준비를 건너뛰거나 번역이 실패해도 원문은 남습니다.

Space로 원문과 번역을 전환하고, 문단을 클릭해 전체 번역을 보거나 Esc로 닫습니다. 저장한 이미지는 **이미지 열기**로 읽을 수 있습니다. 미리보기 실행 시 `--no-global-hotkey`를 전달하면 사용 중인 앱과 전역키가 경쟁하지 않습니다.

**로컬 AI 재번역**은 기존 [oMLX](https://github.com/jundot/omlx) TranslateGemma 경로를 사용합니다. oMLX와 호환 TranslateGemma 모델이 준비되어 있어야 합니다. 기다리거나 실패해도 Apple 결과를 지우지 않습니다. 다른 모델 계열을 지원하는 선택 UI는 후속 범위입니다.

## 검증

- `./test-clt.sh`: 합성 자료 assertion 테스트. XCTest와 별도입니다.
- `swift test --scratch-path build/tests`: 전체 Xcode의 XCTest 환경에서 실행합니다.
- `./test-apple-host.sh`: 설치된 영↔한 팩이 있을 때만 실제 SwiftUI 번역 호스트를 합성 문장으로 확인합니다. 팩이 없으면 다운로드하지 않고 건너뜁니다.

[검증 범위와 남은 실기 절차](docs/M1-verification.md)를 참고하세요. 일반 앱에는 원문·이미지 보고서를 출력하는 CLI 진단 경로를 넣지 않습니다. 기존 진단 옵션은 `SCREEN_TRANSLATE_DIAGNOSTICS=1`로 명시적으로 빌드한 개발용 앱에서만 사용할 수 있습니다.

[MIT 라이선스](LICENSE)

고정된 다국어 합성 이미지 17개와 기대값은 [번역 회귀 자료](Tests/Fixtures/TranslationRegression/v1/README.md), 재생성 방법은 [fixture 도구](Tools/RegressionFixtures/README.md), 테스트 전용 리소스 연결 및 확인 범위는 [검증 기록](docs/regression-fixtures.md)에 있습니다. 제품 앱에는 포함하지 않습니다.
