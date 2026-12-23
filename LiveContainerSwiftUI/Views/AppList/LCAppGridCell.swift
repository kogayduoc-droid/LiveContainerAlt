//
//  LCAppGridCell.swift
//  LiveContainerSwiftUI
//
//  Home-screen style cell used when the app list is switched to grid layout.
//  Tap runs the app, double tap opens its settings, long press shows a menu.
//

import SwiftUI
import UIKit

struct LCAppGridCell: View {
    var delegate: LCAppBannerDelegate

    @ObservedObject var model: LCAppModel

    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var darkModeIcon = false

    @State private var errorShow = false
    @State private var errorInfo = ""
    @State private var uninstallStep = 0

    private var icon: UIImage {
        model.appInfo.iconIsDarkIcon(darkModeIcon) ?? UIImage()
    }

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .bottomLeading) {
                iconView
                badgeRow
                    .offset(x: 2, y: 8)
            }
            .padding(.bottom, 6)

            Text(model.displayName)
                .font(.system(size: 11))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .multilineTextAlignment(.center)

            statusOverlay
                .frame(height: 14)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            openSettings()
        }
        .onTapGesture {
            Task { await run() }
        }
        .contextMenu {
            Button {
                Task { await run() }
            } label: {
                Label("lc.appBanner.run".loc, systemImage: "play.fill")
            }
            Button {
                openSettings()
            } label: {
                Label("lc.tabView.settings".loc, systemImage: "gearshape")
            }
            Button(role: .destructive) {
                uninstallStep = 1
            } label: {
                Label("lc.appBanner.uninstall".loc, systemImage: "trash")
            }
        }
        .alert("lc.common.error".loc, isPresented: $errorShow) {
            Button("lc.common.ok".loc, role: .cancel) {}
        } message: {
            Text(errorInfo)
        }
        .confirmationDialog(
            "lc.appBanner.confirmUninstallTitle".loc,
            isPresented: Binding(
                get: { uninstallStep == 1 },
                set: { if !$0 && uninstallStep == 1 { uninstallStep = 0 } }
            ),
            titleVisibility: .visible
        ) {
            Button("lc.appBanner.uninstall".loc, role: .destructive) {
                Task { await performUninstall() }
            }
            Button("lc.common.cancel".loc, role: .cancel) {}
        } message: {
            Text("lc.appBanner.confirmUninstallMsg %@".localizeWithFormat(displayNameForAlert))
        }
        .confirmationDialog(
            "lc.appBanner.deleteDataTitle".loc,
            isPresented: Binding(
                get: { uninstallStep == 2 },
                set: { if !$0 && uninstallStep == 2 { uninstallStep = 0 } }
            ),
            titleVisibility: .visible
        ) {
            Button("lc.common.delete".loc, role: .destructive) {
                Task { await deleteApp(removeData: true) }
            }
            Button("lc.common.no".loc, role: .cancel) {
                Task { await deleteApp(removeData: false) }
            }
        } message: {
            Text("lc.appBanner.deleteDataMsg %@".localizeWithFormat(displayNameForAlert))
        }
    }

    private var displayNameForAlert: String {
        model.appInfo.displayName() ?? model.displayName
    }

    // MARK: - Pieces

    private var iconView: some View {
        Image(uiImage: icon)
            .resizable()
            .scaledToFill()
            .frame(width: 62, height: 62)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
            }
            .overlay(alignment: .center) {
                if model.isSigningInProgress {
                    ZStack {
                        Color.black.opacity(0.3)
                        ZStack {
                            Circle()
                                .stroke(Color.white.opacity(0.3), lineWidth: 3)
                            Circle()
                                .trim(from: 0, to: max(model.signProgress, 0.02))
                                .stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                        }
                        .frame(width: 34, height: 34)
                    }
                    .frame(width: 62, height: 62)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
    }

    @ViewBuilder
    private var badgeRow: some View {
        HStack(spacing: 3) {
            if model.uiIsShared {
                gridBadge(symbol: "arrowshape.turn.up.left.fill", color: Color("BadgeColor"))
            }
            if model.uiIsJITNeeded && !model.uiIs32bit {
                gridBadge(symbol: "bolt.fill", color: Color("JITBadgeColor"))
            }
            if model.uiIs32bit {
                gridBadge(text: "32", color: Color("32BitBadgeColor"))
            }
            if model.uiIsLocked && !model.uiIsHidden {
                gridBadge(symbol: "lock.fill", color: Color("BadgeColor"))
            }
        }
    }

    @ViewBuilder
    private var statusOverlay: some View {
        if model.isSigningInProgress {
            Text("\(Int(model.signProgress * 100))%")
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                .foregroundStyle(.secondary)
        } else if model.isAppRunning {
            Circle()
                .fill(Color.green)
                .frame(width: 7, height: 7)
                .overlay(Circle().strokeBorder(Color.green.opacity(0.35), lineWidth: 3))
        } else {
            Image(systemName: "play.circle.fill")
                .font(.system(size: 15))
                .foregroundStyle(Color.accentColor)
                .symbolRenderingMode(.hierarchical)
        }
    }

    private func gridBadge(symbol: String, color: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 7, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 14, height: 14)
            .background(Circle().fill(color))
            .overlay(Circle().strokeBorder(Color.black.opacity(0.15), lineWidth: 0.5))
    }

    private func gridBadge(text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 8, weight: .heavy))
            .foregroundStyle(.white)
            .frame(minWidth: 14, minHeight: 14)
            .padding(.horizontal, 2)
            .background(Capsule().fill(color))
            .overlay(Capsule().strokeBorder(Color.black.opacity(0.15), lineWidth: 0.5))
    }

    // MARK: - Actions

    private func openSettings() {
        delegate.openNavigationView(view: AnyView(LCAppSettingsView(model: model)))
    }

    private func run() async {
        if #available(iOS 16.0, *),
           let currentDataFolder = model.uiSelectedContainer?.folderName,
           MultitaskManager.isUsing(container: currentDataFolder) {
            var found = false
            if #available(iOS 16.1, *) {
                found = MultitaskWindowManager.openExistingAppWindow(dataUUID: currentDataFolder)
            }
            if !found {
                found = MultitaskDockManager.shared.bringMultitaskViewToFront(uuid: currentDataFolder)
            }
            if found {
                return
            }
        }

        if model.appInfo.isLocked && !DataManager.shared.model.isHiddenAppUnlocked {
            do {
                if !(try await LCUtils.authenticateUser()) {
                    return
                }
            } catch {
                errorInfo = error.localizedDescription
                errorShow = true
                return
            }
        }

        do {
            try await model.runApp(multitask: nil)
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
        }
    }

    private func performUninstall() async {
        if model.appInfo.containers.isEmpty {
            await deleteApp(removeData: false)
        } else {
            uninstallStep = 2
        }
    }

    private func deleteApp(removeData: Bool) async {
        let appInfo = model.appInfo
        do {
            guard let bundlePath = appInfo.bundlePath() else {
                throw CocoaError(.fileNoSuchFile)
            }
            try FileManager.default.removeItem(atPath: bundlePath)
            delegate.removeApp(app: model)

            if removeData {
                for container in appInfo.containers {
                    let dataUUID = container.folderName
                    try FileManager.default.removeItem(atPath: LCPath.dataPath.appendingPathComponent(dataUUID).path)
                    LCUtils.removeAppKeychain(dataUUID: dataUUID)
                    DataManager.shared.model.appDataFolderNames.removeAll { $0 == dataUUID }
                }
            }
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
        }
    }
}

/// Placeholder shown for locked hidden apps while grid layout is active.
struct LCAppGridSkeletonCell: View {
    var body: some View {
        VStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.gray.opacity(0.25))
                .frame(width: 62, height: 62)
                .padding(.bottom, 6)
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.gray.opacity(0.25))
                .frame(width: 64, height: 10)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}
