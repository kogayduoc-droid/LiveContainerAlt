//
//  LCDashboardView.swift
//  LiveContainerSwiftUI
//
//  Dashboard + sidebar UI style (Settings → Interface). Replaces the bottom
//  tab bar with a left sidebar; the landing screen is an overview dashboard.
//

import Foundation
import SwiftUI
import UIKit

struct LCDashboardView: View {
    enum Section: Hashable {
        case home, apps, sources, tweaks, settings
    }

    @EnvironmentObject private var sharedModel: SharedModel
    @StateObject private var downloadHelper = DownloadHelper()
    @State private var section: Section = .home

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(width: 1)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(dashboardBackground.ignoresSafeArea())
        .environmentObject(downloadHelper)
        .downloadAlert(helper: downloadHelper)
    }

    private var dashboardBackground: some View {
        ZStack {
            Color(red: 0.05, green: 0.06, blue: 0.085)
            RadialGradient(
                colors: [Color(red: 0.05, green: 0.35, blue: 0.75).opacity(0.22), .clear],
                center: .topLeading,
                startRadius: 0,
                endRadius: 500
            )
            RadialGradient(
                colors: [Color(red: 0.45, green: 0.20, blue: 0.85).opacity(0.18), .clear],
                center: .bottomTrailing,
                startRadius: 0,
                endRadius: 520
            )
        }
    }

    private var sidebar: some View {
        VStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.04, green: 0.52, blue: 1.0), Color(red: 0.37, green: 0.36, blue: 0.90)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 38, height: 38)
                .overlay {
                    Text("📦")
                        .font(.system(size: 19))
                }
                .padding(.bottom, 10)

            sideButton(.home, icon: "house.fill", label: "Home")
            sideButton(.apps, icon: "square.grid.2x2.fill", label: "Apps")
            if sharedModel.multiLCStatus != 2 {
                sideButton(.sources, icon: "books.vertical.fill", label: "Srce")
                sideButton(.tweaks, icon: "wrench.and.screwdriver.fill", label: "Tweak")
            }
            sideButton(.settings, icon: "gearshape.fill", label: "Set")

            Spacer()
        }
        .frame(width: 66)
        .padding(.top, 12)
        .padding(.bottom, 30)
    }

    private func sideButton(_ target: Section, icon: String, label: String) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.15)) { section = target }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 19))
                Text(label)
                    .font(.system(size: 8.5, weight: .bold))
            }
            .foregroundColor(section == target ? Color(red: 0.40, green: 0.71, blue: 1.0) : Color.white.opacity(0.45))
            .frame(width: 54)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(section == target ? Color(red: 0.04, green: 0.16, blue: 0.34) : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var content: some View {
        switch section {
        case .home:
            DashboardHomeView(onNavigate: { section = $0 })
        case .apps:
            DashAppsPanel()
        case .sources:
            LCSourcesView()
        case .tweaks:
            LCTweaksView()
        case .settings:
            LCSettingsView()
        }
    }
}

// MARK: - Dashboard landing screen

struct DashboardHomeView: View {
    @EnvironmentObject private var sharedModel: SharedModel
    @ObservedObject private var sortManager = LCAppSortManager.shared

    var onNavigate: (LCDashboardView.Section) -> Void

    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var darkModeIcon = false

    private var apps: [LCAppModel] { sortManager.sortedApps }

    private let statColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Welcome back 👋")
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.55))
                Text("Dashboard")
                    .font(.system(size: 27, weight: .black))
                    .foregroundColor(.white)
                    .padding(.bottom, 14)

                heroCard

                LazyVGrid(columns: statColumns, spacing: 10) {
                    statTile("\(apps.count)", "Apps", color: Color(red: 0.40, green: 0.71, blue: 1.0))
                    statTile("\(sortManager.sortedHiddenApps.count)", "Hidden", color: Color(red: 1.0, green: 0.62, blue: 0.40))
                    statTile("\(sharedModel.appDataFolderNames.count)", "Containers", color: Color(red: 0.37, green: 0.89, blue: 0.63))
                    statTile("\(sharedModel.tweakFolderNames.count)", "Tweak folders", color: Color(red: 0.78, green: 0.60, blue: 1.0))
                }
                .padding(.top, 12)

                sectionHeader("Your apps")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 11) {
                        ForEach(Array(apps.prefix(10)), id: \.self) { app in
                            VStack(spacing: 7) {
                                Image(uiImage: app.appInfo.iconIsDarkIcon(darkModeIcon) ?? UIImage())
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 44, height: 44)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                Text(app.appInfo.displayName() ?? app.displayName)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundColor(.white.opacity(0.85))
                                    .lineLimit(1)
                                Text(app.uiIs32bit ? "32-bit" : (app.uiIsJITNeeded ? "JIT" : "Ready"))
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundColor(app.uiIs32bit ? Color(red: 1.0, green: 0.62, blue: 0.40) : (app.uiIsJITNeeded ? Color(red: 0.78, green: 0.60, blue: 1.0) : Color(red: 0.37, green: 0.89, blue: 0.63)))
                            }
                            .frame(width: 78)
                            .padding(.vertical, 11)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                onNavigate(.apps)
                            }
                        }
                    }
                }

                sectionHeader("Quick actions")
                HStack(spacing: 9) {
                    quickAction("🔑", "Import cert") { onNavigate(.settings) }
                    quickAction("⚡", "Diagnose") { onNavigate(.settings) }
                    quickAction("✍️", "Sign all") { onNavigate(.tweaks) }
                    quickAction("➕", "Source") { if sharedModel.multiLCStatus != 2 { onNavigate(.sources) } }
                }

                sectionHeader("Status")
                VStack(spacing: 0) {
                    statusRow(title: "Apps installed", value: "\(apps.count)")
                    statusRow(title: "Hidden apps", value: "\(sortManager.sortedHiddenApps.count)")
                    statusRow(title: "Sources", value: sharedModel.multiLCStatus == 2 ? "Hidden" : "Enabled")
                    statusRow(title: "Interface", value: "Dashboard", last: true)
                }
                .background(Color.white.opacity(0.055))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5)
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                Text("LiveContainer 3.1.5 (27.2) · AGPL-3.0")
                    .font(.system(size: 11.5))
                    .foregroundColor(.white.opacity(0.35))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 18)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 30)
        }
    }

    private var heroCard: some View {
        Group {
            if let app = apps.first {
                HStack(spacing: 13) {
                    Image(uiImage: app.appInfo.iconIsDarkIcon(darkModeIcon) ?? UIImage())
                        .resizable()
                        .scaledToFill()
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("CONTINUE")
                            .font(.system(size: 9.5, weight: .black))
                            .foregroundColor(Color(red: 0.40, green: 0.71, blue: 1.0))
                                                    Text(app.appInfo.displayName() ?? app.displayName)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(.white)
                        Text(app.appInfo.isShared ? "Shared container" : "Private container")
                            .font(.system(size: 12))
                            .foregroundColor(.white.opacity(0.55))
                            .lineLimit(1)
                    }
                    Spacer()
                    Button {
                        run(app)
                    } label: {
                        Text("Run")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .background(Color(red: 0.12, green: 0.42, blue: 0.95), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(15)
                .background(
                    LinearGradient(colors: [Color(red: 0.07, green: 0.20, blue: 0.42), Color(red: 0.06, green: 0.12, blue: 0.26)], startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color(red: 0.35, green: 0.55, blue: 1.0).opacity(0.4), lineWidth: 0.5)
                }
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.white.opacity(0.05))
                    .frame(height: 92)
                    .overlay {
                        Text("No apps installed yet")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white.opacity(0.5))
                    }
            }
        }
    }

    private func statTile(_ value: String, _ label: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.system(size: 24, weight: .black))
                .foregroundColor(color)
            Text(label.uppercased())
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.white.opacity(0.5))
                        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .background(Color.white.opacity(0.055))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12.5, weight: .bold))
            .foregroundColor(.white.opacity(0.5))
                        .textCase(.uppercase)
            .padding(.top, 22)
            .padding(.bottom, 9)
    }

    private func quickAction(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Text(icon).font(.system(size: 18))
                Text(label)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(.white.opacity(0.8))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color.white.opacity(0.06))
            .overlay {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5)
            }
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func statusRow(title: String, value: String, last: Bool = false) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 14.5))
                .foregroundColor(.white.opacity(0.85))
            Spacer()
            Text(value)
                .font(.system(size: 14))
                .foregroundColor(.white.opacity(0.5))
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white.opacity(0.3))
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 13)
        .overlay(alignment: .bottom) {
            if !last {
                Rectangle()
                    .fill(Color.white.opacity(0.07))
                    .frame(height: 0.5)
                    .padding(.leading, 15)
            }
        }
    }

    private func run(_ app: LCAppModel) {
        Task {
            if app.appInfo.isLocked && !sharedModel.isHiddenAppUnlocked {
                do {
                    if !(try await LCUtils.authenticateUser()) { return }
                } catch {
                    lcShowError(error.localizedDescription)
                    return
                }
            }
            do {
                try await app.runApp()
            } catch {
                lcShowError(error.localizedDescription)
            }
        }
    }
}

// MARK: - Dashboard "Apps" panel

struct DashAppsPanel: View {
    @EnvironmentObject private var sharedModel: SharedModel
    @ObservedObject private var sortManager = LCAppSortManager.shared

    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var darkModeIcon = false

    @State private var navigateTo: AnyView?
    @State private var isNavigationActive = false

    private var apps: [LCAppModel] { sortManager.sortedApps }
    private var hiddenApps: [LCAppModel] { sortManager.sortedHiddenApps }

    var body: some View {
        NavigationView {
            ScrollView {
                NavigationLink(destination: navigateTo, isActive: $isNavigationActive) {
                    EmptyView()
                }
                .hidden()

                LazyVStack(spacing: 9) {
                    ForEach(apps, id: \.self) { app in
                        dashRow(app)
                    }

                    if apps.isEmpty {
                        Text("No apps installed")
                            .font(.system(size: 14))
                            .foregroundColor(.white.opacity(0.5))
                            .padding(.top, 60)
                    }

                    if sharedModel.isHiddenAppUnlocked && !hiddenApps.isEmpty {
                        Text("Hidden Apps")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white.opacity(0.55))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 18)
                            .padding(.bottom, 4)
                        ForEach(hiddenApps, id: \.self) { app in
                            dashRow(app)
                        }
                    }

                    Text(sharedModel.isHiddenAppUnlocked
                         ? "\(apps.count) apps · \(hiddenApps.count) hidden"
                         : "\(apps.count) apps")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.4))
                        .padding(.top, 16)
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 30)
            }
            .background(Color.clear)
            .navigationTitle("Apps")
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
    }

    private func dashRow(_ model: LCAppModel) -> some View {
        HStack(spacing: 12) {
            Image(uiImage: model.appInfo.iconIsDarkIcon(darkModeIcon) ?? UIImage())
                .resizable()
                .scaledToFill()
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(model.appInfo.displayName() ?? model.displayName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    if model.appInfo.isShared {
                        Text("Shared")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundColor(Color(red: 0.79, green: 0.65, blue: 1.0))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(Color(red: 0.49, green: 0.28, blue: 0.78).opacity(0.5), in: Capsule())
                    } else {
                        Text("Private")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundColor(Color(red: 0.49, green: 0.71, blue: 1.0))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(Color(red: 0.05, green: 0.30, blue: 0.62).opacity(0.6), in: Capsule())
                    }
                    if model.appInfo.isLocked {
                        Text("🔒")
                            .font(.system(size: 10))
                    }
                }
                Text(model.appInfo.bundleIdentifier() ?? "")
                    .font(.system(size: 11.5))
                    .foregroundColor(.white.opacity(0.5))
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Button {
                run(model)
            } label: {
                Text("Run")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 8)
                    .background(Color(red: 0.12, green: 0.42, blue: 0.95), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(11)
        .background(Color.white.opacity(0.06))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture {
            openSettings(model)
        }
        .contextMenu {
            Button { run(model) } label: { Label("lc.appBanner.run".loc, systemImage: "play.fill") }
            Button { run(model, multitask: true) } label: { Label("lc.appBanner.multitask".loc, systemImage: "rectangle.on.rectangle") }
            Button { openSettings(model) } label: { Label("lc.tabView.settings".loc, systemImage: "gearshape") }
            Button(role: .destructive) { Task { await lcUninstallApp(model) } } label: { Label("lc.appBanner.uninstall".loc, systemImage: "trash") }
        }
    }

    private func openSettings(_ model: LCAppModel) {
        navigateTo = AnyView(LCAppSettingsView(model: model))
        isNavigationActive = true
    }

    private func run(_ model: LCAppModel, multitask: Bool? = nil) {
        Task {
            if model.appInfo.isLocked && !sharedModel.isHiddenAppUnlocked {
                do {
                    if !(try await LCUtils.authenticateUser()) { return }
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
}
