///
/// Copyright 2021 Colin Wheeler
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
import LoggingKit
import os.log

/// Rolling Dictionary is a Dictionary intended to only hold a rolling buffer of the last n keys set.
///
/// Rolling Dictionary is a Dictionary that is intended to hold a limited number of
/// records compared to Dictionary. You can use it like a regular dictionary by default
/// the max number of keys is Int.max. However if you set it to any other number it will
/// check to make sure it only has `<=` the ``limit`` of keys its been set to store. If it has
/// more then it will delete key value pairs by using the key ordering from oldest to
/// youngest until it has limit number of key/value pairs.
///
/// Iterating a Rolling Dictionary yields its key/value pairs ordered from oldest to youngest insertion.
public struct RollingDictionary<Key:Hashable,Value>:ExpressibleByDictionaryLiteral {
	// Array of keys stored to preserve the ordering.
	private var _keys: Array<Key>
	// Rolling Dictionary wraps around Dictionary providing additional functionality.
	private var _dictionary: Dictionary<Key,Value>
	// The max amount of Keys that an instance should store.
	private var _limit: Int
	
	/// Initializes an empty Rolling Dictionary with no key limit (the limit is `Int.max`).
	public init() {
		_keys = [Key]()
		_dictionary = [Key: Value]()
		_limit = Int.max
	}
	
	/// Initializes a Rolling Dictionary with a specified Key limit.
	/// - Parameter keyLimit: The maximum number of key/value pairs to configure the rolling dictionary with.
	///   Negative values are treated as `0`.
	public init(limit keyLimit: Int) {
		_keys = [Key]()
		_dictionary = [Key: Value]()
		_limit = Swift.max(0, keyLimit)
	}
	
	/// Initializes a Rolling Dictionary with a dictionary literal and Int.max Maximum number of key/value pairs.
	///
	/// If the literal repeats a key, the last value wins and the key keeps the position of its
	/// first occurrence, matching how assigning to an existing key through the subscript behaves.
	///
	/// - Parameter elements: The Dictionary literal for key/value pairs to initialize the structure with.
	public init(dictionaryLiteral elements: (Key, Value)...) {
		_limit = Int.max
		// do it this way to preserve ordering
		_dictionary = Dictionary<Key,Value>()
		_keys = [Key]()
		for (key,value) in elements {
			// Only record a key in the ordering the first time it is seen, otherwise
			// `_keys` would hold duplicates and desync from `_dictionary`.
			if _dictionary.updateValue(value, forKey: key) == nil {
				_keys.append(key)
			}
		}
	}
	
	public subscript(key: Key) -> Value? {
		get {
			_dictionary[key]
		}
		set {
			guard let newValue = newValue else {
				// Removing a value must also drop the key from the ordering,
				// otherwise `_keys` grows unbounded and can desync from
				// `_dictionary`, breaking the limit check and purging logic.
				if self._dictionary.removeValue(forKey: key) != nil {
					self._keys.removeAll { $0 == key }
				}
				return
			}
			let oldValue = self._dictionary.updateValue(newValue, forKey: key)
			if oldValue == nil {
				self._keys.append(key)
			}
			filterExcessEntries()
		}
	}
	
	/// Returns the keys in the dictionary, ordered from oldest to youngest insertion.
	///
	/// The first element is the next key that will be evicted when the limit is exceeded.
	/// Updating the value of an existing key does not change its position.
	public var keys: [Key] { _keys }
	
	/// Returns the values in the dictionary, in the same order as ``keys``.
	public var values: [Value] {
		_keys.compactMap { _dictionary[$0] }
	}

	/// The number of key/value pairs in the dictionary.
	public var count: Int { _keys.count }

	/// The maximum number of key/value pairs allowed in the dictionary.
	///
	/// If a Rolling Dictionary isn't configured with a limit this is `Int.max`.
	/// Lowering the limit below ``count`` immediately purges the oldest key/value pairs.
	/// Negative values are treated as `0`, which purges every entry.
	public var limit: Int {
		get { _limit }
		set {
			_limit = Swift.max(0, newValue)
			filterExcessEntries()
		}
	}

	/// Removes every key/value pair from the dictionary. The ``limit`` is unchanged.
	/// - Parameter keepCapacity: Whether to keep the underlying storage allocated for reuse.
	public mutating func removeAll(keepingCapacity keepCapacity: Bool = false) {
		_keys.removeAll(keepingCapacity: keepCapacity)
		_dictionary.removeAll(keepingCapacity: keepCapacity)
	}

	private mutating func filterExcessEntries() {
		guard _keys.count > _limit else { return }
		let excess = _keys.count - _limit
		// Drop the oldest keys from the dictionary. Key removal must not be
		// gated on the value being present, otherwise a missing value would
		// stall progress and spin this loop forever.
		for key in _keys.prefix(excess) {
			if let value = _dictionary.removeValue(forKey: key) {
				Log.general.debug("Removing value \(String(describing: value)) \(logLocation())")
			}
		}
		// Remove the oldest keys in a single O(n) shift rather than repeated
		// O(n) front removals.
		_keys.removeFirst(excess)
	}
}

extension RollingDictionary: Sequence {
	/// Iterates the key/value pairs of a Rolling Dictionary, from oldest to youngest insertion.
	public struct Iterator: IteratorProtocol {
		private var _remainingKeys: IndexingIterator<[Key]>
		private let _dictionary: [Key: Value]

		fileprivate init(keys: [Key], dictionary: [Key: Value]) {
			_remainingKeys = keys.makeIterator()
			_dictionary = dictionary
		}

		public mutating func next() -> (key: Key, value: Value)? {
			guard let key = _remainingKeys.next(),
				  let value = _dictionary[key] else { return nil }
			return (key, value)
		}
	}

	/// Returns an iterator over the contents of the dictionary at the time of this call.
	///
	/// Mutating the dictionary afterwards does not affect the returned iterator.
	public func makeIterator() -> Iterator {
		Iterator(keys: _keys, dictionary: _dictionary)
	}

	public var underestimatedCount: Int { count }
}
