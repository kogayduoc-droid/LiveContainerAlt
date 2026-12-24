//
//  LCSpringBoardView.swift
//  LiveContainerSwiftUI
//
//  SpringBoard-style home screen: paged app icons, dock, Spotlight search
//  and long-press context menu. Replaces LCAppListView as the Apps tab when
//  UI style = SpringBoard (Settings → Interface).
//

import Foundation
import SwiftUI
import UIKit

// MARK: - Shared helpers for the reworked UIs (SpringBoard / Dashboard / Pro)

func lcTopViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let active = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    var top = active?.keyWindow?.rootViewController
    while let presented = top?.presentedViewController {
        top = presented
    }
    return top
}

func lcConfirm(title: String, message: String, confirmTitle: String, cancelTitle: String) async -> Bool {
    guard let vc = lcTopViewController() else { return false }
    return await vc.presentConfirmation(
        title: title,
        message: message,
        confirmTitle: confirmTitle,
        cancelTitle: cancelTitle
    ) ?? false
}

func lcShowError(_ message: String) {
    lcTopViewController()?.showError(message)
}

/// Two-step uninstall (confirm → optionally delete data), shared by the new UIs.
@MainActor
func lcUninstallApp(_ model: LCAppModel) async {
    let appInfo = model.appInfo
    let displayName = appInfo.displayName() ?? model.displayName

    let shouldUninstall = await lcConfirm(
        title: "lc.appBanner.confirmUninstallTitle".loc,
        message: "lc.appBanner.confirmUninstallMsg %@".localizeWithFormat(displayName),
        confirmTitle: "lc.appBanner.uninstall".loc,
        cancelTitle: "lc.common.cancel".loc
    )
    guard shouldUninstall else { return }

    var shouldRemoveAppFolders = false
    let containers = appInfo.containers
    if !containers.isEmpty {
        shouldRemoveAppFolders = await lcConfirm(
            title: "lc.appBanner.deleteDataTitle".loc,
            message: "lc.appBanner.deleteDataMsg %@".localizeWithFormat(displayName),
            confirmTitle: "lc.common.delete".loc,
            cancelTitle: "lc.common.no".loc
        )
    }

    do {
        guard let bundlePath = appInfo.bundlePath() else {
            throw CocoaError(.fileNoSuchFile)
        }
        let fileManager = FileManager.default
        try fileManager.removeItem(atPath: bundlePath)

        let sharedModel = DataManager.shared.model
        DispatchQueue.main.async {
            sharedModel.apps.removeAll { $0 == model }
            sharedModel.hiddenApps.removeAll { $0 == model }
        }

        if shouldRemoveAppFolders {
            for container in containers {
                let dataUUID = container.folderName
                try fileManager.removeItem(at: LCPath.dataPath.appendingPathComponent(dataUUID))
                LCUtils.removeAppKeychain(dataUUID: dataUUID)
                sharedModel.appDataFolderNames.removeAll { $0 == dataUUID }
            }
        }
    } catch {
        lcShowError(error.localizedDescription)
    }
}

// MARK: - SpringBoard

struct LCSpringBoardView: View {
    @EnvironmentObject private var sharedModel: SharedModel
    @ObservedObject private var sortManager = LCAppSortManager.shared

    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var darkModeIcon = false

    @State private var page = 0
    @State private var spotlightShow = false
    @State private var searchText = ""
    @State private var navigateTo: AnyView?
    @State private var isNavigationActive = false

    private let iconColumns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]

    private var apps: [LCAppModel] { sortManager.sortedApps }
    private var hiddenApps: [LCAppModel] { sortManager.sortedHiddenApps }

    /// Up to 20 icons per page, plus one trailing page for hidden apps / lock.
    private var pages: [[LCAppModel]] {
        let chunks = stride(from: 0, to: apps.count, by: 20).map {
            Array(apps[$0..<min($0 + 20, apps.count)])
        }
        return chunks.isEmpty ? [[]] : chunks
    }
    private var pageCount: Int { pages.count + 1 }

    private var spotlightResults: [LCAppModel] {
        let q = searchText.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        return apps.filter {
            $0.appInfo.displayName().localizedCaseInsensitiveContains(q) ||
            ($0.appInfo.bundleIdentifier() ?? "").localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        NavigationView {
            ZStack {
                spWallpaper

                VStack(spacing: 0) {
                    searchPill

                    TabView(selection: $page) {
                        ForEach(0..<pageCount, id: \.self) { index in
                            Group {
                                if index < pages.count {
                                    spIconPage(pages[index])
                                } else {
                                    hiddenPage
                                }
                            }
                            .tag(index)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))

                    pageDots
                    dock
                }

                if spotlightShow {
                    spotlightOverlay
                }
            }
            .background(
                NavigationLink(destination: navigateTo, isActive: $isNavigationActive) {
                    EmptyView()
                }
                .hidden()
            )
            .navigationBarHidden(true)
        }
        .navigationViewStyle(.stack)
    }

    // MARK: chrome

    private var spWallpaper: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.10, green: 0.08, blue: 0.30), Color(red: 0.04, green: 0.04, blue: 0.13)],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [Color(red: 0.30, green: 0.40, blue: 0.98).opacity(0.55), .clear],
                center: .topLeading,
                startRadius: 0,
                endRadius: 440
            )
            RadialGradient(
                colors: [Color(red: 0.93, green: 0.30, blue: 0.62).opacity(0.45), .clear],
                center: .topTrailing,
                startRadius: 0,
                endRadius: 420
            )
            RadialGradient(
                colors: [Color(red: 0.18, green: 0.76, blue: 0.70).opacity(0.42), .clear],
                center: .bottom,
                startRadius: 0,
                endRadius: 520
            )
        }
        .ignoresSafeArea()
    }

    private var searchPill: some View {
        Button {
            spotlightShow = true
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .semibold))
                Text("Spotlight")
                    .font(.system(size: 15))
            }
            .foregroundColor(.white.opacity(0.75))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial, in: Capsule())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 64)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }

    private var pageDots: some View {
        HStack(spacing: 7) {
            ForEach(0..<pageCount, id: \.self) { index in
                Circle()
                    .fill(index == page ? Color.white : Color.white.opacity(0.35))
                    .frame(width: 6.5, height: 6.5)
                    .onTapGesture {
                        withAnimation { page = index }
                    }
            }
        }
        .padding(.vertical, 8)
    }

    private var dock: some View {
        HStack(spacing: 24) {
            ForEach(Array(apps.prefix(4)), id: \.self) { app in
                dockIcon(app)
            }
            if apps.count < 4 {
                ForEach(0..<(4 - apps.count), id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                        .frame(width: 60, height: 60)
                }
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    // MARK: pages

    @ViewBuilder
    private func spIconPage(_ chunk: [LCAppModel]) -> some View {
        ScrollView {
            if chunk.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "plus.app")
                        .font(.system(size: 44, weight: .light))
                    Text("No apps yet")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Install IPAs from Sources or the ↗ button")
                        .font(.system(size: 12))
                        .opacity(0.7)
                        .multilineTextAlignment(.center)
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.top, 120)
                .padding(.horizontal, 40)
            } else {
                LazyVGrid(columns: iconColumns, spacing: 18) {
                    ForEach(chunk, id: \.self) { app in
                        spIcon(app)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 10)
            }
        }
    }

    private var hiddenPage: some View {
        ScrollView {
            VStack(spacing: 16) {
                if sharedModel.isHiddenAppUnlocked {
                    if hiddenApps.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "eye.slash")
                                .font(.system(size: 40, weight: .light))
                            Text("No hidden apps")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundColor(.white.opacity(0.8))
                        .padding(.top, 120)
                    } else {
                        LazyVGrid(columns: iconColumns, spacing: 18) {
                            ForEach(hiddenApps, id: \.self) { app in
                                spIcon(app)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                    }
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 44))
                        Text("Hidden Apps")
                            .font(.system(size: 17, weight: .bold))
                        Text("Authenticate to show hidden apps")
                            .font(.system(size: 13))
                            .opacity(0.75)
                        Button {
                            Task { await unlockHidden() }
                        } label: {
                            Text("Unlock")
                                .font(.system(size: 15, weight: .semibold))
                                .padding(.horizontal, 26)
                                .padding(.vertical, 10)
                                .background(Color.white.opacity(0.22), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .foregroundColor(.white)
                    .padding(.top, 130)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 16)
        }
    }

    // MARK: icons

    private func spIcon(_ model: LCAppModel) -> some View {
        VStack(spacing: 5) {
            Image(uiImage: model.appInfo.iconIsDarkIcon(darkModeIcon) ?? UIImage())
                .resizable()
                .scaledToFill()
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.2), lineWidth: 0.5)
                }
                .overlay(alignment: .topTrailing) {
                    iconBadges(model)
                        .offset(x: 5, y: -6)
                }
            Text(model.appInfo.displayName() ?? model.displayName)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(.white)
                .lineLimit(1)
                .shadow(color: .black.opacity(0.75), radius: 2, y: 1)
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            openSettings(model)
        }
        .onTapGesture {
            run(model)
        }
        .contextMenu {
            Button {
                run(model)
            } label: {
                Label("lc.appBanner.run".loc, systemImage: "play.fill")
            }
            Button {
                run(model, multitask: true)
            } label: {
                Label("lc.appBanner.multitask".loc, systemImage: "rectangle.on.rectangle")
            }
            Button {
                openSettings(model)
            } label: {
                Label("lc.tabView.settings".loc, systemImage: "gearshape")
            }
            Button {
                openDataFolder(model)
            } label: {
                Label("lc.appBanner.openDataFolder".loc, systemImage: "folder")
            }
            Button(role: .destructive) {
                Task { await lcUninstallApp(model) }
            } label: {
                Label("lc.appBanner.uninstall".loc, systemImage: "trash")
            }
        }
    }

    private func dockIcon(_ model: LCAppModel) -> some View {
        Image(uiImage: model.appInfo.iconIsDarkIcon(darkModeIcon) ?? UIImage())
            .resizable()
            .scaledToFill()
            .frame(width: 60, height: 60)
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(alignment: .topTrailing) {
                iconBadges(model)
                    .offset(x: 4, y: -5)
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                openSettings(model)
            }
            .onTapGesture {
                run(model)
            }
            .contextMenu {
                Button {
                    run(model)
                } label: {
                    Label("lc.appBanner.run".loc, systemImage: "play.fill")
                }
                Button {
                    openSettings(model)
                } label: {
                    Label("lc.tabView.settings".loc, systemImage: "gearshape")
                }
            }
    }

    @ViewBuilder
    private func iconBadges(_ model: LCAppModel) -> some View {
        HStack(spacing: 2) {
            if model.appInfo.isLocked {
                badgeCircle("🔒", color: Color(red: 0.96, green: 0.62, blue: 0.15))
            }
            if model.uiIsJITNeeded && !model.uiIs32bit {
                badgeCircle("⚡", color: Color(red: 0.55, green: 0.35, blue: 0.96))
            }
            if model.uiIs32bit {
                Text("32")
                    .font(.system(size: 8, weight: .black))
                    .foregroundColor(.white)
                    .frame(width: 15, height: 15)
                    .background(Color(red: 0.23, green: 0.51, blue: 0.96), in: Circle())
            }
        }
    }

    private func badgeCircle(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 8))
            .frame(width: 15, height: 15)
            .background(color, in: Circle())
    }

    // MARK: spotlight

    private var spotlightOverlay: some View {
        VStack(spacing: 12) {
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white.opacity(0.7))
                TextField("Search apps…", text: $searchText)
                    .foregroundColor(.white)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                Button {
                    spotlightShow = false
                    searchText = ""
                } label: {
                    Text("Cancel")
                        .font(.system(size: 15))
                        .foregroundColor(.white.opacity(0.7))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            ScrollView {
                VStack(spacing: 9) {
                    ForEach(spotlightResults, id: \.self) { app in
                        HStack(spacing: 12) {
                            Image(uiImage: app.appInfo.iconIsDarkIcon(darkModeIcon) ?? UIImage())
                                .resizable()
                                .scaledToFill()
                                .frame(width: 40, height: 40)
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(app.appInfo.displayName() ?? app.displayName)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(.white)
                                Text(app.appInfo.bundleIdentifier() ?? "")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(.white.opacity(0.55))
                            }
                            Spacer()
                            Button {
                                run(app)
                            } label: {
                                Text("Run")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(Color(red: 0.12, green: 0.42, blue: 0.95), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            run(app)
                        }
                    }

                    if !searchText.isEmpty && spotlightResults.isEmpty {
                        Text("No results for “\(searchText)”")
                            .font(.system(size: 13.5))
                            .foregroundColor(.white.opacity(0.55))
                            .padding(.top, 30)
                    }
                }
                .padding(.horizontal, 2)
            }

            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .background(Color.black.opacity(0.55).ignoresSafeArea())
    }

    // MARK: actions

    private func run(_ model: LCAppModel, multitask: Bool? = nil) {
        Task {
            if model.appInfo.isLocked && !sharedModel.isHiddenAppUnlocked {
                do {
                    if !(try await LCUtils.authenticateUser()) {
                        return
                    }
                } catch {
                    lcShowError(error.localizedDescription)
                    return
                }
            }
            do {
                try await model.runApp(multitask: multitask)
            } catch {
                lcShowError(error.localizedDescription)
            }
        }
    }

    private func unlockHidden() async {
        do {
            if try await LCUtils.authenticateUser() {
                sharedModel.isHiddenAppUnlocked = true
            }
        } catch {
            lcShowError(error.localizedDescription)
        }
    }

    private func openSettings(_ model: LCAppModel) {
        navigateTo = AnyView(LCAppSettingsView(model: model))
        isNavigationActive = true
    }

    private func openDataFolder(_ model: LCAppModel) {
        guard let folderName = model.uiSelectedContainer?.folderName,
              let url = URL(string: "shareddocuments://\(LCPath.dataPath.path)/\(folderName)") else {
            return
        }
        UIApplication.shared.open(url)
    }
}
