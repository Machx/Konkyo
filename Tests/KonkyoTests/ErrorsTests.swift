///
/// Copyright 2026 Colin Wheeler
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

import Konkyo
import Testing
import Foundation

private enum DatabaseError: Error {
	case noRecordFound
	case connectionLost
}

private enum ProfileError: Error, TraceableError {
	case noSavedProfileError(DatabaseError)

	var containedError: Error? {
		switch self {
		case .noSavedProfileError(let error):
			return error
		}
	}
}

private enum AppError: Error, TraceableError {
	case loadingError(ProfileError)

	var containedError: Error? {
		switch self {
		case .loadingError(let error):
			return error
		}
	}
}

private struct WrapperError: Error, TraceableError {
	let containedError: Error?
}

private final class CyclicError: Error, TraceableError, @unchecked Sendable {
	var next: Error?
	var containedError: Error? { next ?? self }
}

private struct EndlessError: Error, TraceableError {
	let level: Int
	var containedError: Error? { EndlessError(level: level + 1) }
}

private struct PlainStructError: Error {
	let reason: String
}

private struct NetworkError: Error, TraceableError {
	let containedError: Error?
}

private enum RootError: Error, TraceableError {
	case wrapping(AppError)

	var containedError: Error? {
		switch self {
		case .wrapping(let error):
			return error
		}
	}
}

private enum TupleError: Error, TraceableError {
	case failed(reason: String, code: Int, underlying: DatabaseError)

	var containedError: Error? {
		switch self {
		case .failed(_, _, let error):
			return error
		}
	}
}

private struct LeafTraceableError: Error, TraceableError {
	var containedError: Error? { nil }
}

private enum OptionalPayloadError: Error, TraceableError {
	case failed(underlying: DatabaseError?)

	var containedError: Error? {
		switch self {
		case .failed(let error):
			return error
		}
	}
}

@Suite("TraceableError Tests")
struct ErrorsTests {

	@Test("Non-traceable error returns a single Type - case line")
	func testNonTraceableErrorSingleLine() async throws {
		let error = DatabaseError.noRecordFound
		#expect(error.traceableErrorDescription() == "DatabaseError - noRecordFound")
	}

	@Test("Two level chain indents the contained error once")
	func testTwoLevelChain() async throws {
		let error = ProfileError.noSavedProfileError(.noRecordFound)
		let expected = """
		ProfileError - noSavedProfileError
		└─ DatabaseError - noRecordFound
		"""
		#expect(error.traceableErrorDescription() == expected)
	}

	@Test("Three level chain matches the documented example format")
	func testThreeLevelChain() async throws {
		let error = AppError.loadingError(.noSavedProfileError(.noRecordFound))
		let expected = """
		AppError - loadingError
		└─ ProfileError - noSavedProfileError
		   └─ DatabaseError - noRecordFound
		"""
		#expect(error.traceableErrorDescription() == expected)
	}

	@Test("Different leaf case names are reflected in the description")
	func testDifferentLeafCase() async throws {
		let error = AppError.loadingError(.noSavedProfileError(.connectionLost))
		let expected = """
		AppError - loadingError
		└─ ProfileError - noSavedProfileError
		   └─ DatabaseError - connectionLost
		"""
		#expect(error.traceableErrorDescription() == expected)
	}

	@Test("Struct conforming to TraceableError still recurses correctly")
	func testStructTraceableError() async throws {
		let error = WrapperError(containedError: DatabaseError.noRecordFound)
		let lines = error.traceableErrorDescription().components(separatedBy: "\n")

		// The struct's own description is whatever String(describing:) produces
		// for it, so only assert on the parts this API controls: the type name
		// prefix on the first line, and the fully-formed leaf line.
		#expect(lines.count == 2)
		#expect(lines[0].hasPrefix("WrapperError - "))
		#expect(lines[1] == "└─ DatabaseError - noRecordFound")
	}

	@Test("Non-enum leaf error falls back to its full description")
	func testNonEnumLeafErrorDescription() async throws {
		let error = PlainStructError(reason: "disk full")
		let description = error.traceableErrorDescription()
		#expect(description.hasPrefix("PlainStructError - "))
		#expect(description.contains("disk full"))
	}

	@Test("Plain NSError with no underlying error is a single line")
	func testPlainNSErrorSingleLine() async throws {
		let error = NSError(domain: "com.konkyo.test", code: 42, userInfo: [:])
		#expect(error.traceableErrorDescription() == "NSError - com.konkyo.test (42)")
	}

	@Test("NSError recurses into its NSUnderlyingErrorKey error")
	func testNSErrorUnderlyingErrorKey() async throws {
		let underlying = NSError(domain: "com.konkyo.test.underlying", code: 7, userInfo: [:])
		let error = NSError(
			domain: "com.konkyo.test",
			code: 42,
			userInfo: [NSUnderlyingErrorKey: underlying]
		)
		let expected = """
		NSError - com.konkyo.test (42)
		└─ NSError - com.konkyo.test.underlying (7)
		"""
		#expect(error.traceableErrorDescription() == expected)
	}

	@Test("NSError recurses through multiple underlyingErrors levels")
	func testNSErrorMultipleUnderlyingErrorsLevels() async throws {
		let root = NSError(domain: "com.konkyo.test.root", code: 1, userInfo: [:])
		let middle = NSError(
			domain: "com.konkyo.test.middle",
			code: 2,
			userInfo: [NSUnderlyingErrorKey: root]
		)
		let top = NSError(
			domain: "com.konkyo.test.top",
			code: 3,
			userInfo: [NSUnderlyingErrorKey: middle]
		)
		let expected = """
		NSError - com.konkyo.test.top (3)
		└─ NSError - com.konkyo.test.middle (2)
		   └─ NSError - com.konkyo.test.root (1)
		"""
		#expect(top.traceableErrorDescription() == expected)
	}

	@Test("NSError chain ends when a TraceableError is reached")
	func testNSErrorWrappingTraceableError() async throws {
		let traceable = ProfileError.noSavedProfileError(.noRecordFound)
		let error = NSError(
			domain: "com.konkyo.test",
			code: 42,
			userInfo: [NSUnderlyingErrorKey: traceable]
		)
		let expected = """
		NSError - com.konkyo.test (42)
		└─ ProfileError - noSavedProfileError
		   └─ DatabaseError - noRecordFound
		"""
		#expect(error.traceableErrorDescription() == expected)
	}

	@Test("Custom NSError subclass reports its own type name")
	func testCustomNSErrorSubclass() async throws {
		final class CustomNSError: NSError, @unchecked Sendable {}
		let error = CustomNSError(domain: "com.konkyo.test.custom", code: 99, userInfo: [:])
		#expect(error.traceableErrorDescription() == "CustomNSError - com.konkyo.test.custom (99)")
	}

	@Test("Four level chain indents each additional level correctly")
	func testFourLevelChain() async throws {
		let error = RootError.wrapping(.loadingError(.noSavedProfileError(.noRecordFound)))
		let expected = """
		RootError - wrapping
		└─ AppError - loadingError
		   └─ ProfileError - noSavedProfileError
		      └─ DatabaseError - noRecordFound
		"""
		#expect(error.traceableErrorDescription() == expected)
	}

	@Test("Enum case with multiple associated values only reports the case name")
	func testEnumCaseWithMultipleAssociatedValues() async throws {
		let error = TupleError.failed(reason: "disk full", code: 13, underlying: .connectionLost)
		let expected = """
		TupleError - failed
		└─ DatabaseError - connectionLost
		"""
		#expect(error.traceableErrorDescription() == expected)
	}

	@Test("TraceableError chain transitions into NSError formatting for its contained error")
	func testTraceableErrorWrappingNSError() async throws {
		let underlying = NSError(domain: "com.konkyo.test.network", code: 500, userInfo: [:])
		let error = NetworkError(containedError: underlying)
		let expected = """
		NetworkError - \(String(describing: error))
		└─ NSError - com.konkyo.test.network (500)
		"""
		#expect(error.traceableErrorDescription() == expected)
	}

	@Test("NSMultipleUnderlyingErrorsKey is followed, taking only the first error and ignoring the rest")
	func testNSErrorMultipleUnderlyingErrorsKey() async throws {
		let first = NSError(domain: "com.konkyo.test.first", code: 1, userInfo: [:])
		let second = NSError(domain: "com.konkyo.test.second", code: 2, userInfo: [:])
		let error = NSError(
			domain: "com.konkyo.test",
			code: 42,
			userInfo: [NSMultipleUnderlyingErrorsKey: [first, second]]
		)
		let expected = """
		NSError - com.konkyo.test (42)
		└─ NSError - com.konkyo.test.first (1)
		"""
		#expect(error.traceableErrorDescription() == expected)
	}

	@Test("NSError chain stops when NSUnderlyingErrorKey holds a non-Error value")
	func testNSErrorUnderlyingErrorKeyNotAnError() async throws {
		let error = NSError(
			domain: "com.konkyo.test",
			code: 42,
			userInfo: [NSUnderlyingErrorKey: "not an error"]
		)
		#expect(error.traceableErrorDescription() == "NSError - com.konkyo.test (42)")
	}

	@Test("A reference-type error that contains itself stops instead of looping forever")
	func testSelfReferentialErrorTerminates() async throws {
		let error = CyclicError()
		error.next = error
		let lines = error.traceableErrorDescription().split(separator: "\n")
		#expect(lines.count == 2)
		#expect(lines[0].hasPrefix("CyclicError - "))
		#expect(lines[1] == "└─ … (cycle detected)")
	}

	@Test("A cycle through multiple reference-type errors is detected")
	func testMultiErrorCycleTerminates() async throws {
		let first = CyclicError()
		let second = CyclicError()
		first.next = second
		second.next = first
		let lines = first.traceableErrorDescription().split(separator: "\n")
		#expect(lines.count == 3)
		#expect(lines[0].hasPrefix("CyclicError - "))
		#expect(lines[1].hasPrefix("└─ CyclicError - "))
		#expect(lines[2] == "   └─ … (cycle detected)")
	}

	@Test("An endlessly generated chain is truncated at the maximum depth")
	func testEndlessChainIsTruncated() async throws {
		let lines = EndlessError(level: 0).traceableErrorDescription().split(separator: "\n")
		// 100 described levels followed by one truncation marker.
		#expect(lines.count == 101)
		#expect(lines.last?.hasSuffix("… (truncated at 100 levels)") == true)
	}

	@Test("A long chain below the maximum depth is not truncated")
	func testLongChainBelowLimitIsComplete() async throws {
		var error: Error = DatabaseError.noRecordFound
		for _ in 0..<49 {
			error = WrapperError(containedError: error)
		}
		let lines = error.traceableErrorDescription().split(separator: "\n")
		#expect(lines.count == 50)
		#expect(!lines.contains { $0.contains("…") })
		#expect(lines.last?.hasSuffix("DatabaseError - noRecordFound") == true)
	}

	// URLError and CocoaError are stored in an `Error` existential as their backing NSError,
	// so they are described (and unwrapped) exactly like any other NSError.

	@Test("URLError is described by domain and code and not by its full dump")
	func testURLErrorDescription() async throws {
		let error = URLError(.notConnectedToInternet)
		#expect(error.traceableErrorDescription() == "NSError - NSURLErrorDomain (-1009)")
	}

	@Test("CocoaError is described by domain and code")
	func testCocoaErrorDescription() async throws {
		let error = CocoaError(.fileNoSuchFile)
		#expect(error.traceableErrorDescription() == "NSError - NSCocoaErrorDomain (4)")
	}

	@Test("URLError follows its underlying error")
	func testURLErrorFollowsUnderlyingError() async throws {
		let posix = NSError(domain: NSPOSIXErrorDomain, code: 61, userInfo: [:])
		let error = URLError(.cannotConnectToHost, userInfo: [NSUnderlyingErrorKey: posix])
		let expected = """
		NSError - NSURLErrorDomain (-1004)
		└─ NSError - NSPOSIXErrorDomain (61)
		"""
		#expect(error.traceableErrorDescription() == expected)
	}

	@Test("TraceableError can wrap a URLError that wraps a CocoaError")
	func testTraceableWrapsURLErrorWrapsCocoaError() async throws {
		let cocoa = CocoaError(.fileReadNoSuchFile)
		let url = URLError(.cannotOpenFile, userInfo: [NSUnderlyingErrorKey: cocoa])
		let error = WrapperError(containedError: url)
		let lines = error.traceableErrorDescription().split(separator: "\n")
		#expect(lines.count == 3)
		#expect(lines[1] == "└─ NSError - NSURLErrorDomain (-3001)")
		#expect(lines[2] == "   └─ NSError - NSCocoaErrorDomain (260)")
	}

	@Test("Traceable error with a nil containedError ends the chain on one line")
	func testNilContainedErrorSingleLine() async throws {
		#expect(LeafTraceableError().traceableErrorDescription() == "LeafTraceableError - LeafTraceableError()")
	}

	@Test("Traceable wrapper around a nil-returning traceable leaf ends cleanly")
	func testWrapperAroundNilLeaf() async throws {
		let error = WrapperError(containedError: LeafTraceableError())
		let lines = error.traceableErrorDescription().split(separator: "\n")
		#expect(lines.count == 2)
		#expect(lines.last == "└─ LeafTraceableError - LeafTraceableError()")
	}

	@Test("Enum with optional payload stops on nil and continues when present")
	func testOptionalPayloadError() async throws {
		let none = OptionalPayloadError.failed(underlying: nil)
		#expect(none.traceableErrorDescription() == "OptionalPayloadError - failed")

		let some = OptionalPayloadError.failed(underlying: .noRecordFound)
		#expect(some.traceableErrorDescription() == """
		OptionalPayloadError - failed
		└─ DatabaseError - noRecordFound
		""")
	}

	@Test("Ordinary Swift errors are still not reported as NSError lines")
	func testPlainSwiftErrorNotTreatedAsNSError() async throws {
		#expect(DatabaseError.noRecordFound.traceableErrorDescription() == "DatabaseError - noRecordFound")
	}
}
