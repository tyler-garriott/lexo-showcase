//
//  UnderlineTabPicker.swift
//  lexo
//
//  Full-width text tab bar with a sliding underline indicator.
//

import SwiftUI

struct UnderlineTabPicker<Tab: Hashable & CaseIterable & RawRepresentable>: View
where Tab.RawValue == String, Tab.AllCases: RandomAccessCollection {

    @Binding var selection: Tab
    @Namespace private var namespace

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Tab.allCases, id: \.self) { tab in
                    let isSelected = tab == selection

                    Button {
                        withAnimation(.snappy(duration: 0.25)) {
                            selection = tab
                        }
                    } label: {
                        VStack(spacing: 0) {
                            Text(tab.rawValue)
                                .font(.system(size: 18, weight: isSelected ? .semibold : .medium, design: .rounded))
                                .foregroundStyle(isSelected ? Color(.textPrimary) : Color(.textTertiary))
                                .padding(.bottom, 10)
                                .overlay(alignment: .bottom) {
                                    if isSelected {
                                        RoundedRectangle(cornerRadius: 1)
                                            .fill(Color(.accent))
                                            .frame(height: 2)
                                            .padding(.horizontal, -2)
                                            .matchedGeometryEffect(id: "tab_underline", in: namespace)
                                    }
                                }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)

            Rectangle()
                .fill(Color(.separator))
                .frame(height: 0.5)
        }
    }
}
