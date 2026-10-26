//
//  Theme.swift
//  Culture & Mind — UI
//
//  Pure black ground, white body text, yellow for focus and actions.
//  White on black is 21:1; yellow (#FFD60A) on black is ~14:1 — both far
//  beyond WCAG AAA (7:1). Status colours are never the only signal:
//  every state is also spoken and shown as a word.
//

import SwiftUI

enum Theme {
    static let background = Color.black
    static let text       = Color.white
    static let focus      = Color(red: 1.00, green: 0.84, blue: 0.04)   // #FFD60A
    static let correct    = Color(red: 0.35, green: 1.00, blue: 0.55)   // bright green
    static let incorrect  = Color(red: 1.00, green: 0.50, blue: 0.45)   // bright coral
    static let dimText    = Color(white: 0.85)                          // still ~15:1

    static let focusBorder: CGFloat = 8
    static let cornerRadius: CGFloat = 28
}

/// Large type that still honours her Dynamic Type setting.
struct ScaledFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight

    init(_ base: CGFloat, weight: Font.Weight, relativeTo style: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: base, relativeTo: style)
        self.weight = weight
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight))
    }
}

extension View {
    /// ~64 pt at default size. Game titles.
    func displayFont() -> some View { modifier(ScaledFont(64, weight: .heavy, relativeTo: .largeTitle)) }
    /// ~44 pt. Event text, menu descriptions.
    func headlineFont() -> some View { modifier(ScaledFont(44, weight: .bold, relativeTo: .title)) }
    /// ~34 pt. Secondary lines.
    func bodyFont() -> some View { modifier(ScaledFont(34, weight: .semibold, relativeTo: .body)) }

    /// A full-width, very large action bar: the only "button" shape in the app.
    func actionBar(height: CGFloat = 130) -> some View {
        self
            .headlineFont()
            .foregroundStyle(Color.black)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Theme.focus, in: RoundedRectangle(cornerRadius: Theme.cornerRadius))
            .contentShape(Rectangle())
    }
}

/// Directions recognised by the sighted/low-vision gesture layer
/// (used when VoiceOver is OFF; VoiceOver owns one-finger swipes when ON).
enum SwipeDirection {
    case up, down, left, right

    init?(_ value: DragGesture.Value, threshold: CGFloat = 60) {
        let dx = value.translation.width, dy = value.translation.height
        guard max(abs(dx), abs(dy)) >= threshold else { return nil }
        if abs(dy) > abs(dx) { self = dy < 0 ? .up : .down } else { self = dx < 0 ? .left : .right }
    }
}

extension Int {
    /// 1 → "first", for natural spoken positions.
    var ordinalWord: String {
        ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth"][safe: self - 1] ?? "number \(self)"
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
