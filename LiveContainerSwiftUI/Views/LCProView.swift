//
//  LCProView.swift
//  LiveContainerSwiftUI
//
//  Pro desktop-like UI style (Settings → Interface): sidebar, dense app
//  table, and a detail panel sliding in from the right that embeds the
//  existing per-app settings screen.
//

import Foundation
import SwiftUI
import UIKit

struct LCProView: View {
    enum Section: Hashable {
        case apps, sources, tweaks, settings
    }

    @EnvironmentObject private var sharedModel: SharedModel
    @ObservedObject private var sortManager = LCAppSortManager.shared
    @StateObject private var downloadHelper = DownloadHelper()

    @State private var section: Section = .apps
    @State private var query = ""
    @State private var selectedApp: LCAppModel?

    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var darkModeIcon = false

    private var apps: [LCAppModel] {
        let all = sortManager.sortedApps
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return all }
        return all.filter {
            $0.appInfo.displayName().localizedCaseInsensitiveContains(q) ||
            ($0.appInfo.bundleIdentifier() ?? "").localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle()
                .fill(Color.white.opacity(0.09))
                .frame(width: 1)

            VStack(spacing: 0) {
                if section == .apps {
                    toolbar
                }
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .trailing) {
                if let app = selectedApp, section == .apps {
                    GeometryReader { geo in
                        detailPanel(app)
                            .frame(width: geo.size.width * 0.86)
                            .frame(maxHeight: .infinity)
                    }
                    .transition(.move(edge: .trailing))
                }
            }
        }
        .background(proBackground.ignoresSafeArea())
        .environmentObject(downloadHelper)
        .downloadAlert(helper: downloadHelper)
        .preferredColorScheme(.dark)
    }

    private var proBackground: some View {
        ZStack {
            Color(red: 0.055, green: 0.06, blue: 0.085)
            RadialGradient(
                colors: [Color(red: 0.10, green: 0.30, blue: 0.60).opacity(0.20), .clear],
                center: .topTrailing,
                startRadius: 0,
                endRadius: 500
            )
        }
    }

    // MARK: sidebar

    private var sidebar: some View {
        VStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.30, green: 0.34, blue: 0.42), Color(red: 0.16, green: 0.18, blue: 0.24)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 34, height: 34)
                .overlay {
                    Text("📦").font(.system(size: 16))
                }
                .padding(.bottom, 10)

            sideButton(.apps, icon: "square.grid.2x2.fill", label: "Apps")
            if sharedModel.multiLCStatus != 2 {
                sideButton(.sources, icon: "books.vertical.fill", label: "Srce")
                sideButton(.tweaks, icon: "wrench.and.screwdriver.fill", label: "Tweak")
            }
            sideButton(.settings, icon: "gearshape.fill", label: "Set")

            Spacer()
        }
        .frame(width: 60)
        .padding(.top, 12)
        .padding(.bottom, 30)
    }

    private func sideButton(_ target: Section, icon: String, label: String) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                section = target
                selectedApp = nil
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                Text(label)
                    .font(.system(size: 8, weight: .bold))
            }
            .foregroundColor(section == target ? .white : Color.white.opacity(0.45))
            .frame(width: 50)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(section == target ? Color.white.opacity(0.14) : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: toolbar (apps only)

    private var toolbar: some View {
        HStack(spacing: 10) {
            Text("Applications")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.white)
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.5))
                TextField("Filter by name or bundle id…", text: $query)
                    .font(.system(size: 13))
                    .foregroundColor(.white)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.07))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color(red: 0.07, green: 0.075, blue: 0.10))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.09)).frame(height: 0.5)
        }
    }

    // MARK: content

    @ViewBuilder
    private var content: some View {
        switch section {
        case .apps:
            appTable
        case .sources:
            LCSourcesView()
        case .tweaks:
            LCTweaksView()
        case .settings:
            LCSettingsView()
        }
    }

    private var appTable: some View {
        VStack(spacing: 0) {
            HStack {
                Text("NAME").frame(maxWidth: .infinity, alignment: .leading)
                Text("CONTAINER").frame(width: 84, alignment: .leading)
                Text("RUN").frame(width: 44, alignment: .trailing)
            }
            .font(.system(size: 9.5, weight: .bold))
            .foregroundColor(.white.opacity(0.4))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.white.opacity(0.09)).frame(height: 0.5)
            }

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(apps, id: \.self) { app in
                        tableRow(app)
                    }

                    if apps.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "tray")
                                .font(.system(size: 30, weight: .light))
                                .foregroundColor(.white.opacity(0.4))
                            Text(query.isEmpty ? "No apps installed" : "No matches")
                                .font(.system(size: 13.5))
                                .foregroundColor(.white.opacity(0.5))
                        }
                        .padding(.top, 70)
                    } else {
                        Text("\(apps.count) apps · tap a row to open its settings")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.35))
                            .padding(.top, 14)
                            .padding(.bottom, 30)
                    }
                }
            }
        }
    }

    private func tableRow(_ model: LCAppModel) -> some View {
        HStack(spacing: 10) {
            Image(uiImage: model.appInfo.iconIsDarkIcon(darkModeIcon) ?? UIImage())
                .resizable()
                .scaledToFill()
                .frame(width: 30, height: 30)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(model.appInfo.displayName() ?? model.displayName)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    if model.appInfo.isLocked {
                        Text("🔒").font(.system(size: 9))
                    }
                    if model.uiIs32bit {
                        Text("32")
                            .font(.system(size: 8, weight: .black))
                            .foregroundColor(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1.5)
                            .background(Color(red: 0.23, green: 0.51, blue: 0.96), in: RoundedRectangle(cornerRadius: 4))
                    }
                }
                Text(model.appInfo.bundleIdentifier() ?? "")
                    .font(.system(size: 10.5))
                    .foregroundColor(.white.opacity(0.45))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(model.appInfo.isShared ? "Shared" : "Private")
                .font(.system(size: 9.5, weight: .bold))
                .foregroundColor(model.appInfo.isShared ? Color(red: 0.79, green: 0.65, blue: 1.0) : Color(red: 0.49, green: 0.71, blue: 1.0))
                .frame(width: 84, alignment: .leading)

            Button {
                run(model)
            } label: {
                Text("▶")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(Color(red: 0.19, green: 0.82, blue: 0.35))
                    .frame(width: 26, height: 26)
                    .background(Color(red: 0.19, green: 0.82, blue: 0.35).opacity(0.16), in: Circle())
            }
            .buttonStyle(.plain)
            .frame(width: 44, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
        .background(
            selectedApp == model
                ? Color(red: 0.04, green: 0.16, blue: 0.34).opacity(0.85)
                : Color.clear
        )
        .onTapGesture {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                selectedApp = model
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.055)).frame(height: 0.5)
        }
        .contextMenu {
            Button { run(model) } label: { Label("lc.appBanner.run".loc, systemImage: "play.fill") }
            Button { run(model, multitask: true) } label: { Label("lc.appBanner.multitask".loc, systemImage: "rectangle.on.rectangle") }
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    selectedApp = model
                }
            } label: { Label("lc.tabView.settings".loc, systemImage: "gearshape") }
            Button {
                guard let folderName = model.uiSelectedContainer?.folderName,
                      let url = URL(string: "shareddocuments://\(LCPath.dataPath.path)/\(folderName)") else { return }
                UIApplication.shared.open(url)
            } label: { Label("lc.appBanner.openDataFolder".loc, systemImage: "folder") }
            Button(role: .destructive) { Task { await lcUninstallApp(model) } } label: { Label("lc.appBanner.uninstall".loc, systemImage: "trash") }
        }
    }

    // MARK: detail panel

    private func detailPanel(_ model: LCAppModel) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(uiImage: model.appInfo.iconIsDarkIcon(darkModeIcon) ?? UIImage())
                    .resizable()
                    .scaledToFill()
                    .frame(width: 26, height: 26)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text(model.appInfo.displayName() ?? model.displayName)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Spacer()
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        selectedApp = nil
                    }
                } label: {
                    Text("✕")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white.opacity(0.6))
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .background(Color(red: 0.09, green: 0.095, blue: 0.12))
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.white.opacity(0.1)).frame(height: 0.5)
            }

            NavigationView {
                LCAppSettingsView(model: model)
            }
            .navigationViewStyle(.stack)
        }
        .background(Color(red: 0.07, green: 0.075, blue: 0.10))
        .overlay(alignment: .leading) {
            Rectangle().fill(Color.white.opacity(0.12)).frame(width: 0.5)
        }
        .shadow(color: .black.opacity(0.5), radius: 24, x: -12, y: 0)
        .ignoresSafeArea(edges: .bottom)
    }

    // MARK: actions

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
