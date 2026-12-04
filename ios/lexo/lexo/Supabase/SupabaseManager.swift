//
//  SupabaseManager.swift
//  lexo
//
//  Created by Tyler Garriott on 3/18/26.
//

import Foundation
import Supabase

final class SupabaseManager {
    static let shared = SupabaseManager()

    let client: SupabaseClient

    private init() {
        guard
            let urlString = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_URL") as? String,
            let key = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_ANON_KEY") as? String,
            let url = URL(string: urlString)
        else {
            fatalError("Missing Supabase configuration")
        }
        
//        INITIALIZE SUPABASECLIENT
        client = SupabaseClient(
            supabaseURL: url,
            supabaseKey: key
        )
    }
}
