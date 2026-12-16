//
//  File.swift
//  WaterBridgeKit
//
//  Created by hugh paak on 11/4/26.
//

import Foundation
import UIKit
import SwiftUI

// 디버그일 경우 로그 / 크래쉬 플로팅 버튼 보이게
public extension View {
    /// DEBUG 빌드에서 화살표로 펼칠 수 있는 로그·크래시 보고서 버튼을 표시합니다.
    @ViewBuilder
    func waterDebugConsole(isEnabled: Bool = true) -> some View {
#if DEBUG
        modifier(WaterDebugConsoleModifier(isEnabled: isEnabled))
#else
        self
#endif
    }
}

// 로그 / 크래쉬 플로팅 버튼 뷰
#if DEBUG
private struct WaterDebugConsoleModifier: ViewModifier {
    let isEnabled: Bool
    @State private var isExpanded = false
    @State private var isPresented = false
    @State private var showsCrashReports = false

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if isEnabled, !isPresented {
                VStack(alignment: .center, spacing: 8) {
                    if isExpanded {
                        HStack(spacing: 8) {
                            floatingButton(
                                "크래시",
                                systemImage: "doc.text.magnifyingglass"
                            ) {
                                isExpanded = false
                                showsCrashReports = true
                            }
                            .accessibilityLabel("크래시 보고서 열기")

                            floatingButton(
                                "로그",
                                systemImage: "terminal.fill"
                            ) {
                                WaterDebugLogger.event(
                                    "디버그 로그 콘솔을 열었습니다."
                                )

                                withAnimation(
                                    .easeInOut(duration: 0.2)
                                ) {
                                    isExpanded = false
                                    isPresented = true
                                }
                            }
                            .accessibilityLabel("디버그 로그 열기")
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isExpanded.toggle()
                        }
                    } label: {
                        VStack(spacing: -4) {
                            Image(systemName: isExpanded ? "chevron.down" : "chevron.up")
                            Image(systemName: isExpanded ? "chevron.down" : "chevron.up")
                        }
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        // 웹페이지 색상은 시스템 테마와 다를 수 있어 어두운 윤곽으로 대비를 확보합니다.
                        .shadow(color: .black, radius: 1.5)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isExpanded ? "디버그 메뉴 접기" : "디버그 메뉴 펼치기")
                    .accessibilityValue(isExpanded ? "펼쳐짐" : "접힘")
                }
                .padding(16)
            }

            if isEnabled, isPresented {
                WaterDebugConsoleView {
                    withAnimation(
                        .easeInOut(duration: 0.2)
                    ) {
                        isPresented = false
                    }
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .sheet(isPresented: $showsCrashReports) {
            WaterCrashReportsView()
        }
    }

    private func floatingButton(
        _ title: String,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(
                title,
                systemImage: systemImage
            )
            .font(.caption.bold())
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .background(
            .black.opacity(0.82),
            in: Capsule()
        )
        .overlay(
            Capsule().stroke(
                .white.opacity(0.22)
            )
        )
        .shadow(
            color: .black.opacity(0.3),
            radius: 8,
            y: 3
        )
    }
}
#endif
