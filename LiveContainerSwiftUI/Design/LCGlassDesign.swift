//
//  LCGlassDesign.swift
//  LiveContainerSwiftUI
//
//  Shared Liquid Glass styling tokens and view helpers.
//  On iOS 26+ these map to the real glass effects; on iOS 15–25 they fall
//  back to blurred materials with a subtle stroke so the UI still feels layered.
//

import SwiftUI
import UIKit

enum LCGlassDesign {
    static let cardRadius: CGFloat = 22
    static let smallRadius: CGFloat = 16
    static let controlRadius: CGFloat = 14
}

// MARK: - Screen background

/// Soft grouped background with two faint accent washes so every screen gets
/// the same sense of depth without fighting the system dark/light modes.
struct LCScreenBackgroundView: View {
    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground)
            RadialGradient(
                colors: [Color.accentColor.opacity(0.16), .clear],
                center: .topLeading,
                startRadius: 0,
                endRadius: 460
            )
            RadialGradient(
                colors: [Color.purple.opacity(0.12), .clear],
                center: .bottomTrailing,
                startRadius: 0,
                endRadius: 520
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - Section header

extension Text {
    /// Uniform tinted section header used across Settings and per-app settings.
    func lcSectionHeaderStyle() -> some View {
        self
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(.tint)
            .textCase(nil)
    }
}

// MARK: - View modifiers

extension View {
    /// Replaces the opaque scroll background with `LCScreenBackgroundView`
    /// where the OS allows it (iOS 16+).
    @ViewBuilder
    func lcScreenBackground() -> some View {
        if #available(iOS 16.0, *) {
            self
                .scrollContentBackground(.hidden)
                .background(LCScreenBackgroundView())
        } else {
            self.background(LCScreenBackgroundView())
        }
    }

    /// Primary glass surface: real glass on iOS 26, material + hairline before.
    @ViewBuilder
    func lcGlassCard(cornerRadius: CGFloat = LCGlassDesign.cardRadius, interactive: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26.0, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            self
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        }
    }

    /// Quieter surface for nested rows/chips: translucent fill + hairline.
    @ViewBuilder
    func lcGlassSurface(cornerRadius: CGFloat = LCGlassDesign.smallRadius) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        self
            .background(Color.primary.opacity(0.05), in: shape)
            .overlay(shape.strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.5))
    }

    /// Floating glass look for toolbar-style buttons and badges.
    @ViewBuilder
    func lcGlassChip(cornerRadius: CGFloat = 100) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: shape)
        } else {
            self
                .background(.thinMaterial, in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
        }
    }

    /// Tab bar material: visible material background on iOS 16+, native on26.
    @ViewBuilder
    func lcTabBarGlass() -> some View {
        if #available(iOS 16.0, *) {
            self
                .toolbarBackground(.visible, for: .tabBar)
                .toolbarBackground(.regularMaterial, for: .tabBar)
        } else {
            self
        }
    }
}
