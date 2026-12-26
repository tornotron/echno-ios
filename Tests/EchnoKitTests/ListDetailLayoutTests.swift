import CoreGraphics
import Testing
@testable import EchnoKit

@Suite("List beside detail")
struct ListDetailLayoutTests {

    @Test(
        "A wide, tall window shows both",
        arguments: [
            CGSize(width: 936, height: 1366),  // 1024 points, less the rail
            CGSize(width: 1278, height: 1000),
            CGSize(width: 744, height: 1100),  // iPad mini held upright
        ])
    func sideBySide(size: CGSize) {
        #expect(ListDetailLayout(width: size.width, height: size.height) == .sideBySide)
    }

    @Test(
        "A narrow or short window stacks them",
        arguments: [
            CGSize(width: 440, height: 956),  // a large iPhone
            CGSize(width: 932, height: 430),  // the same on its side
            CGSize(width: 507, height: 1000),  // half of an iPad's screen
        ])
    func stacked(size: CGSize) {
        #expect(ListDetailLayout(width: size.width, height: size.height) == .stacked)
    }
}
