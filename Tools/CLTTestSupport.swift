import Foundation

// Small assertion shim for the same test cases when XCTest is absent from CLT.
// Xcode/SwiftPM use real XCTest; this file is never part of the app.
class XCTestCase {}
func XCTFail(_ message: String, file: StaticString = #filePath, line: UInt = #line) {
    fatalError("Test failed at \(file):\(line): \(message)")
}
func XCTAssertTrue(_ value: @autoclosure () -> Bool, file: StaticString = #filePath, line: UInt = #line) {
    if !value() { XCTFail("Expected true", file: file, line: line) }
}
func XCTAssertFalse(_ value: @autoclosure () -> Bool, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(!value(), file: file, line: line)
}
func XCTAssertNil<T>(_ value: T?, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(value == nil, file: file, line: line)
}
func XCTAssertEqual<T: Equatable>(_ lhs: T, _ rhs: T, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(lhs == rhs, file: file, line: line)
}
func XCTAssertThrowsError<T>(_ expression: @autoclosure () throws -> T, file: StaticString = #filePath, line: UInt = #line) {
    do { _ = try expression(); XCTFail("Expected error", file: file, line: line) } catch {}
}
func XCTUnwrap<T>(_ value: T?, file: StaticString = #filePath, line: UInt = #line) throws -> T {
    guard let value else { XCTFail("Expected value", file: file, line: line); throw NSError(domain: "Test", code: 1) }
    return value
}

@main
struct CLTTests {
    @MainActor static func main() async throws {
        let tests = HankanTests()
        try tests.testLiveTranslationRejectsLateResultsAndKeepsExactMatches()
        tests.testLiveRegionKeepsSecondaryDisplayCoordinatesAndRetinaScaleSeparate()
        tests.testLiveDragClampsToDisplayAndResizeKeepsTopLeft()
        try tests.testLiveAreaChangeRejectsOldResultButKeepsExactCache()
        await tests.testLiveAppleEngineDoesNotRequestUninstalledLanguagePack()
        print("CHECK results", terminator: "\n"); fflush(stdout)
        tests.testResultVersionsAndFallback()
        print("CHECK crop", terminator: "\n"); fflush(stdout)
        try tests.testCropCoordinateConversionAndClipping()
        print("CHECK OCR", terminator: "\n"); fflush(stdout)
        try tests.testOCRPreservesNonTranslatedSource()
        print("CHECK language", terminator: "\n"); fflush(stdout)
        tests.testLanguageConservatism()
        print("CHECK engine", terminator: "\n"); fflush(stdout)
        try await tests.testEngineContractNeedsNoCapture()
        print("CHECK cancellation", terminator: "\n"); fflush(stdout)
        try await tests.testAppleRequestCancellationAndLateCompletion()
        await tests.testAppleUnsupportedDoesNotStartHost()
        try await tests.testMountedHostOrderOutAndDisposal()
        tests.testEditedSourceCreatesNewDocumentWithoutInventingCoordinates()
        let fixtures = RegressionFixtureTests()
        try fixtures.testManifestImagesAndExpectationsLoadFromTestResources()
        try fixtures.testSpeedFixtureHasExactlyTwelveEnglishParagraphs()
        try fixtures.testInlineLinkPolicyAndFixedOverflowInputLoad()
        print("PASS: 17 synthetic checks (CLT assertion runner; not XCTest). No network or screen capture.")
    }
}
