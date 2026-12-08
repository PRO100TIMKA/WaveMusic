import SwiftUI
import UIKit

enum AppTab: Int, CaseIterable, Identifiable {
    case home, search, collection, settings
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .home: return "Главная"
        case .search: return "Поиск"
        case .collection: return "Коллекция"
        case .settings: return "Настройки"
        }
    }

    var icon: String {
        switch self {
        case .home: return "waveform"
        case .search: return "magnifyingglass"
        case .collection: return "heart.square.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

struct RootView: View {
    @ObservedObject private var player = PlayerEngine.shared
    @State private var selectedTab: AppTab = .home
    @State private var visitedTabs: Set<AppTab> = [.home]
    @State private var showFullPlayer = false
    @State private var visibleToast: String?
    @State private var toastTask: Task<Void, Never>?

    var body: some View {
        ZStack(alignment: .bottom) {
            // Контент вкладок с сохранением состояния навигации
            ZStack {
                tabContainer(.home) { HomeView() }
                tabContainer(.search) { SearchView() }
                tabContainer(.collection) { CollectionView() }
                tabContainer(.settings) { SettingsView() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Нижний док: Мини-плеер + Таб-бар Яндекс-стиля
            VStack(spacing: 8) {
                MiniPlayerBar {
                    showFullPlayer = true
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))

                YandexTabBar(selected: $selectedTab) { newTab in
                    if selectedTab == .search && newTab != .search {
                        UIApplication.shared.sendAction(
                            #selector(UIResponder.resignFirstResponder),
                            to: nil, from: nil, for: nil
                        )
                    }
                    visitedTabs.insert(newTab)
                    selectedTab = newTab
                }
            }
            .animation(.spring(response: 0.32, dampingFraction: 0.84), value: player.current != nil)

            // Всплывающие уведомления
            if let visibleToast {
                VStack {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(YM.yellow)
                            .frame(width: 7, height: 7)
                        Text(visibleToast)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color(hex: 0x22222C).opacity(0.96), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8))
                    .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
                    .padding(.top, 8)

                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .allowsHitTesting(false)
            }
        }
        .background(YM.bg.ignoresSafeArea())
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .fullScreenCover(isPresented: $showFullPlayer) {
            FullPlayerView()
        }
        .onChange(of: player.toast) { msg in
            guard let msg else { return }
            toastTask?.cancel()
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                visibleToast = msg
            }
            player.toast = nil
            toastTask = Task {
                try? await Task.sleep(nanoseconds: 2_400_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.2)) {
                    visibleToast = nil
                }
            }
        }
    }

    @ViewBuilder
    private func tabContainer<Content: View>(_ tab: AppTab, @ViewBuilder content: () -> Content) -> some View {
        if visitedTabs.contains(tab) {
            content()
                .opacity(selectedTab == tab ? 1 : 0)
                .allowsHitTesting(selectedTab == tab)
                .accessibilityHidden(selectedTab != tab)
        }
    }
}

private struct YandexTabBar: View {
    @Binding var selected: AppTab
    let onSelect: (AppTab) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                let active = selected == tab
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onSelect(tab)
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 19, weight: active ? .bold : .medium))
                        Text(tab.title)
                            .font(.system(size: 10, weight: active ? .bold : .medium))
                    }
                    .foregroundStyle(active ? YM.yellow : YM.textMuted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 9)
                    .padding(.bottom, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .background(
            Color(hex: 0x0E0E13).opacity(0.97)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Color.white.opacity(0.07))
                        .frame(height: 0.5)
                }
                .ignoresSafeArea(edges: .bottom)
        )
    }
}
