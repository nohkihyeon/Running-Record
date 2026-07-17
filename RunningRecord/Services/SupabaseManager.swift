import Foundation
import Combine

@MainActor
final class SupabaseManager: ObservableObject {
    static let shared = SupabaseManager()
    
    private init() {}
    
    // UserDefaults Keys
    private let urlKey = "sb-project-url"
    private let anonKey = "sb-anon-key"
    private let emailKey = "sb-session-email"
    private let userIdKey = "sb-session-user-id"
    private let tokenKey = "sb-session-access-token"
    private let lastSyncKey = "sb-last-sync-date"
    
    @Published var clientURL: String = "" {
        didSet { UserDefaults.standard.set(clientURL, forKey: urlKey) }
    }
    @Published var anonAPIKey: String = "" {
        didSet { UserDefaults.standard.set(anonAPIKey, forKey: anonKey) }
    }
    @Published var sessionEmail: String? = nil {
        didSet { UserDefaults.standard.set(sessionEmail, forKey: emailKey) }
    }
    @Published var sessionUserId: String? = nil {
        didSet { UserDefaults.standard.set(sessionUserId, forKey: userIdKey) }
    }
    @Published var sessionAccessToken: String? = nil {
        didSet { UserDefaults.standard.set(sessionAccessToken, forKey: tokenKey) }
    }
    @Published var lastSyncDate: Date? = nil {
        didSet { UserDefaults.standard.set(lastSyncDate?.timeIntervalSince1970, forKey: lastSyncKey) }
    }
    
    func loadConfig() {
        clientURL = UserDefaults.standard.string(forKey: urlKey) ?? ""
        anonAPIKey = UserDefaults.standard.string(forKey: anonKey) ?? ""
        sessionEmail = UserDefaults.standard.string(forKey: emailKey)
        sessionUserId = UserDefaults.standard.string(forKey: userIdKey)
        sessionAccessToken = UserDefaults.standard.string(forKey: tokenKey)
        
        let lastSyncTime = UserDefaults.standard.double(forKey: lastSyncKey)
        if lastSyncTime > 0 {
            lastSyncDate = Date(timeIntervalSince1970: lastSyncTime)
        }
    }
    
    var isLoggedIn: Bool {
        sessionAccessToken != nil && sessionUserId != nil
    }
    
    // MARK: - Auth: 로그인
    
    func login(email: String, password: String) async throws {
        guard !clientURL.isEmpty, !anonAPIKey.isEmpty else {
            throw NSError(domain: "SupabaseManager", code: -1, userInfo: [NSLocalizedDescriptionKey: "Supabase URL과 Anon Key를 입력해주세요."])
        }
        
        let cleanURL = clientURL.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/$", with: "", options: .regularExpression)
        guard let url = URL(string: "\(cleanURL)/auth/v1/token?grant_type=password") else {
            throw NSError(domain: "SupabaseManager", code: -2, userInfo: [NSLocalizedDescriptionKey: "유효하지 않은 URL입니다."])
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(anonAPIKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body: [String: Any] = [
            "email": email.trimmingCharacters(in: .whitespacesAndNewlines),
            "password": password
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw NSError(domain: "SupabaseManager", code: -3, userInfo: [NSLocalizedDescriptionKey: "서버 응답 오류가 발생했습니다."])
        }
        
        guard httpResponse.statusCode == 200 else {
            let errorMsg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error_description"] as? String
                ?? (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["msg"] as? String
                ?? "로그인에 실패했습니다. 계정 정보를 확인해주세요."
            throw NSError(domain: "SupabaseManager", code: httpResponse.statusCode, userInfo: [NSLocalizedDescriptionKey: errorMsg])
        }
        
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = json["access_token"] as? String,
              let refreshToken = json["refresh_token"] as? String,
              let userDict = json["user"] as? [String: Any],
              let id = userDict["id"] as? String else {
            throw NSError(domain: "SupabaseManager", code: -4, userInfo: [NSLocalizedDescriptionKey: "서버 응답 데이터를 파싱하지 못했습니다."])
        }
        
        self.sessionAccessToken = token
        UserDefaults.standard.set(refreshToken, forKey: "sb-session-refresh-token")
        self.sessionUserId = id
        self.sessionEmail = userDict["email"] as? String ?? email
    }
    
    // MARK: - Auth: 로그아웃
    
    func logout() {
        sessionAccessToken = nil
        sessionUserId = nil
        sessionEmail = nil
        UserDefaults.standard.removeObject(forKey: "sb-session-refresh-token")
    }
    
    // MARK: - Auth: 토큰 리프레시
    
    func refreshSession() async throws {
        guard let refreshToken = UserDefaults.standard.string(forKey: "sb-session-refresh-token"),
              !clientURL.isEmpty, !anonAPIKey.isEmpty else {
            throw NSError(domain: "SupabaseManager", code: -9, userInfo: [NSLocalizedDescriptionKey: "세션 정보가 없습니다. 다시 로그인해주세요."])
        }
        
        let cleanURL = clientURL.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/$", with: "", options: .regularExpression)
        guard let url = URL(string: "\(cleanURL)/auth/v1/token?grant_type=refresh_token") else {
            throw NSError(domain: "SupabaseManager", code: -2, userInfo: [NSLocalizedDescriptionKey: "유효하지 않은 URL입니다."])
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(anonAPIKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body: [String: Any] = [
            "refresh_token": refreshToken
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw NSError(domain: "SupabaseManager", code: -3, userInfo: [NSLocalizedDescriptionKey: "서버 응답 오류가 발생했습니다."])
        }
        
        guard httpResponse.statusCode == 200 else {
            logout()
            throw NSError(domain: "SupabaseManager", code: httpResponse.statusCode, userInfo: [NSLocalizedDescriptionKey: "세션이 만료되었습니다. 다시 로그인해주세요."])
        }
        
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = json["access_token"] as? String,
              let newRefreshToken = json["refresh_token"] as? String else {
            logout()
            throw NSError(domain: "SupabaseManager", code: -4, userInfo: [NSLocalizedDescriptionKey: "서버 응답 데이터를 파싱하지 못했습니다."])
        }
        
        self.sessionAccessToken = token
        UserDefaults.standard.set(newRefreshToken, forKey: "sb-session-refresh-token")
    }
    
    // MARK: - Data: 활동 데이터 Upsert 동기화
    
    func syncEnergyData(history: [HealthKitManager.DailyEnergyData]) async throws {
        guard isLoggedIn else {
            throw NSError(domain: "SupabaseManager", code: -5, userInfo: [NSLocalizedDescriptionKey: "Supabase 세션이 만료되었습니다. 다시 로그인해주세요."])
        }
        guard !clientURL.isEmpty, !anonAPIKey.isEmpty else {
            throw NSError(domain: "SupabaseManager", code: -6, userInfo: [NSLocalizedDescriptionKey: "Supabase 설정이 만료되었습니다."])
        }
        
        do {
            try await performUpload(history: history)
        } catch let error as NSError where error.code == 401 {
            // JWT 만료(401) 에러 감지 시 토큰 자동 갱신 후 1회 재시도
            do {
                try await refreshSession()
                try await performUpload(history: history)
            } catch {
                throw error
            }
        }
    }
    
    private func performUpload(history: [HealthKitManager.DailyEnergyData]) async throws {
        guard let userId = sessionUserId, let token = sessionAccessToken else {
            throw NSError(domain: "SupabaseManager", code: -5, userInfo: [NSLocalizedDescriptionKey: "Supabase 세션 정보가 없습니다."])
        }
        
        let cleanURL = clientURL.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/$", with: "", options: .regularExpression)
        guard let url = URL(string: "\(cleanURL)/rest/v1/daily_energy?on_conflict=user_id,date") else {
            throw NSError(domain: "SupabaseManager", code: -7, userInfo: [NSLocalizedDescriptionKey: "유효하지 않은 API URL입니다."])
        }
        
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        
        let uploadArray = history.map { item -> [String: Any] in
            return [
                "user_id": userId,
                "date": df.string(from: item.date),
                "active_calories": item.active,
                "basal_calories": item.basal,
                "updated_at": ISO8601DateFormatter().string(from: Date())
            ]
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(anonAPIKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("resolution=merge-duplicates", forHTTPHeaderField: "Prefer")
        request.httpBody = try JSONSerialization.data(withJSONObject: uploadArray)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw NSError(domain: "SupabaseManager", code: -8, userInfo: [NSLocalizedDescriptionKey: "서버 응답 오류가 발생했습니다."])
        }
        
        // JWT 만료 등 인증 에러(401) 리턴 시
        if httpResponse.statusCode == 401 {
            throw NSError(domain: "SupabaseManager", code: 401, userInfo: [NSLocalizedDescriptionKey: "인증 토큰이 만료되었습니다."])
        }
        
        guard httpResponse.statusCode == 200 || httpResponse.statusCode == 201 || httpResponse.statusCode == 204 else {
            let errorMsg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["message"] as? String
                ?? "Supabase 데이터 동기화에 실패했습니다."
            throw NSError(domain: "SupabaseManager", code: httpResponse.statusCode, userInfo: [NSLocalizedDescriptionKey: errorMsg])
        }
        
        self.lastSyncDate = Date()
    }
}
