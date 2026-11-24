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
	
	/// Guards `_isExecuting` and `_isFinished`. Never held while KVO notifications
	/// are sent, so observers are free to call back into this or any other operation.
	private let stateMutex = PosixMutex()
	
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
	
	/// Marks the operation as complete: sets `isExecuting` to `false`, then `isFinished`
	/// to `true`, in the order `OperationQueue` expects. Call this when the work is done.
	///
	/// Clearing `isExecuting` first means observers never see `isFinished == true` while
	/// `isExecuting` is still `true`. Safe to call more than once; later calls are no-ops.
	public final func finish() {
		isExecuting = false
		isFinished = true
	}

	/// Updates a state flag, wrapping the change in KVO notifications for the matching
	/// public property. Does nothing if the value is unchanged.
	///
	/// `stateMutex` is held only to read and write the flag, never while notifying, so KVO
	/// observers can't take part in a lock-order deadlock. A flag normally has a single
	/// writer; if two threads race to set the same flag to the same new value, both may
	/// pass the guard and notify.
	private func setState(_ newValue: Bool,
						  storage: ReferenceWritableKeyPath<AsynchronousOperationBase, Bool>,
						  notifying property: KeyPath<AsynchronousOperationBase, Bool>) {
		guard stateMutex.withLock({ self[keyPath: storage] != newValue }) else { return }
		willChangeValue(for: property)
		stateMutex.withLock { self[keyPath: storage] = newValue }
		didChangeValue(for: property)
	}
}
