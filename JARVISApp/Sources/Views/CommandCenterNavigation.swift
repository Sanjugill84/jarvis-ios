//
//  CommandCenterNavigation.swift
//  JARVISApp
//
//  Premium bottom navigation shell replacing the basic five-tab TabView.
//

import SwiftUI
import CoreSpotlight

enum JARVISTab: String, CaseIterable, Identifiable {
    case home = "home"
    case chat = "chat"
    case brain = "brain"
    case lab = "lab"
    case system = "system"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Command"
        case .chat: return "Chat"
        case .brain: return "Brain"
        case .lab: return "Lab"
        case .system: return "System"
        }
    }

    var icon: String {
        switch self {
        case .home: return "circle.grid.3x3.fill"
        case .chat: return "bubble.fill"
        case .brain: return "brain.fill"
        case .lab: return "atom"
        case .system: return "gearshape.fill"
        }
    }

    var activeIcon: String {
        switch self {
        case .home: return "circle.grid.3x3.fill"
        case .chat: return "bubble.fill"
        case .brain: return "brain.head.profile"
        case .lab: return "atom"
        case .system: return "gearshape.fill"
        }
    }
}

struct CommandCenterNavigation: View {
    @EnvironmentObject var appState: AppState
    @State private var selectedTab: JARVISTab = .home

    var body: some View {
        ZStack(alignment: .bottom) {
            // Content area
            Group {
                switch selectedTab {
                case .home:
                    CommandCenterView()
                case .chat:
                    PremiumChatView()
                case .brain:
                    BrainView()
                case .lab:
                    AutonomousLabView()
                case .system:
                    SystemControlView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.jarvisBackground.ignoresSafeArea())

            // Bottom navigation bar
            VStack(spacing: 0) {
                Divider()
                    .background(Color.jarvisGlassBorder)

                HStack(spacing: 0) {
                    ForEach(JARVISTab.allCases) { tab in
                        BottomNavItem(
                            tab: tab,
                            isSelected: selectedTab == tab
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                selectedTab = tab
                            }
                        }
                    }
                }
                .frame(height: 86)
                .background(
                    Color.jarvisSurface
                        .overlay(alignment: .top) {
                            Color.jarvisGlassBorder.frame(height: 0.5)
                        }
                )
                .safeAreaPadding(.horizontal, 20)
            }
        }
        .ignoresSafeArea(.container, edges: .bottom)
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            guard let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
                  appState.openSpotlightConversation(identifier: identifier) else {
                return
            }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                selectedTab = .chat
            }
        }
    }
}

struct BottomNavItem: View {
    let tab: JARVISTab
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: isSelected ? tab.activeIcon : tab.icon)
                .font(.system(size: 22, weight: isSelected ? .semibold : .regular))
                .foregroundColor(isSelected ? Color.jarvisCyan : Color.jarvisTextSecondary)
                .scaleEffect(isSelected ? 1.1 : 1.0)
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isSelected)

            Text(tab.title)
                .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                .foregroundColor(isSelected ? Color.jarvisCyan : Color.jarvisTextTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(
            isSelected
            ? Color.jarvisCyan.opacity(0.08)
            : Color.clear
        )
        .cornerRadius(12)
    }
}
