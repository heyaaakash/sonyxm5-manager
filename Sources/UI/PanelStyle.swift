import SwiftUI

struct PanelPalette {
    let dark: Bool
    var background: Color { dark ? Color(hex: 0x171818) : Color(hex: 0xF3F2EF) }
    var surface: Color { dark ? Color(hex: 0x222323) : Color(hex: 0xFDFCFA) }
    var inset: Color { dark ? Color(hex: 0x2A2B2A) : Color(hex: 0xEFEDE8) }
    var border: Color { dark ? Color(hex: 0x363735) : Color(hex: 0xE4E1DA) }
    var text: Color { dark ? Color(hex: 0xF4F2EE) : Color(hex: 0x21211F) }
    var muted: Color { dark ? Color(hex: 0xAEACA4) : Color(hex: 0x68645E) }
    var brass: Color { dark ? Color(hex: 0xDFB983) : Color(hex: 0x8B5927) }
    var tint: Color { dark ? Color(hex: 0x44382A) : Color(hex: 0xF2E7D7) }
}

extension Color {
    fileprivate init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 255) / 255,
                  green: Double((hex >> 8) & 255) / 255,
                  blue: Double(hex & 255) / 255)
    }
}

struct PanelCard<Content: View>: View {
    let palette: PanelPalette
    let content: Content

    init(_ palette: PanelPalette, @ViewBuilder content: () -> Content) {
        self.palette = palette
        self.content = content()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 15))
            .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(palette.border).allowsHitTesting(false))
    }
}

struct PanelButtonStyle: ButtonStyle {
    let palette: PanelPalette
    var filled = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 11)
            .frame(minHeight: 30)
            .foregroundStyle(filled ? palette.background : palette.text)
            .background(filled ? palette.text : palette.inset, in: RoundedRectangle(cornerRadius: 8))
            .opacity(configuration.isPressed ? 0.67 : 1)
    }
}

struct HeadphoneArtwork: View {
    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 164, size.height / 116)
            var art = context
            art.translateBy(x: (size.width - 164 * scale) / 2, y: (size.height - 116 * scale) / 2)
            art.scaleBy(x: scale, y: scale)
            let band = Path { path in
                path.move(to: CGPoint(x: 30, y: 82))
                path.addCurve(to: CGPoint(x: 128, y: 82), control1: CGPoint(x: 20, y: -5),
                              control2: CGPoint(x: 139, y: -12))
            }
            art.stroke(band, with: .color(Color(hex: 0x151513)), style: StrokeStyle(lineWidth: 13, lineCap: .round))
            art.stroke(band, with: .linearGradient(
                Gradient(colors: [Color(hex: 0xD2C8B7), Color(hex: 0x776F62), Color(hex: 0x3C3832)]),
                startPoint: CGPoint(x: 46, y: 7), endPoint: CGPoint(x: 116, y: 84)),
                style: StrokeStyle(lineWidth: 8, lineCap: .round))
            art.stroke(band, with: .color(Color(hex: 0xF2E4CC).opacity(0.37)),
                       style: StrokeStyle(lineWidth: 1, lineCap: .round))

            for side in [false, true] {
                var cup = art
                cup.translateBy(x: side ? 124 : 34, y: side ? 84 : 86)
                cup.rotate(by: .degrees(side ? 14 : -15))
                let cushion = Path(roundedRect: CGRect(x: -16, y: -23, width: 32, height: 47), cornerRadius: 15)
                cup.fill(cushion, with: .color(Color(hex: 0x181715)))
                let shell = Path(roundedRect: CGRect(x: side ? -10 : -17, y: -22, width: 26, height: 43), cornerRadius: 12)
                cup.fill(shell, with: .linearGradient(
                    Gradient(colors: [Color(hex: 0xABA18F), Color(hex: 0x544E45), Color(hex: 0x2A2824)]),
                    startPoint: CGPoint(x: -12, y: -21), endPoint: CGPoint(x: 14, y: 16)))
                cup.stroke(shell, with: .color(Color(hex: 0xD9CBB3).opacity(0.4)), lineWidth: 0.8)
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
