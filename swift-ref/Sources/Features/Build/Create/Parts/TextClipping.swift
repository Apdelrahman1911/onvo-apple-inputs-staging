import SwiftUI

extension View {
    /// Holds a field at the length the API allows. Clipping inside a binding would leave the
    /// extra letters on screen, because the value behind the field then does not change.
    func clips(_ text: Binding<String>, to limit: Int) -> some View {
        onChange(of: text.wrappedValue) { _, new in
            let clipped = new.clipped(to: limit)
            if clipped != new { text.wrappedValue = clipped }
        }
    }
}
