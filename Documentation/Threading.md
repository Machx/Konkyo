# Threading

Konkyo provides four threading primitives covering atomic access, mutual exclusion, condition-variable signalling, and async operation lifecycle management.

---

## Atomic\<Value\>

`Atomic<Value>` wraps any value and serializes all reads and writes through a lock, making the wrapped value safe to access from multiple threads. The lock and the value are stored inline in the `Atomic` object (it uses the standard library's `Synchronization.Mutex`), so creating one is a single heap allocation with no `DispatchQueue`.

```swift
let counter = Atomic(0)

// Thread-safe read
let current = counter.value

// Thread-safe mutation
counter.mutate { $0 += 1 }
```

**Notes:**
- Do not read via `.value` and then immediately call `.mutate` expecting the value not to have changed. Use `mutate` to both read and write atomically.
- Conforms to `Sendable` (marked `@unchecked` because the lock serializes access).
- Do not call `.value` or `.mutate` from inside a `mutate` closure on the same `Atomic`. The lock is not recursive, so this deadlocks.

---

## PosixMutex

`PosixMutex` is a thin, direct wrapper around `pthread_mutex_t`. It supports both normal and recursive initialization.

> **Note:** Konkyo's own types use the standard library's `Synchronization.Mutex` wherever a lock is only ever held for the duration of a closure (`Atomic`, `Debouncer`). `PosixMutex` stays on pthreads because it offers things `Synchronization.Mutex` cannot: separate `lock()`/`unlock()`, `tryLock()`, recursive locking, and the raw `pthread_mutex_t` that `Condition` needs for `pthread_cond_wait`. For new closure-only code, prefer `Synchronization.Mutex<Value>` and keep the protected state inside it.

```swift
let mutex = PosixMutex()                // normal mutex (default)
let recursive = PosixMutex(type: .recursive)

// Manual lock/unlock
mutex.lock()
defer { mutex.unlock() }

// Convenience with closure; returns the closure's value and
// unlocks even if the closure throws
let value = mutex.withLock {
    // critical section
    return 42
}

// Non-blocking attempt
if mutex.tryLock() {
    defer { mutex.unlock() }
    // ...
}

// Attempt + closure shorthand; returns nil if the lock was not acquired
let result = mutex.tryLock {
    // only runs if the lock was acquired
    return 42
}
```

**Notes:**
- Unlocking from a thread that did not acquire the lock is undefined behavior (matches `pthread_mutex_t` semantics).
- Properly destroys and deallocates the underlying pointer on `deinit`.
- Conforms to `Sendable` (marked `@unchecked`).

---

## Condition

`Condition` wraps a `pthread_cond_t` / `pthread_mutex_t` pair. It conforms to `NSLocking`, `Equatable`, `Hashable`, and `CustomDebugStringConvertible`.

```swift
let condition = Condition()
let named = Condition(name: "myCondition")  // optional name, used in debug output

// On the waiting thread — must hold the mutex first
condition.lock()
condition.wait()                // blocks indefinitely
condition.unlock()

// Timed wait — returns false on timeout or date in the past
condition.lock()
let signalled = condition.wait(until: Date().addingTimeInterval(5))
condition.unlock()

// Predicate waits guard against spurious wakeups; withLock handles locking
condition.withLock {
    condition.wait(while: { !isReady })
}

// On the signalling thread
condition.signal()     // wake one waiter
condition.broadcast()  // wake all waiters
```

**Notes:**
- Identity (`Equatable`) and hashing are based on the instance itself (`ObjectIdentifier`); `name` is only used in debug output.
- Intervals of roughly 31 years or more are treated as an indefinite wait.

---

## AsynchronousOperationBase

`AsynchronousOperationBase` is an `Operation` subclass that handles the boilerplate for asynchronous operations: it overrides `isAsynchronous` to return `true` and provides settable `isExecuting` / `isFinished` properties that automatically fire the required KVO notifications.

```swift
class MyOperation: AsynchronousOperationBase {
    override func start() {
        isExecuting = true
        Task {
            await doWork()
            finish()
        }
    }
}
```

**Notes:**
- Subclasses must call `finish()` to complete the operation and allow the owning `OperationQueue` to proceed. It sets `isExecuting = false` and then `isFinished = true`, in that order, and is safe to call more than once.
- Setting a property to its current value is a no-op (guarded with `guard != newValue`).
- KVO notifications are sent outside the internal lock, so observers may safely call into this or other operations.
