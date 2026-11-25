///
/// Copyright 2024 Colin Wheeler
///
/// Licensed under the Apache License, Version 2.0 (the "License");
/// you may not use this file except in compliance with the License.
/// You may obtain a copy of the License at
///
///     http://www.apache.org/licenses/LICENSE-2.0
///
/// Unless required by applicable law or agreed to in writing, software
/// distributed under the License is distributed on an "AS IS" BASIS,
/// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
/// See the License for the specific language governing permissions and
/// limitations under the License.

import Foundation

public protocol UserDefaultsProtocol {
	func object(forKey defaultName: String) -> Any?
	func set(_ value: Any?, forKey defaultName: String)
}

extension UserDefaults: UserDefaultsProtocol {}

// Shared instances: stored static properties aren't allowed in generic types,
// so these live at file scope rather than on `Preferences`.
private let preferencesEncoder = JSONEncoder()
private let preferencesDecoder = JSONDecoder()

/// Property wrapper that focuses on Access to the UserDefaults values.
@propertyWrapper public struct Preferences<Value: Codable> {
	public let key: String
	public let defaultValue: Value
	private let userDefaults: UserDefaultsProtocol

	public init(key: String, defaultValue: Value, userDefaults: UserDefaultsProtocol = UserDefaults.standard) {
		self.key = key
		self.defaultValue = defaultValue
		self.userDefaults = userDefaults
	}

	public var wrappedValue: Value {
		get {
			guard let data = userDefaults.object(forKey: key) as? Data else { return defaultValue }
			return (try? preferencesDecoder.decode(Value.self, from: data)) ?? defaultValue
		}
		set {
			guard let encoded = try? preferencesEncoder.encode(newValue) else { return }
			userDefaults.set(encoded, forKey: key)
		}
	}
}
