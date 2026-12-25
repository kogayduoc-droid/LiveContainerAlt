//
//  LCSpringBoardView.swift
//  LiveContainerSwiftUI
//
//  iOS 18 Home Screen (SpringBoard) rework: full-bleed Light/Dark wallpaper,
//  iOS 18 icon styles (Light / Dark / Tinted), Large Icons mode, jiggle edit
//  mode, container count badges & launch container picker, Spotlight search,
//  floating frosted-glass Dock, IPA installer, and sheet access to Sources,
//  Tweaks, and Settings.
//

import AVFoundation
import Foundation
import ImageIO
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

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

// MARK: - iOS 18 Accent Palette

enum LCiOS18Accent: String, CaseIterable, Identifiable {
    case cobalt, indigo, emerald, rose, graphite

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .cobalt:   return Color(red: 10/255, green: 132/255, blue: 255/255)
        case .indigo:   return Color(red: 94/255, green: 92/255, blue: 230/255)
        case .emerald:  return Color(red: 48/255, green: 209/255, blue: 88/255)
        case .rose:     return Color(red: 255/255, green: 55/255, blue: 95/255)
        case .graphite: return Color(red: 142/255, green: 142/255, blue: 147/255)
        }
    }
}

// MARK: - iOS 18 Home Screen (SpringBoard)

struct LCSpringBoardView: View {
    enum ActiveSheet: Identifiable {
        case settings
        case customize
        case sources
        case tweaks
        case appSettings(LCAppModel)

        var id: String {
            switch self {
            case .settings: return "settings"
            case .customize: return "customize"
            case .sources: return "sources"
            case .tweaks: return "tweaks"
            case .appSettings(let app): return "app-\(app.appInfo.relativeBundlePath ?? app.displayName)"
            }
        }
    }

    @EnvironmentObject private var sharedModel: SharedModel
    @EnvironmentObject private var downloadHelper: DownloadHelper
    @ObservedObject private var sortManager = LCAppSortManager.shared
    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    // iOS 18 Home Screen settings (shared with LCSettingsView)
    @AppStorage("LCiOS18Theme", store: LCUtils.appGroupUserDefault) private var themeSetting: String = "system"
    @AppStorage("LCiOS18IconStyle", store: LCUtils.appGroupUserDefault) private var iconStyle: String = "light"
    @AppStorage("LCiOS18Accent", store: LCUtils.appGroupUserDefault) private var accentKey: String = "cobalt"
    @AppStorage("LCiOS18LargeIcons", store: LCUtils.appGroupUserDefault) private var largeIcons: Bool = false
    @AppStorage("LCiOS18DimWallpaper", store: LCUtils.appGroupUserDefault) private var dimWallpaper: Bool = false
    @AppStorage("LCiOS18ShowSearchBar", store: LCUtils.appGroupUserDefault) private var showSearchBar: Bool = true
    @AppStorage("LCiOS18OpenAsPopup", store: LCUtils.appGroupUserDefault) private var openAsPopup: Bool = false
    @AppStorage("LCiOS18AskContainerOnLaunch", store: LCUtils.appGroupUserDefault) private var askContainerOnLaunch: Bool = true
    @AppStorage("LCiOS18WallpaperType", store: LCUtils.appGroupUserDefault) private var wallpaperType: String = "default"
    @AppStorage("LCiOS18WallpaperFile", store: LCUtils.appGroupUserDefault) private var wallpaperFile: String = ""
    @AppStorage("LCiOS18WallpaperVersion", store: LCUtils.appGroupUserDefault) private var wallpaperVersion: Int = 0

    @State private var page = 0
    @State private var isEditing = false
    @State private var jigglePhase = false
    @State private var spotlightShow = false
    @State private var searchText = ""
    @State private var activeSheet: ActiveSheet?

    // Container picker on launch
    @State private var containerPickerApp: LCAppModel?
    @State private var containerPickerShow = false

    // IPA installation
    @State private var choosingIPA = false
    @State private var installProgressVisible = false
    @State private var installProgressPercentage: Float = 0.0
    @State private var installObserver: NSKeyValueObservation?
    @State private var installOptions: [AppReplaceOption] = []
    @StateObject private var installReplaceAlert = AlertHelper<AppReplaceOption>()
    @StateObject private var installUrlInput = InputHelper()

    // Toast feedback
    @State private var toastMessage: String?

    private var isDark: Bool {
        switch themeSetting {
        case "dark": return true
        case "light": return false
        default: return systemColorScheme == .dark
        }
    }

    private var preferredScheme: ColorScheme? {
        switch themeSetting {
        case "dark": return .dark
        case "light": return .light
        default: return nil
        }
    }

    private var accentColor: Color {
        (LCiOS18Accent(rawValue: accentKey) ?? .cobalt).color
    }

    private var useDarkLabels: Bool {
        !isDark && !dimWallpaper
    }

    private var isWideLayout: Bool {
        horizontalSizeClass == .regular
    }

    private var columnCount: Int {
        if isWideLayout {
            return largeIcons ? 5 : 6
        } else {
            return largeIcons ? 3 : 4
        }
    }

    private var iconColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: isWideLayout ? 20 : 12), count: columnCount)
    }

    private var iconDimension: CGFloat {
        if largeIcons {
            return isWideLayout ? 80 : 72
        } else {
            return isWideLayout ? 68 : 62
        }
    }

    private var apps: [LCAppModel] { sortManager.sortedApps }
    private var hiddenApps: [LCAppModel] { sortManager.sortedHiddenApps }

    private var itemsPerPage: Int {
        if isWideLayout {
            return largeIcons ? 20 : 24
        } else {
            return largeIcons ? 15 : 20
        }
    }

    /// Paged user apps, plus a trailing hidden-apps vault page.
    private var appPages: [[LCAppModel]] {
        let perPage = max(itemsPerPage - 3, 12)
        let chunks = stride(from: 0, to: apps.count, by: perPage).map {
            Array(apps[$0..<min($0 + perPage, apps.count)])
        }
        return chunks.isEmpty ? [[]] : chunks
    }

    private var pageCount: Int { appPages.count + 1 }

    private var spotlightResults: [LCAppModel] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return apps }
        return apps.filter {
            ($0.appInfo.displayName() ?? $0.displayName).localizedCaseInsensitiveContains(q) ||
            ($0.appInfo.bundleIdentifier() ?? "").localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        ZStack {
            wallpaperLayer

            VStack(spacing: 0) {
                topBar

                TabView(selection: $page) {
                    ForEach(0..<pageCount, id: \.self) { index in
                        Group {
                            if index < appPages.count {
                                homeGridPage(appPages[index], isLastAppPage: index == appPages.count - 1)
                            } else {
                                hiddenPage
                            }
                        }
                        .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                bottomArea
            }

            if spotlightShow {
                spotlightOverlay
                    .transition(.opacity)
            }

            if let toastMessage {
                VStack {
                    Text(toastMessage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.primary)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .background(.ultraThinMaterial, in: Capsule())
                        .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
                        .padding(.top, 10)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(90)
            }
        }
        .accentColor(accentColor)
        .preferredColorScheme(preferredScheme)
        .sheet(item: $activeSheet) { sheet in
            sheetContent(for: sheet)
                .accentColor(accentColor)
                .preferredColorScheme(preferredScheme)
        }
        .confirmationDialog(
            containerPickerApp?.appInfo.displayName() ?? containerPickerApp?.displayName ?? "",
            isPresented: $containerPickerShow,
            titleVisibility: .visible
        ) {
            if let app = containerPickerApp {
                ForEach(app.uiContainers, id: \.folderName) { container in
                    let isDefault = container.folderName == app.uiDefaultDataFolder
                    Button(isDefault ? "\(container.name) (Default)" : container.name) {
                        app.uiSelectedContainer = container
                        app.appInfo.dataUUID = container.folderName
                        app.uiDefaultDataFolder = container.folderName
                        performLaunch(app, containerFolderName: container.folderName)
                    }
                }
                Button("lc.common.cancel".loc, role: .cancel) {}
            }
        } message: {
            Text("Choose a data container to launch.")
        }
        .betterFileImporter(isPresented: $choosingIPA, types: [.ipa, .tipa], multiple: false, callback: { fileUrls in
            if let first = fileUrls.first {
                Task { await startInstallApp(first) }
            }
        }, onDismiss: {
            choosingIPA = false
        })
        .textFieldAlert(
            isPresented: $installUrlInput.show,
            title: "lc.appList.installUrlInputTip".loc,
            text: $installUrlInput.initVal,
            placeholder: "https://",
            action: { newText in
                installUrlInput.close(result: newText)
            },
            actionCancel: { _ in
                installUrlInput.close(result: nil)
            }
        )
        .confirmationDialog("lc.appList.installation".loc, isPresented: $installReplaceAlert.show, titleVisibility: .visible) {
            ForEach(installOptions, id: \.self) { option in
                Button(option.isReplace ? option.nameOfFolderToInstall : "lc.appList.installAsNew".loc) {
                    installReplaceAlert.close(result: option)
                }
            }
            Button("lc.appList.abortInstallation".loc, role: .cancel) {
                installReplaceAlert.close(result: nil)
            }
        } message: {
            Text("lc.appList.installReplaceTip".loc)
        }
        .onChange(of: isEditing) { editing in
            if editing {
                withAnimation(.easeInOut(duration: 0.14).repeatForever(autoreverses: true)) {
                    jigglePhase = true
                }
            } else {
                withAnimation(.easeOut(duration: 0.12)) {
                    jigglePhase = false
                }
            }
        }
        .onChange(of: sharedModel.selectedTab) { tab in
            switch tab {
            case .sources:
                if sharedModel.multiLCStatus != 2 {
                    activeSheet = .sources
                }
            case .tweaks:
                if sharedModel.multiLCStatus != 2 {
                    activeSheet = .tweaks
                }
            case .settings:
                activeSheet = .settings
            case .apps:
                break
            }
        }
        .onChange(of: sharedModel.deepLink) { url in
            guard let url else { return }
            handleDeepLink(url)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.InstallAppNotification)) { obj in
            if let dict = obj.object as? [String: Any], let installUrl = dict["url"] as? URL {
                activeSheet = nil
                Task { await installFromUrl(urlStr: installUrl.absoluteString) }
            }
        }
    }

    // MARK: - Wallpaper

    private var wallpaperLayer: some View {
        let customURL = LCWallpaperManager.currentWallpaperURL(filename: wallpaperFile)

        return ZStack {
            LinearGradient(
                colors: isDark
                    ? [Color(red: 0.05, green: 0.08, blue: 0.20), Color(red: 0.01, green: 0.02, blue: 0.08)]
                    : [Color(red: 0.73, green: 0.90, blue: 0.99), Color(red: 0.89, green: 0.91, blue: 0.94)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            GeometryReader { geo in
                Group {
                    if wallpaperType == "video", let customURL {
                        LCVideoWallpaperView(url: customURL)
                            .id("video-\(wallpaperVersion)-\(wallpaperFile)")
                    } else if wallpaperType == "gif", let customURL {
                        LCAnimatedGIFWallpaperView(url: customURL)
                            .id("gif-\(wallpaperVersion)-\(wallpaperFile)")
                    } else if wallpaperType == "image", let customURL, let uiImg = UIImage(contentsOfFile: customURL.path) {
                        Image(uiImage: uiImg)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Image(isDark ? "LCWallpaperDark" : "LCWallpaperLight")
                            .resizable()
                            .scaledToFill()
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
            }

            Color.black
                .opacity(dimWallpaper ? 0.48 : 0.14)
                .animation(.easeInOut(duration: 0.3), value: dimWallpaper)
        }
        .ignoresSafeArea()
    }

    // MARK: - Top Bar (Edit Mode & Install Progress)

    @ViewBuilder
    private var topBar: some View {
        if isEditing || installProgressVisible {
            HStack(spacing: 12) {
                if isEditing {
                    Text("Editing Home Screen")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(useDarkLabels ? Color(red: 15/255, green: 23/255, blue: 42/255) : .white)
                        .shadow(color: useDarkLabels ? .clear : .black.opacity(0.35), radius: 2, y: 1)

                    Spacer()

                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            isEditing = false
                        }
                    } label: {
                        Text("Done")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(useDarkLabels ? Color(red: 15/255, green: 23/255, blue: 42/255) : .white)
                            .padding(.horizontal, 16)
                            .frame(height: 32)
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay {
                                Capsule()
                                    .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5)
                            }
                    }
                    .buttonStyle(.plain)
                } else if installProgressVisible {
                    HStack(spacing: 10) {
                        ProgressView()
                            .scaleEffect(0.85)
                        Text("Installing IPA… \(Int(installProgressPercentage * 100))%")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.primary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay {
                        Capsule()
                            .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.5)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 4)
            .transition(.opacity)
        }
    }

    // MARK: - Home Grid Page

    private func homeGridPage(_ chunk: [LCAppModel], isLastAppPage: Bool) -> some View {
        ScrollView(showsIndicators: false) {
            LazyVGrid(columns: iconColumns, spacing: isWideLayout ? 30 : 22) {
                ForEach(Array(chunk.enumerated()), id: \.element) { idx, app in
                    appTile(app, index: idx)
                }

                if isLastAppPage && sharedModel.multiLCStatus != 2 {
                    systemTile(
                        title: "Add IPA",
                        symbol: "plus",
                        colors: [Color(red: 56/255, green: 189/255, blue: 248/255), Color(red: 0/255, green: 122/255, blue: 255/255)],
                        index: chunk.count
                    ) {
                        choosingIPA = true
                    }
                    .contextMenu {
                        Button {
                            choosingIPA = true
                        } label: {
                            Label("lc.appList.installFromIpa".loc, systemImage: "doc.badge.plus")
                        }
                        Button {
                            Task { await startInstallFromUrl() }
                        } label: {
                            Label("lc.appList.installFromUrl".loc, systemImage: "link.badge.plus")
                        }
                    }

                    systemTile(
                        title: "lc.tabView.sources".loc,
                        symbol: "books.vertical.fill",
                        colors: [Color(red: 99/255, green: 102/255, blue: 241/255), Color(red: 79/255, green: 70/255, blue: 229/255)],
                        index: chunk.count + 1
                    ) {
                        activeSheet = .sources
                    }

                    systemTile(
                        title: "lc.tabView.tweaks".loc,
                        symbol: "wrench.and.screwdriver.fill",
                        colors: [Color(red: 251/255, green: 146/255, blue: 60/255), Color(red: 234/255, green: 88/255, blue: 12/255)],
                        index: chunk.count + 2
                    ) {
                        activeSheet = .tweaks
                    }
                }
            }
            .padding(.horizontal, isWideLayout ? 32 : 20)
            .padding(.top, 18)
            .padding(.bottom, 16)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.5) {
            if !isEditing {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                    isEditing = true
                }
            }
        }
        .onTapGesture {
            if isEditing {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                    isEditing = false
                }
            }
        }
    }

    // MARK: - Hidden Apps Page

    private var hiddenPage: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                if sharedModel.isHiddenAppUnlocked {
                    if hiddenApps.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "eye.slash")
                                .font(.system(size: 38, weight: .light))
                            Text("No Hidden Apps")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .foregroundColor(useDarkLabels ? Color(red: 15/255, green: 23/255, blue: 42/255).opacity(0.75) : .white.opacity(0.85))
                        .padding(.top, 120)
                    } else {
                        LazyVGrid(columns: iconColumns, spacing: isWideLayout ? 30 : 22) {
                            ForEach(Array(hiddenApps.enumerated()), id: \.element) { idx, app in
                                appTile(app, index: idx)
                            }
                        }
                        .padding(.horizontal, isWideLayout ? 32 : 20)
                        .padding(.top, 18)
                    }
                } else {
                    VStack(spacing: 14) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 36, weight: .medium))
                        Text("Hidden Apps")
                            .font(.system(size: 18, weight: .semibold))
                        Text("Authenticate to view hidden apps")
                            .font(.system(size: 13))
                            .opacity(0.75)
                        Button {
                            Task { await unlockHidden() }
                        } label: {
                            Text("Unlock")
                                .font(.system(size: 15, weight: .semibold))
                                .padding(.horizontal, 26)
                                .padding(.vertical, 10)
                                .background(.ultraThinMaterial, in: Capsule())
                                .overlay {
                                    Capsule()
                                        .strokeBorder(Color.white.opacity(0.32), lineWidth: 0.5)
                                }
                        }
                        .buttonStyle(.plain)
                    }
                    .foregroundColor(useDarkLabels ? Color(red: 15/255, green: 23/255, blue: 42/255) : .white)
                    .padding(28)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.5)
                    }
                    .padding(.top, 110)
                }
            }
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 16)
        }
    }

    // MARK: - App & System Tiles

    private func appTile(_ model: LCAppModel, index: Int) -> some View {
        let jiggleAngle: Double = isEditing ? (index.isMultiple(of: 2) ? (jigglePhase ? 1.4 : -1.3) : (jigglePhase ? -1.4 : 1.3)) : 0

        return VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                styledAppIcon(model, size: iconDimension)

                if !isEditing && model.uiContainers.count > 1 {
                    Text("\(model.uiContainers.count)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(Color(red: 1, green: 59/255, blue: 48/255), in: Capsule())
                        .shadow(color: .black.opacity(0.28), radius: 4, y: 2)
                        .offset(x: 5, y: -5)
                } else if !isEditing && (model.appInfo.isLocked || model.uiIsJITNeeded || model.uiIs32bit) {
                    iconStatusBadge(model)
                        .offset(x: 5, y: -5)
                }
            }
            .overlay(alignment: .topLeading) {
                if isEditing {
                    Button {
                        Task { await lcUninstallApp(model) }
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.black.opacity(0.85))
                            .frame(width: 24, height: 24)
                            .background(Color.white.opacity(0.9), in: Circle())
                            .shadow(color: .black.opacity(0.28), radius: 5, y: 2)
                    }
                    .buttonStyle(.plain)
                    .offset(x: -7, y: -7)
                }
            }

            if !largeIcons {
                Text(model.appInfo.displayName() ?? model.displayName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(useDarkLabels ? Color(red: 15/255, green: 23/255, blue: 42/255) : .white)
                    .lineLimit(1)
                    .shadow(color: useDarkLabels ? .clear : .black.opacity(0.45), radius: 3, y: 1)
            }
        }
        .frame(width: iconDimension + 16)
        .rotationEffect(.degrees(jiggleAngle))
        .contentShape(Rectangle())
        .onTapGesture {
            if isEditing {
                activeSheet = .appSettings(model)
            } else {
                handleAppTap(model)
            }
        }
        .contextMenu {
            Button {
                handleAppTap(model, skipContainerPicker: true)
            } label: {
                Label("lc.appBanner.run".loc, systemImage: "play.fill")
            }
            if #available(iOS 16.1, *) {
                Button {
                    performLaunch(model, multitaskOverride: true)
                } label: {
                    Label("lc.appBanner.multitask".loc, systemImage: "rectangle.on.rectangle")
                }
            }
            Button {
                activeSheet = .appSettings(model)
            } label: {
                Label("lc.tabView.settings".loc, systemImage: "gearshape")
            }
            Button {
                openDataFolder(model)
            } label: {
                Label("lc.appBanner.openDataFolder".loc, systemImage: "folder")
            }
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                    isEditing = true
                }
            } label: {
                Label("Edit Home Screen", systemImage: "square.grid.2x2")
            }
            Divider()
            Button(role: .destructive) {
                Task { await lcUninstallApp(model) }
            } label: {
                Label("lc.appBanner.uninstall".loc, systemImage: "trash")
            }
        }
    }

    private func systemTile(
        title: String,
        symbol: String,
        colors: [Color],
        index: Int,
        action: @escaping () -> Void
    ) -> some View {
        let jiggleAngle: Double = isEditing ? (index.isMultiple(of: 2) ? (jigglePhase ? 1.4 : -1.3) : (jigglePhase ? -1.4 : 1.3)) : 0
        let radius = iconDimension * 0.225

        return Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(
                            iconStyle == "tinted"
                            ? LinearGradient(colors: [Color(white: 0.22), Color(white: 0.12)], startPoint: .topLeading, endPoint: .bottomTrailing)
                            : LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                    Image(systemName: symbol)
                        .font(.system(size: iconDimension * 0.42, weight: .medium))
                        .foregroundColor(iconStyle == "tinted" ? accentColor : .white)
                }
                .frame(width: iconDimension, height: iconDimension)
                .overlay {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.5)
                }
                .shadow(color: .black.opacity(0.36), radius: 10, y: 5)

                if !largeIcons {
                    Text(title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(useDarkLabels ? Color(red: 15/255, green: 23/255, blue: 42/255) : .white)
                        .lineLimit(1)
                        .shadow(color: useDarkLabels ? .clear : .black.opacity(0.45), radius: 3, y: 1)
                }
            }
            .frame(width: iconDimension + 16)
            .rotationEffect(.degrees(jiggleAngle))
        }
        .buttonStyle(.plain)
    }

    private func styledAppIcon(_ model: LCAppModel, size: CGFloat) -> some View {
        let radius = size * 0.225
        let useDarkArtwork = (iconStyle == "dark")
        let uiImg = model.appInfo.iconIsDarkIcon(useDarkArtwork)

        return Group {
            if let uiImg {
                Image(uiImage: uiImg)
                    .resizable()
                    .scaledToFill()
                    .scaleEffect(1.08)
                    .brightness(iconStyle == "dark" ? -0.05 : 0)
                    .contrast(iconStyle == "dark" ? 1.06 : (iconStyle == "tinted" ? 1.2 : 1.0))
                    .saturation(iconStyle == "tinted" ? 0 : 1)
            } else {
                ZStack {
                    LinearGradient(
                        colors: [Color(red: 30/255, green: 41/255, blue: 59/255), Color(red: 15/255, green: 23/255, blue: 42/255)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Text(String((model.appInfo.displayName() ?? model.displayName).prefix(2)).uppercased())
                        .font(.system(size: size * 0.32, weight: .bold))
                        .foregroundColor(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .overlay {
            if iconStyle == "tinted" {
                accentColor
                    .opacity(0.82)
                    .blendMode(.color)
                    .allowsHitTesting(false)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .shadow(color: .black.opacity(0.35), radius: 9, y: 4)
    }

    @ViewBuilder
    private func iconStatusBadge(_ model: LCAppModel) -> some View {
        HStack(spacing: 2) {
            if model.appInfo.isLocked {
                Image(systemName: "lock.fill")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 17, height: 17)
                    .background(Color.orange, in: Circle())
            }
            if model.uiIsJITNeeded && !model.uiIs32bit {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 17, height: 17)
                    .background(Color.purple, in: Circle())
            }
            if model.uiIs32bit {
                Text("32")
                    .font(.system(size: 8, weight: .black))
                    .foregroundColor(.white)
                    .frame(width: 17, height: 17)
                    .background(Color.blue, in: Circle())
            }
        }
    }

    // MARK: - Bottom Area (Page Dots + Search Pill + Floating Glass Dock)

    private var bottomArea: some View {
        VStack(spacing: 12) {
            if showSearchBar && !isEditing {
                Button {
                    withAnimation(.easeOut(duration: 0.2)) {
                        spotlightShow = true
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text("Search")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundColor(useDarkLabels ? Color(red: 15/255, green: 23/255, blue: 42/255) : .white)
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay {
                        Capsule()
                            .strokeBorder(Color.white.opacity(0.32), lineWidth: 0.5)
                    }
                }
                .buttonStyle(.plain)
            } else if pageCount > 1 {
                HStack(spacing: 7) {
                    ForEach(0..<pageCount, id: \.self) { index in
                        Circle()
                            .fill(index == page
                                  ? (useDarkLabels ? Color(red: 15/255, green: 23/255, blue: 42/255) : Color.white)
                                  : (useDarkLabels ? Color.black.opacity(0.25) : Color.white.opacity(0.35)))
                            .frame(width: 6.5, height: 6.5)
                            .onTapGesture {
                                withAnimation { page = index }
                            }
                    }
                }
                .frame(height: 30)
            }

            dockView
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 12)
    }

    private var dockView: some View {
        let dockIconSize: CGFloat = isWideLayout ? 64 : 60
        let dockApps = Array(apps.prefix(3))

        return HStack(spacing: 18) {
            ForEach(dockApps, id: \.self) { app in
                Button {
                    handleAppTap(app)
                } label: {
                    styledAppIcon(app, size: dockIconSize)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button { handleAppTap(app, skipContainerPicker: true) } label: { Label("lc.appBanner.run".loc, systemImage: "play.fill") }
                    Button { activeSheet = .appSettings(app) } label: { Label("lc.tabView.settings".loc, systemImage: "gearshape") }
                }
            }

            // Settings gear icon in Dock (tap for Full Settings, long-press for Quick iOS 18 Customize)
            Button {
                activeSheet = .settings
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: dockIconSize * 0.225, style: .continuous)
                        .fill(
                            iconStyle == "tinted"
                            ? LinearGradient(colors: [Color(white: 0.22), Color(white: 0.12)], startPoint: .topLeading, endPoint: .bottomTrailing)
                            : LinearGradient(
                                colors: [Color(red: 199/255, green: 199/255, blue: 204/255), Color(red: 99/255, green: 99/255, blue: 102/255)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: dockIconSize * 0.44, weight: .medium))
                        .foregroundColor(iconStyle == "tinted" ? accentColor : .white)
                }
                .frame(width: dockIconSize, height: dockIconSize)
                .overlay {
                    RoundedRectangle(cornerRadius: dockIconSize * 0.225, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.5)
                }
                .shadow(color: .black.opacity(0.34), radius: 9, y: 4)
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button {
                    activeSheet = .customize
                } label: {
                    Label("Customize Home Screen", systemImage: "paintbrush")
                }
                Button {
                    activeSheet = .settings
                } label: {
                    Label("lc.tabView.settings".loc, systemImage: "gearshape")
                }
                if sharedModel.multiLCStatus != 2 {
                    Button {
                        activeSheet = .sources
                    } label: {
                        Label("lc.tabView.sources".loc, systemImage: "books.vertical")
                    }
                    Button {
                        activeSheet = .tweaks
                    } label: {
                        Label("lc.tabView.tweaks".loc, systemImage: "wrench.and.screwdriver")
                    }
                }
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.32), radius: 22, y: 10)
    }

    // MARK: - Spotlight Overlay

    private var spotlightOverlay: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color.black.opacity(0.32))
                .ignoresSafeArea()
                .onTapGesture {
                    closeSpotlight()
                }

            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white.opacity(0.75))
                        TextField("Search IPA apps…", text: $searchText)
                            .foregroundColor(.white)
                            .textInputAutocapitalization(.never)
                            .disableAutocorrection(true)
                        if !searchText.isEmpty {
                            Button {
                                searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.white.opacity(0.65))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(Color.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    Button {
                        closeSpotlight()
                    } label: {
                        Text("lc.common.cancel".loc)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .frame(height: 36)
                            .background(Color.white.opacity(0.22), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        if spotlightResults.isEmpty {
                            Text("No apps found")
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 28)
                        } else {
                            ForEach(Array(spotlightResults.enumerated()), id: \.element) { idx, app in
                                Button {
                                    closeSpotlight()
                                    handleAppTap(app)
                                } label: {
                                    HStack(spacing: 12) {
                                        styledAppIcon(app, size: 38)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(app.appInfo.displayName() ?? app.displayName)
                                                .font(.system(size: 15, weight: .semibold))
                                                .foregroundColor(.primary)
                                                .lineLimit(1)
                                            Text(app.appInfo.bundleIdentifier() ?? "")
                                                .font(.system(size: 12))
                                                .foregroundColor(.secondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(.secondary.opacity(0.6))
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 11)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if idx < spotlightResults.count - 1 {
                                    Divider()
                                        .padding(.leading, 66)
                                }
                            }
                        }
                    }
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .frame(maxHeight: 420)

                Spacer()
            }
            .frame(maxWidth: 440)
            .padding(.horizontal, 20)
            .padding(.top, 20)
        }
        .zIndex(50)
    }

    private func closeSpotlight() {
        withAnimation(.easeOut(duration: 0.18)) {
            spotlightShow = false
            searchText = ""
        }
    }

    // MARK: - Sheet Content

    @ViewBuilder
    private func sheetContent(for sheet: ActiveSheet) -> some View {
        switch sheet {
        case .settings:
            sheetHost(showDoneOverlay: true) {
                LCSettingsView()
            }
        case .customize:
            LCiOS18CustomizeSheet(onOpenFullSettings: {
                activeSheet = .settings
            })
        case .sources:
            sheetHost(showDoneOverlay: true) {
                LCSourcesView()
            }
        case .tweaks:
            sheetHost(showDoneOverlay: true) {
                LCTweaksView()
            }
        case .appSettings(let app):
            NavigationView {
                LCAppSettingsView(model: app)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Done") {
                                activeSheet = nil
                            }
                        }
                    }
            }
            .navigationViewStyle(.stack)
        }
    }

    @ViewBuilder
    private func sheetHost<Content: View>(showDoneOverlay: Bool, @ViewBuilder content: () -> Content) -> some View {
        let base = content()
            .onDisappear {
                sharedModel.selectedTab = .apps
            }
        if #available(iOS 16.0, *) {
            base.presentationDragIndicator(.visible)
        } else {
            base
        }
    }

    // MARK: - App Launch & Actions

    private func handleAppTap(_ model: LCAppModel, skipContainerPicker: Bool = false) {
        if !skipContainerPicker && askContainerOnLaunch && model.uiContainers.count > 1 {
            containerPickerApp = model
            containerPickerShow = true
            return
        }
        performLaunch(model)
    }

    private func performLaunch(
        _ model: LCAppModel,
        multitaskOverride: Bool? = nil,
        containerFolderName: String? = nil
    ) {
        let effectiveMultitask: Bool? = {
            if let multitaskOverride { return multitaskOverride }
            if openAsPopup {
                if #available(iOS 16.1, *) { return true }
            }
            return nil
        }()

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
                try await model.runApp(
                    multitask: effectiveMultitask,
                    containerFolderName: containerFolderName
                )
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

    private func openDataFolder(_ model: LCAppModel) {
        guard let folderName = model.uiSelectedContainer?.folderName,
              let url = URL(string: "shareddocuments://\(LCPath.dataPath.path)/\(folderName)") else {
            return
        }
        UIApplication.shared.open(url)
    }

    private func showToast(_ text: String) {
        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
            toastMessage = text
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            if toastMessage == text {
                withAnimation(.easeOut(duration: 0.2)) {
                    toastMessage = nil
                }
            }
        }
    }

    // MARK: - Deep Link & IPA Installer

    private func handleDeepLink(_ url: URL) {
        if url.isFileURL {
            Task { await installFromUrl(urlStr: url.absoluteString) }
            sharedModel.deepLink = nil
            return
        }
        guard let host = url.host?.lowercased() else { return }
        if host == "install" {
            if let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let ipaUrlStr = comps.queryItems?.first(where: { $0.name == "url" })?.value {
                Task { await installFromUrl(urlStr: ipaUrlStr) }
            }
            sharedModel.deepLink = nil
        }
    }

    private func startInstallFromUrl() async {
        guard let urlStr = await installUrlInput.open(), !urlStr.isEmpty else { return }
        await installFromUrl(urlStr: urlStr)
    }

    private func installFromUrl(urlStr: String) async {
        if installProgressVisible { return }
        if sharedModel.multiLCStatus == 2 {
            lcShowError("lc.appList.manageInPrimaryTip".loc)
            return
        }
        guard var installUrl = URL(string: urlStr) else {
            lcShowError("lc.appList.urlInvalidError".loc)
            return
        }

        if installUrl.isFileURL {
            let ext = installUrl.pathExtension.lowercased()
            guard ext == "ipa" || ext == "tipa" else {
                lcShowError("lc.appList.urlFileIsNotIpaError".loc)
                return
            }
            let fm = FileManager.default
            var didStartAccessing = false
            if !fm.isReadableFile(atPath: installUrl.path),
               let bookmarkData = LCUtils.appGroupUserDefault.data(forKey: "LCLaunchExtensionFileBookmark") {
                do {
                    var isStale = false
                    let resolvedURL = try URL(
                        resolvingBookmarkData: bookmarkData,
                        options: URL.BookmarkResolutionOptions(rawValue: 1 << 10),
                        relativeTo: nil,
                        bookmarkDataIsStale: &isStale
                    )
                    installUrl = resolvedURL
                    didStartAccessing = resolvedURL.startAccessingSecurityScopedResource()
                } catch {
                    lcShowError("Failed to resolve shared IPA bookmark: \(error.localizedDescription)")
                    return
                }
            }
            if !fm.isReadableFile(atPath: installUrl.path) && !didStartAccessing {
                didStartAccessing = installUrl.startAccessingSecurityScopedResource()
            }
            defer {
                if didStartAccessing {
                    installUrl.stopAccessingSecurityScopedResource()
                }
            }
            await startInstallApp(installUrl, removeOriginal: false)
            return
        }

        do {
            let fileManager = FileManager.default
            let destinationURL = fileManager.temporaryDirectory.appendingPathComponent(installUrl.lastPathComponent)
            if fileManager.fileExists(atPath: destinationURL.path) {
                try fileManager.removeItem(at: destinationURL)
            }
            try await downloadHelper.download(url: installUrl, to: destinationURL)
            if downloadHelper.cancelled {
                return
            }
            await startInstallApp(destinationURL, removeOriginal: true)
        } catch {
            lcShowError(error.localizedDescription)
        }
    }

    private func startInstallApp(_ fileUrl: URL, removeOriginal: Bool = true) async {
        do {
            await MainActor.run { installProgressVisible = true }
            try await installIpaFile(fileUrl)
            if removeOriginal {
                try? FileManager.default.removeItem(at: fileUrl)
            }
        } catch {
            await MainActor.run {
                installProgressVisible = false
                lcShowError(error.localizedDescription)
            }
        }
    }

    nonisolated private func decompress(_ path: String, _ destination: String, _ progress: Progress) async -> Int32 {
        extract(path, destination, progress)
    }

    private func installIpaFile(_ url: URL) async throws {
        let fm = FileManager()
        let installProgress = Progress.discreteProgress(totalUnitCount: 100)
        await MainActor.run {
            self.installProgressPercentage = 0.0
            self.installObserver = installProgress.observe(\.fractionCompleted) { p, _ in
                DispatchQueue.main.async {
                    self.installProgressPercentage = Float(p.fractionCompleted)
                }
            }
        }
        let decompressProgress = Progress.discreteProgress(totalUnitCount: 100)
        installProgress.addChild(decompressProgress, withPendingUnitCount: 80)

        let payloadPath = fm.temporaryDirectory.appendingPathComponent("Payload")
        if fm.fileExists(atPath: payloadPath.path) {
            try fm.removeItem(at: payloadPath)
        }

        guard await decompress(url.path, fm.temporaryDirectory.path, decompressProgress) == 0 else {
            throw "lc.appList.urlFileIsNotIpaError".loc
        }

        let payloadContents = try fm.contentsOfDirectory(atPath: payloadPath.path)
        guard let appBundleName = payloadContents.first(where: { $0.hasSuffix(".app") }) else {
            throw "lc.appList.bundleNotFondError".loc
        }

        let appFolderPath = payloadPath.appendingPathComponent(appBundleName)
        guard let newAppInfo = LCAppInfo(bundlePath: appFolderPath.path) else {
            throw "lc.appList.infoPlistCannotReadError".loc
        }

        var appRelativePath = "\(newAppInfo.bundleIdentifier()!.sanitizeNonACSII()).app"
        var outputFolder = LCPath.bundlePath.appendingPathComponent(appRelativePath)
        var appToReplace: LCAppModel? = nil

        var sameBundleIdApp = sharedModel.apps.filter { $0.appInfo.bundleIdentifier() == newAppInfo.bundleIdentifier() }
        if sameBundleIdApp.isEmpty {
            sameBundleIdApp = sharedModel.hiddenApps.filter { $0.appInfo.bundleIdentifier() == newAppInfo.bundleIdentifier() }
            if !sameBundleIdApp.isEmpty && !sharedModel.isHiddenAppUnlocked {
                if !(try await LCUtils.authenticateUser()) {
                    await MainActor.run { self.installProgressVisible = false }
                    return
                }
            }
        }

        if fm.fileExists(atPath: outputFolder.path) || !sameBundleIdApp.isEmpty {
            appRelativePath = "\(newAppInfo.bundleIdentifier()!)_\(Int(CFAbsoluteTimeGetCurrent())).app"
            var opts = [AppReplaceOption(isReplace: false, nameOfFolderToInstall: appRelativePath)]
            for app in sameBundleIdApp {
                opts.append(AppReplaceOption(isReplace: true, nameOfFolderToInstall: app.appInfo.relativeBundlePath, appToReplace: app))
            }
            await MainActor.run { self.installOptions = opts }

            guard let chosen = await installReplaceAlert.open() else {
                await MainActor.run { self.installProgressVisible = false }
                try? fm.removeItem(at: payloadPath)
                return
            }

            if let existing = chosen.appToReplace, existing.uiIsShared {
                outputFolder = LCPath.lcGroupBundlePath.appendingPathComponent(chosen.nameOfFolderToInstall)
            } else {
                outputFolder = LCPath.bundlePath.appendingPathComponent(chosen.nameOfFolderToInstall)
            }
            appRelativePath = chosen.nameOfFolderToInstall
            appToReplace = chosen.appToReplace
            if chosen.isReplace {
                try fm.removeItem(at: outputFolder)
            }
        }

        try fm.moveItem(at: appFolderPath, to: outputFolder)
        guard let finalNewApp = LCAppInfo(bundlePath: outputFolder.path) else {
            throw "lc.appList.appInfoInitError".loc
        }
        finalNewApp.relativeBundlePath = appRelativePath

        var signError: String? = nil
        var signSuccess = false
        await withUnsafeContinuation { c in
            if appToReplace?.uiDontSign ?? false || LCUtils.appGroupUserDefault.bool(forKey: "LCDontSignApp") {
                finalNewApp.dontSign = true
            }
            finalNewApp.patchExecAndSignIfNeed(completionHandler: { success, error in
                signError = error
                signSuccess = success
                c.resume()
            }, progressHandler: { signProgress in
                if let signProgress {
                    installProgress.addChild(signProgress, withPendingUnitCount: 20)
                }
            }, forceSign: false)
        }

        if let signError {
            let msg = signSuccess
                ? "\("lc.appList.signSuccessWithError".loc)\n\n\(signError)"
                : signError.loc
            await MainActor.run { lcShowError(msg) }
        }

        if let appToReplace {
            LCAppModel.copy(fromApp: appToReplace, toAppInfo: finalNewApp)
        } else {
            finalNewApp.spoofSDKVersion = true
        }
        finalNewApp.installationDate = Date.now

        await MainActor.run {
            let newModel = LCAppModel(appInfo: finalNewApp)
            if let appToReplace {
                if appToReplace.uiIsHidden {
                    sharedModel.hiddenApps.removeAll { $0 == appToReplace }
                    sharedModel.hiddenApps.append(newModel)
                } else {
                    sharedModel.apps.removeAll { $0 == appToReplace }
                    sharedModel.apps.append(newModel)
                }
            } else {
                sharedModel.apps.append(newModel)
                if let urlSchemes = finalNewApp.urlSchemes(), urlSchemes.count > 0 {
                    UserDefaults.lcShared().mutableArrayValue(forKey: "LCGuestURLSchemes")
                        .addObjects(from: urlSchemes as! [Any])
                }
            }
            self.installProgressVisible = false
            self.showToast("Installed \(finalNewApp.displayName() ?? "App")")
        }
    }
}

// MARK: - Quick iOS 18 Home Screen Customization Sheet

struct LCiOS18CustomizeSheet: View {
    @Environment(\.dismiss) private var dismiss
    var onOpenFullSettings: () -> Void

    @AppStorage("LCiOS18Theme", store: LCUtils.appGroupUserDefault) private var themeSetting: String = "system"
    @AppStorage("LCiOS18IconStyle", store: LCUtils.appGroupUserDefault) private var iconStyle: String = "light"
    @AppStorage("LCiOS18Accent", store: LCUtils.appGroupUserDefault) private var accentKey: String = "cobalt"
    @AppStorage("LCiOS18LargeIcons", store: LCUtils.appGroupUserDefault) private var largeIcons: Bool = false
    @AppStorage("LCiOS18DimWallpaper", store: LCUtils.appGroupUserDefault) private var dimWallpaper: Bool = false
    @AppStorage("LCiOS18ShowSearchBar", store: LCUtils.appGroupUserDefault) private var showSearchBar: Bool = true
    @AppStorage("LCiOS18OpenAsPopup", store: LCUtils.appGroupUserDefault) private var openAsPopup: Bool = false
    @AppStorage("LCiOS18AskContainerOnLaunch", store: LCUtils.appGroupUserDefault) private var askContainerOnLaunch: Bool = true

    var body: some View {
        NavigationView {
            Form {
                Section("Appearance") {
                    HStack {
                        Text("Theme")
                        Spacer()
                        Picker("Theme", selection: $themeSetting) {
                            Text("Light").tag("light")
                            Text("Dark").tag("dark")
                            Text("Auto").tag("system")
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 210)
                    }

                    HStack {
                        Text("iOS 18 Icons")
                        Spacer()
                        Picker("Icons", selection: $iconStyle) {
                            Text("Light").tag("light")
                            Text("Dark").tag("dark")
                            Text("Tinted").tag("tinted")
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 210)
                    }

                    HStack {
                        Text("Accent Color")
                        Spacer()
                        HStack(spacing: 10) {
                            ForEach(LCiOS18Accent.allCases) { item in
                                Button {
                                    accentKey = item.rawValue
                                } label: {
                                    Circle()
                                        .fill(item.color)
                                        .frame(width: 24, height: 24)
                                        .overlay {
                                            if accentKey == item.rawValue {
                                                Circle()
                                                    .strokeBorder(Color.primary, lineWidth: 2)
                                                    .padding(-3)
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Section("Home Screen") {
                    Toggle("Large Icons", isOn: $largeIcons)
                    Toggle("Dim Wallpaper", isOn: $dimWallpaper)
                    Toggle("Show Search Pill", isOn: $showSearchBar)
                    if #available(iOS 16.1, *) {
                        Toggle("Open Apps as Pop-up", isOn: $openAsPopup)
                    }
                    Toggle("Ask Container on Launch", isOn: $askContainerOnLaunch)
                }

                Section("Wallpaper (Video / GIF / Photo)") {
                    LCWallpaperPickerRows()
                }

                Section {
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            onOpenFullSettings()
                        }
                    } label: {
                        HStack {
                            Text("All LiveContainer Settings")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Customize")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .font(.system(size: 16, weight: .semibold))
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}

// MARK: - Custom Wallpaper Manager (Video / GIF / Photo)

enum LCWallpaperManager {
    private static let filePrefix = "LCWallpaperCustom."

    static func currentWallpaperURL(filename: String) -> URL? {
        guard !filename.isEmpty else { return nil }
        let url = LCPath.docPath.appendingPathComponent(filename)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    static func detectType(for url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        if ext == "gif" { return "gif" }
        if ["mp4", "mov", "m4v", "webm", "avi", "mkv"].contains(ext) {
            return "video"
        }
        if let type = UTType(filenameExtension: ext) {
            if type.conforms(to: .gif) { return "gif" }
            if type.conforms(to: .movie) || type.conforms(to: .video) { return "video" }
        }
        return "image"
    }

    static func saveWallpaper(from sourceURL: URL, forcedType: String? = nil) throws -> (filename: String, type: String) {
        let fm = FileManager.default
        let didAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess { sourceURL.stopAccessingSecurityScopedResource() }
        }

        let detectedType = forcedType ?? detectType(for: sourceURL)
        let ext: String = {
            let raw = sourceURL.pathExtension.lowercased()
            if !raw.isEmpty { return raw }
            switch detectedType {
            case "video": return "mp4"
            case "gif": return "gif"
            default: return "jpg"
            }
        }()

        // Remove any previous custom wallpaper files
        if let items = try? fm.contentsOfDirectory(atPath: LCPath.docPath.path) {
            for item in items where item.hasPrefix(filePrefix) {
                try? fm.removeItem(at: LCPath.docPath.appendingPathComponent(item))
            }
        }

        let filename = "\(filePrefix)\(ext)"
        let destURL = LCPath.docPath.appendingPathComponent(filename)
        if fm.fileExists(atPath: destURL.path) {
            try fm.removeItem(at: destURL)
        }
        try fm.copyItem(at: sourceURL, to: destURL)

        let defaults = LCUtils.appGroupUserDefault
        defaults.set(detectedType, forKey: "LCiOS18WallpaperType")
        defaults.set(filename, forKey: "LCiOS18WallpaperFile")
        defaults.set(defaults.integer(forKey: "LCiOS18WallpaperVersion") + 1, forKey: "LCiOS18WallpaperVersion")
        return (filename, detectedType)
    }

    static func resetToDefault() {
        let fm = FileManager.default
        if let items = try? fm.contentsOfDirectory(atPath: LCPath.docPath.path) {
            for item in items where item.hasPrefix(filePrefix) {
                try? fm.removeItem(at: LCPath.docPath.appendingPathComponent(item))
            }
        }
        let defaults = LCUtils.appGroupUserDefault
        defaults.set("default", forKey: "LCiOS18WallpaperType")
        defaults.set("", forKey: "LCiOS18WallpaperFile")
        defaults.set(defaults.integer(forKey: "LCiOS18WallpaperVersion") + 1, forKey: "LCiOS18WallpaperVersion")
    }
}

// MARK: - Looping Video Wallpaper View

struct LCVideoWallpaperView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> VideoContainerView {
        VideoContainerView(url: url)
    }

    func updateUIView(_ uiView: VideoContainerView, context: Context) {
        uiView.updateIfNeeded(url: url)
    }

    final class VideoContainerView: UIView {
        private var queuePlayer: AVQueuePlayer?
        private var playerLooper: AVPlayerLooper?
        private var playerLayer: AVPlayerLayer?
        private var currentURL: URL?
        private var fgObserver: NSObjectProtocol?
        private var bgObserver: NSObjectProtocol?

        init(url: URL) {
            super.init(frame: .zero)
            backgroundColor = .clear
            clipsToBounds = true
            configure(url: url)
            fgObserver = NotificationCenter.default.addObserver(
                forName: UIApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.queuePlayer?.play()
            }
            bgObserver = NotificationCenter.default.addObserver(
                forName: UIApplication.willResignActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.queuePlayer?.pause()
            }
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        deinit {
            if let fgObserver { NotificationCenter.default.removeObserver(fgObserver) }
            if let bgObserver { NotificationCenter.default.removeObserver(bgObserver) }
            queuePlayer?.pause()
        }

        func updateIfNeeded(url: URL) {
            guard currentURL != url else { return }
            configure(url: url)
        }

        private func configure(url: URL) {
            currentURL = url
            playerLayer?.removeFromSuperlayer()
            queuePlayer?.pause()

            // Mix with other apps' audio so video wallpaper never interrupts music
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])

            let asset = AVURLAsset(url: url)
            let item = AVPlayerItem(asset: asset)
            let player = AVQueuePlayer(playerItem: item)
            player.isMuted = true
            player.actionAtItemEnd = .none
            player.preventsDisplaySleepDuringVideoPlayback = false

            let looper = AVPlayerLooper(player: player, templateItem: item)
            let layer = AVPlayerLayer(player: player)
            layer.videoGravity = .resizeAspectFill
            layer.frame = bounds
            self.layer.addSublayer(layer)

            self.queuePlayer = player
            self.playerLooper = looper
            self.playerLayer = layer
            player.play()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            playerLayer?.frame = bounds
            CATransaction.commit()
        }
    }
}

// MARK: - Animated GIF Wallpaper View

struct LCAnimatedGIFWallpaperView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> UIImageView {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.backgroundColor = .clear
        loadGIF(into: imageView, url: url)
        return imageView
    }

    func updateUIView(_ uiView: UIImageView, context: Context) {
        if uiView.accessibilityIdentifier != url.path {
            loadGIF(into: uiView, url: url)
        }
    }

    private func loadGIF(into imageView: UIImageView, url: URL) {
        imageView.accessibilityIdentifier = url.path
        DispatchQueue.global(qos: .userInitiated).async {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return }
            let count = CGImageSourceGetCount(source)
            guard count > 0 else { return }

            let maxDim: CGFloat = 1280
            let thumbOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: maxDim,
                kCGImageSourceCreateThumbnailWithTransform: true
            ]

            var images: [UIImage] = []
            var totalDuration: Double = 0
            images.reserveCapacity(count)

            for i in 0..<count {
                let cgImg = CGImageSourceCreateThumbnailAtIndex(source, i, thumbOptions as CFDictionary)
                    ?? CGImageSourceCreateImageAtIndex(source, i, nil)
                guard let cgImg else { continue }
                images.append(UIImage(cgImage: cgImg))

                var delay: Double = 0.1
                if let props = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any],
                   let gifProps = props[kCGImagePropertyGIFDictionary] as? [CFString: Any] {
                    if let unclamped = gifProps[kCGImagePropertyGIFUnclampedDelayTime] as? Double, unclamped > 0.01 {
                        delay = unclamped
                    } else if let clamped = gifProps[kCGImagePropertyGIFDelayTime] as? Double, clamped > 0.01 {
                        delay = clamped
                    }
                }
                totalDuration += delay
            }

            let animated = images.count > 1
                ? UIImage.animatedImage(with: images, duration: max(totalDuration, 0.2))
                : images.first

            DispatchQueue.main.async {
                imageView.image = animated
            }
        }
    }
}

// MARK: - Photos Library Picker (Videos, GIFs, Photos)

struct LCPhotoLibraryWallpaperPicker: UIViewControllerRepresentable {
    var onPicked: (URL, String) -> Void
    var onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPicked: onPicked, onCancel: onCancel)
    }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.selectionLimit = 1
        config.filter = .any(of: [.images, .videos])
        config.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onPicked: (URL, String) -> Void
        let onCancel: () -> Void

        init(onPicked: @escaping (URL, String) -> Void, onCancel: @escaping () -> Void) {
            self.onPicked = onPicked
            self.onCancel = onCancel
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard let provider = results.first?.itemProvider else {
                onCancel()
                return
            }

            if provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) {
                loadFile(provider: provider, typeIdentifier: UTType.movie.identifier, forcedType: "video")
            } else if provider.hasItemConformingToTypeIdentifier(UTType.gif.identifier) {
                loadFile(provider: provider, typeIdentifier: UTType.gif.identifier, forcedType: "gif")
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                loadFile(provider: provider, typeIdentifier: UTType.image.identifier, forcedType: "image")
            } else {
                onCancel()
            }
        }

        private func loadFile(provider: NSItemProvider, typeIdentifier: String, forcedType: String) {
            provider.loadFileRepresentation(forTypeIdentifier: typeIdentifier) { url, error in
                guard let url, error == nil else {
                    DispatchQueue.main.async {
                        if let error { lcShowError(error.localizedDescription) }
                        self.onCancel()
                    }
                    return
                }
                // Copy immediately before the temporary file from loadFileRepresentation is deleted
                let ext = url.pathExtension.isEmpty
                    ? (forcedType == "video" ? "mp4" : (forcedType == "gif" ? "gif" : "jpg"))
                    : url.pathExtension
                let tempCopy = FileManager.default.temporaryDirectory
                    .appendingPathComponent("lc_wp_pick_\(UUID().uuidString).\(ext)")
                do {
                    try FileManager.default.copyItem(at: url, to: tempCopy)
                    DispatchQueue.main.async {
                        self.onPicked(tempCopy, forcedType)
                    }
                } catch {
                    DispatchQueue.main.async {
                        lcShowError(error.localizedDescription)
                        self.onCancel()
                    }
                }
            }
        }
    }
}

// MARK: - Reusable Wallpaper Picker Rows (Customize Sheet & LCSettingsView)

struct LCWallpaperPickerRows: View {
    @AppStorage("LCiOS18WallpaperType", store: LCUtils.appGroupUserDefault) private var wallpaperType: String = "default"
    @AppStorage("LCiOS18WallpaperFile", store: LCUtils.appGroupUserDefault) private var wallpaperFile: String = ""

    @State private var showPhotoPicker = false
    @State private var showFilePicker = false

    private var currentLabel: String {
        switch wallpaperType {
        case "video": return "Video"
        case "gif": return "GIF"
        case "image": return "Photo"
        default: return "Default"
        }
    }

    var body: some View {
        Group {
            HStack {
                Text("Current Wallpaper")
                Spacer()
                Text(currentLabel)
                    .foregroundColor(.secondary)
            }

            Button {
                showPhotoPicker = true
            } label: {
                Label("Choose from Photos (Video / GIF / Photo)", systemImage: "photo.on.rectangle.angled")
            }

            Button {
                showFilePicker = true
            } label: {
                Label("Choose from Files (MP4 / MOV / GIF)", systemImage: "folder")
            }

            if wallpaperType != "default" && !wallpaperFile.isEmpty {
                Button(role: .destructive) {
                    LCWallpaperManager.resetToDefault()
                } label: {
                    Label("Reset to Default Wallpaper", systemImage: "arrow.counterclockwise")
                }
            }
        }
        .sheet(isPresented: $showPhotoPicker) {
            LCPhotoLibraryWallpaperPicker(
                onPicked: { tempURL, forcedType in
                    do {
                        _ = try LCWallpaperManager.saveWallpaper(from: tempURL, forcedType: forcedType)
                    } catch {
                        lcShowError(error.localizedDescription)
                    }
                    try? FileManager.default.removeItem(at: tempURL)
                    showPhotoPicker = false
                },
                onCancel: {
                    showPhotoPicker = false
                }
            )
            .ignoresSafeArea()
        }
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: [.movie, .mpeg4Movie, .quickTimeMovie, .gif, .image],
            allowsMultipleSelection: false
        ) { result in
            showFilePicker = false
            switch result {
            case .success(let urls):
                if let url = urls.first {
                    do {
                        _ = try LCWallpaperManager.saveWallpaper(from: url)
                    } catch {
                        lcShowError(error.localizedDescription)
                    }
                }
            case .failure(let error):
                lcShowError(error.localizedDescription)
            }
        }
    }
}

