//
//  lexoApp.swift
//  lexo
//
//  Created by Gavin Picard on 12/17/25.
//

import SwiftUI
import UIKit
import CoreText

@main
struct LexoApp: App {
    @StateObject private var authViewModel = AuthViewModel()
    @State private var libraryViewModel = LibraryViewModel()
    @State private var readingSessionManager = ReadingSessionManager()

    init() {
        // Manually register custom fonts from bundle
        let fontFiles = [
            "Gelasio-Regular", "Gelasio-Medium", "Gelasio-SemiBold", "Gelasio-Bold",
            "Gelasio-Italic", "Gelasio-MediumItalic", "Gelasio-SemiBoldItalic", "Gelasio-BoldItalic",
            "AveriaSerifLibre-Regular", "AveriaSerifLibre-Bold", "AveriaSerifLibre-BoldItalic",
            "AveriaSerifLibre-Italic", "AveriaSerifLibre-Light", "AveriaSerifLibre-LightItalic"
        ]
        for fileName in fontFiles {
            if let url = Bundle.main.url(forResource: fileName, withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }

        // Navigation bar titles (Averia Serif Libre Bold)
        let largeTitleFont = UIFont(name: "AveriaSerifLibre-Bold", size: 34) ?? .systemFont(ofSize: 34, weight: .bold)
        let inlineTitleFont = UIFont(name: "AveriaSerifLibre-Bold", size: 24) ?? .systemFont(ofSize: 24, weight: .semibold)

        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithDefaultBackground()
        navAppearance.largeTitleTextAttributes = [.font: largeTitleFont]
        navAppearance.titleTextAttributes = [.font: inlineTitleFont]

        //UISegmentedControl.appearance().selectedSegmentTintColor = .backgroundSecondary
        UISegmentedControl.appearance().backgroundColor = UIColor(.clear)
        
        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance
        UINavigationBar.appearance().compactAppearance = navAppearance

        // Tab bar item labels
        let tabFont = UIFont(name: "AveriaSerifLibre-Regular", size: 10) ?? .systemFont(ofSize: 10)
        UITabBarItem.appearance().setTitleTextAttributes([.font: tabFont], for: .normal)
        UITabBarItem.appearance().setTitleTextAttributes([.font: tabFont], for: .selected)

        /// THIS IS FOR INITIAL TESTING OF SUPABASE STUFF
        print(Bundle.main.object(forInfoDictionaryKey: "SUPABASE_URL") ?? "missing url")
        print(Bundle.main.object(forInfoDictionaryKey: "SUPABASE_ANON_KEY") ?? "missing key")
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .font(.custom("AveriaSerifLibre-Regular", size: 16))
                .environmentObject(authViewModel)
                .environment(libraryViewModel)
                .environment(readingSessionManager)
        }
    }
}

#Preview {
    RootView()
        .font(.custom("AveriaSerifLibre-Regular", size: 16))
        .environmentObject(AuthViewModel())
        .environment(LibraryViewModel())
        .environment(ReadingSessionManager())
}
