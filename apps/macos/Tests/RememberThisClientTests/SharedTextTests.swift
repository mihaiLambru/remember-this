import XCTest
@testable import RememberThisClient

final class SharedTextTests: XCTestCase {
    @MainActor
    func testReadsTextAndWebLinks() async {
        let text = NSItemProvider(object: "Mâine, „la gară”" as NSString)
        let link = NSItemProvider(object: URL(string: "https://example.com/a?b=c")! as NSURL)
        let both = await SharedText.load(from: [text, link])
        XCTAssertEqual(both, "Mâine, „la gară”\nhttps://example.com/a?b=c")
    }

    @MainActor
    func testIgnoresFilesAndEmptyText() async {
        let file = NSItemProvider(object: URL(fileURLWithPath: "/tmp/photo.png") as NSURL)
        let fromFile = await SharedText.load(from: [file])
        XCTAssertNil(fromFile)
        let fromEmpty = await SharedText.load(from: [NSItemProvider(object: "" as NSString)])
        XCTAssertNil(fromEmpty)
        let fromNothing = await SharedText.load(from: [])
        XCTAssertNil(fromNothing)
    }

    func testKeepsALinkOnce() {
        XCTAssertEqual(SharedText.combine(["Look: https://example.com", "https://example.com"]), "Look: https://example.com")
        XCTAssertEqual(SharedText.combine(["https://example.com", "https://example.com"]), "https://example.com")
        XCTAssertEqual(SharedText.combine(["one", "two"]), "one\ntwo")
    }
}
