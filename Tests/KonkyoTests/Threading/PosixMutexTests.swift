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
import Konkyo
import Testing

@Suite
struct PosixMutexTests {
	@Test("Test PosixMutex")
	func testMutex() {
		let mutex = PosixMutex()
		nonisolated(unsafe) var total = 0
		let iterations = Int.random(in: 15_000...20_000)
		DispatchQueue.concurrentPerform(iterations: iterations) { (index) in
			mutex.lock()
			total += index + 1 // Adjust because indexes start at 0.
			mutex.unlock()
		}

		let expected = (iterations * (iterations + 1)) / 2
		#expect(total == expected)
	}

	@Test("Test Recursive PosixMutex")
	func testRecursiveMutex() async {
		await confirmation(expectedCount: 1) { confirm in
			let mutex = PosixMutex(type: .recursive)

			DispatchQueue.global(qos: .background).sync {
				mutex.lock()
				mutex.lock()

				confirm()

				mutex.unlock()
				mutex.unlock()
			}
		}
	}

	@Test
	func tryLockTest() {
		let mutex = PosixMutex()
		#expect(mutex.tryLock() == true)
		#expect(mutex.tryLock() == false)
		mutex.unlock()
	}

	@Test("withLock executes the block")
	func testWithLockExecutesBlock() async {
		let mutex = PosixMutex()
		await confirmation(expectedCount: 1) { confirm in
			mutex.withLock {
				confirm()
			}
		}
	}

	@Test("withLock releases the lock after the block completes")
	func testWithLockReleasesLockAfterBlock() {
		let mutex = PosixMutex()
		mutex.withLock { }
		// If the lock was not released, this tryLock would fail.
		#expect(mutex.tryLock() == true)
		mutex.unlock()
	}

	@Test("tryLock(block:) executes block when lock is available")
	func testTryLockBlockExecutesWhenAvailable() async {
		let mutex = PosixMutex()
		await confirmation(expectedCount: 1) { confirm in
			mutex.tryLock {
				confirm()
			}
		}
	}

	@Test("tryLock(block:) does not execute block when already locked")
	func testTryLockBlockSkipsWhenAlreadyLocked() {
		let mutex = PosixMutex()
		mutex.lock()

		nonisolated(unsafe) var executed = false
		DispatchQueue.global().sync {
			mutex.tryLock {
				executed = true
			}
		}
		mutex.unlock()
		#expect(executed == false)
	}

	@Test("tryLock(block:) releases the lock after execution so a subsequent tryLock succeeds")
	func testTryLockBlockReleasesLock() {
		let mutex = PosixMutex()
		mutex.tryLock { }
		#expect(mutex.tryLock() == true)
		mutex.unlock()
	}

	@Test("Recursive mutex can be locked multiple times on the same thread without deadlock")
	func testRecursiveMutexAllowsMultipleLocksFromSameThread() {
		let mutex = PosixMutex(type: .recursive)
		mutex.lock()
		// A non-recursive mutex would fail here.
		#expect(mutex.tryLock() == true)
		mutex.unlock()
		mutex.unlock()
	}

	@Test("tryLock succeeds after unlock")
	func testTryLockAvailableAfterUnlock() {
		let mutex = PosixMutex()
		mutex.lock()
		mutex.unlock()
		#expect(mutex.tryLock() == true)
		mutex.unlock()
	}
	
	private struct TestError: Error {}
	
	@Test("withLock returns the body's value")
	func testWithLockReturnsValue() {
		let mutex = PosixMutex()
		#expect(mutex.withLock { 42 } == 42)
	}
	
	@Test("withLock releases the lock when the body throws")
	func testWithLockReleasesLockOnThrow() {
		let mutex = PosixMutex()
		#expect(throws: TestError.self) {
			try mutex.withLock { throw TestError() }
		}
		#expect(mutex.tryLock() == true)
		mutex.unlock()
	}
	
	@Test("tryLock returns the body's value when acquired and nil when not")
	func testTryLockBlockReturnValue() {
		let mutex = PosixMutex()
		#expect(mutex.tryLock { "ok" } == "ok")
		mutex.lock()
		let result: String? = mutex.tryLock { "ok" }
		#expect(result == nil)
		mutex.unlock()
	}
	
	@Test("tryLock releases the lock when the body throws")
	func testTryLockReleasesLockOnThrow() {
		let mutex = PosixMutex()
		#expect(throws: TestError.self) {
			try mutex.tryLock { throw TestError() }
		}
		#expect(mutex.tryLock() == true)
		mutex.unlock()
	}
}
