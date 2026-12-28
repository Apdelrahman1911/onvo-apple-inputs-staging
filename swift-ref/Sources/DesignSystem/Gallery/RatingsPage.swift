#if DEBUG
import SwiftUI

struct RatingsPage: View {
    @State private var mine: Int? = 4
    @State private var none: Int?

    var body: some View {
        GalleryGroup("RatingStars, RatingLabel") {
            ForEach([5.0, 4.7, 3.5, 1.2, 0], id: \.self) { value in
                HStack(spacing: OnvoSpacing.lg) {
                    RatingStars(value, size: 20)
                    RatingLabel(value, count: Int(value * 31))
                }
            }
        }
        GalleryGroup("RatingBars") {
            Card {
                Text(sample("Player ratings", "تقييمات اللاعبين")).onvoFont(.title2)
                HStack(spacing: OnvoSpacing.xl) {
                    VStack(spacing: 6) {
                        Text(verbatim: RatingFormat.average(4.6)).onvoFont(.number).monospacedDigit()
                        RatingStars(4.6, size: 14)
                    }
                    RatingBars([1840, 420, 61, 9, 1])
                }
            }
        }
        GalleryGroup("RatingInput") {
            RatingInput(mine) { mine = $0 }
            RatingInput(none, size: 26) { none = $0 }
            RatingInput(3) { _ in }.disabled(true)
        }
    }
}
#endif
