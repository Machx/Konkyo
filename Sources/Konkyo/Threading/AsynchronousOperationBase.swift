///
/// Copyright 2020 Colin Wheeler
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


/// Operation Subclass that overrides isExecuting and isFinished while doing safe KVO.
///
/// Automatically setup Operation so isAsynchronous returns true and isExecuting and
/// isFinished are settable and automatically trigger KVO willChangeValue(for:) and
/// didChangeValue(for:) notifications
///
/// 1.0.0
open class AsynchronousOperationBase: Operation, @unchecked Sendable {
	
	open override var isAsynchronous: Bool {
		return true
	}
	
	/// Guards `_isExecuting` and `_isFinished`. Recursive so a KVO observer
	/// triggered under the lock can safely re-read the property.
	private let stateMutex = PosixMutex(type: .recursive)
	
	private var _isExecuting: Bool = false
	open override var isExecuting: Bool {
		get { stateMutex.withLock { _isExecuting } }
		set { setState(newValue, storage: \._isExecuting, notifying: \.isExecuting) }
	}
	
	private var _isFinished: Bool = false
	open override var isFinished: Bool {
		get { stateMutex.withLock { _isFinished } }
		set { setState(newValue, storage: \._isFinished, notifying: \.isFinished) }
	}
	
	/// Updates a state flag, wrapping the change in KVO notifications for the matching
	/// public property. Does nothing if the value is unchanged.
	///
	/// Notifications are sent while holding `stateMutex` so concurrent setters can't interleave
	/// their will/did pairs; this is why the mutex is recursive.
	private func setState(_ newValue: Bool,
						  storage: ReferenceWritableKeyPath<AsynchronousOperationBase, Bool>,
						  notifying property: KeyPath<AsynchronousOperationBase, Bool>) {
		stateMutex.withLock {
			guard self[keyPath: storage] != newValue else { return }
			willChangeValue(for: property)
			self[keyPath: storage] = newValue
			didChangeValue(for: property)
		}
	}
}
