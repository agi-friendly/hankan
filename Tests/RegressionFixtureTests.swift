#if !HANKAN_CLT_TESTS
import XCTest
#endif
import Foundation
import ImageIO
import CryptoKit

final class RegressionFixtureTests: XCTestCase {
    private struct Manifest: Decodable {
        let imageCount: Int
        let cases: [Entry]
        let protocolFiles: [String]
        struct Entry: Decodable {
            let id: String
            let image: String
            let expectation: String
            let pngBytes: Int
            let pngSha256: String
        }
    }
    private struct Expected: Decodable {
        let id: String
        let image: String
        let width: Int
        let height: Int
        let sourceText: String
        let readingOrder: [String]
        let blocks: [Block]
        struct Block: Decodable {
            let id: String
            let lines: [String]
            let sourceText: String
            let sourceLanguage: String
            let expectedAction: String
            let copyRequired: Bool
            let boundsPx: [Double]
            let lineBoxesPx: [[Double]]
            let inkBoxesPx: [[Double]]
        }
    }
    private func root() throws -> URL {
        #if SWIFT_PACKAGE
        let resources = try XCTUnwrap(Bundle.module.resourceURL)
        #elseif HANKAN_CLT_TESTS
        let path = try XCTUnwrap(ProcessInfo.processInfo.environment["HANKAN_FIXTURE_ROOT"])
        return URL(fileURLWithPath: path, isDirectory: true)
        #else
        let resources = try XCTUnwrap(Bundle(for: RegressionFixtureTests.self).resourceURL)
        #endif
        #if !HANKAN_CLT_TESTS
        return resources.appendingPathComponent("Fixtures/TranslationRegression/v1", isDirectory: true)
        #endif
    }
    private func data(_ relative: String) throws -> Data {
        let base = try root().standardizedFileURL
        let file = base.appendingPathComponent(relative).standardizedFileURL
        XCTAssertTrue(file.path.hasPrefix(base.path + "/"))
        return try Data(contentsOf: file)
    }
    private func decode<T: Decodable>(_ type: T.Type, _ path: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(type, from: data(path))
    }
    private func checkBox(_ box: [Double], width: Int, height: Int) {
        XCTAssertEqual(box.count, 4)
        guard box.count == 4 else { return }
        XCTAssertTrue(box.allSatisfy(\.isFinite))
        XCTAssertTrue(box[0] >= 0 && box[1] >= 0 && box[2] > 0 && box[3] > 0)
        XCTAssertTrue(box[0] + box[2] <= Double(width) + 0.000001)
        XCTAssertTrue(box[1] + box[3] <= Double(height) + 0.000001)
    }

    func testManifestImagesAndExpectationsLoadFromTestResources() throws {
        let manifest = try decode(Manifest.self, "manifest.json")
        XCTAssertEqual(manifest.imageCount, 17)
        XCTAssertEqual(manifest.cases.count, 17)
        XCTAssertEqual(Set(manifest.cases.map(\.id)).count, 17)
        for path in manifest.protocolFiles {
            let value = try data(path)
            XCTAssertFalse(value.isEmpty)
        }
        for entry in manifest.cases {
            let bytes = try data(entry.image)
            XCTAssertEqual(bytes.count, entry.pngBytes)
            let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
            XCTAssertEqual(hash, entry.pngSha256)
            let source = try XCTUnwrap(CGImageSourceCreateWithData(bytes as CFData, nil))
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0,
                [kCGImageSourceShouldCacheImmediately: true] as CFDictionary))
            let expected = try decode(Expected.self, entry.expectation)
            XCTAssertEqual(expected.id, entry.id)
            XCTAssertEqual(expected.image, entry.image)
            XCTAssertEqual(image.width, expected.width)
            XCTAssertEqual(image.height, expected.height)
            XCTAssertEqual(Set(expected.readingOrder), Set(expected.blocks.map(\.id)))
            XCTAssertEqual(expected.readingOrder.count, expected.blocks.count)
            XCTAssertEqual(expected.sourceText, expected.blocks.map(\.sourceText).joined(separator: "\n\n"))
            for block in expected.blocks {
                XCTAssertEqual(block.sourceText, block.lines.joined(separator: "\n"))
                XCTAssertTrue(block.copyRequired)
                XCTAssertEqual(block.lines.count, block.lineBoxesPx.count)
                XCTAssertEqual(block.lines.count, block.inkBoxesPx.count)
                for box in [block.boundsPx] + block.lineBoxesPx + block.inkBoxesPx {
                    checkBox(box, width: expected.width, height: expected.height)
                }
            }
        }
    }

    func testSpeedFixtureHasExactlyTwelveEnglishParagraphs() throws {
        let expected = try decode(Expected.self, "expectations/16_speed_12.json")
        XCTAssertEqual(expected.blocks.count, 12)
        XCTAssertEqual(expected.blocks.flatMap(\.lines).count, 24)
        XCTAssertEqual(expected.readingOrder, (1...12).map { String(format: "p%02d", $0) })
        for block in expected.blocks {
            XCTAssertEqual(block.sourceLanguage, "en")
            XCTAssertEqual(block.expectedAction, "translate")
        }
    }

    func testInlineLinkPolicyAndFixedOverflowInputLoad() throws {
        let expected = try decode(Expected.self, "expectations/10_inline_links.json")
        XCTAssertEqual(expected.blocks.count, 3)
        XCTAssertTrue(expected.blocks.allSatisfy { $0.expectedAction == "translate" && $0.copyRequired })
        let fixed = try XCTUnwrap(JSONSerialization.jsonObject(with: data("fixed_render_inputs.json")) as? [String: Any])
        let text = try XCTUnwrap(fixed["detail_full_text"] as? String)
        XCTAssertTrue(text.count > 400 && text.hasSuffix("OVERFLOW-END-927"))
        let hash = SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(hash, try XCTUnwrap(fixed["detail_full_text_sha256"] as? String))
        let image = try data(try XCTUnwrap(fixed["image"] as? String))
        let expectation = try data(try XCTUnwrap(fixed["expectation"] as? String))
        XCTAssertFalse(image.isEmpty)
        XCTAssertFalse(expectation.isEmpty)
    }
}
