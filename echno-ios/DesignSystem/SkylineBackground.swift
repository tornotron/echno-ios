import SwiftUI

/// The construction skyline behind the splash and the welcome screen — the
/// same artwork as Android's, at dawn in light appearance and dusk in dark.
///
/// Filled and anchored to the bottom, so any aspect ratio crops sky rather
/// than skyline: on a tall phone the text sits in open sky, and on an iPad the
/// cranes stay in frame. ``Echno/sky`` sits behind it so the frame before the
/// image decodes is the same colour as its top, and as the launch screen.
///
/// Shipped as HEIC: about 105 KB for both appearances, against 245 KB as JPEG.
struct SkylineBackground: View {

    var body: some View {
        Echno.sky
            .overlay(alignment: .bottom) {
                Image("SplashBackground")
                    .resizable()
                    .scaledToFill()
            }
            .clipped()
            .ignoresSafeArea()
            // Decorative: everything it says is said by the text over it.
            .accessibilityHidden(true)
    }
}

#Preview {
    SkylineBackground()
}
