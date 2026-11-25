# Extensions

Konkyo adds small, focused extensions to several standard and system types.

---

## NSLock

**File:** `Extensions/NSLockExtensions.swift`

```swift
extension NSLock {
    func tryLock(_ withLock: () -> Void)
}
```

Attempts to acquire the lock without blocking. If successful, executes the closure and then unlocks. If the lock is already held, the call is a no-op.

```swift
let lock = NSLock()
lock.tryLock {
    // only runs if the lock was free
}
```

---

## Result

**File:** `Extensions/ResultExtensions.swift`

```swift
extension Result {
    var failureError: Failure? { get }
}
```

Extracts the associated error from a `.failure` case, or returns `nil` for `.success`. Useful in `guard`/`else` branches where pattern matching is already exhausted.

```swift
let result = await fetchData()
guard case .success = result else {
    if let error = result.failureError {
        logger.error("\(error)")
    }
    return
}
```

---

## String (Networking)

**File:** `Networking/NetworkingExtensions.swift`

```swift
extension String {
    var isValidURL: Bool { get }
}
```

Returns `true` when the string is an absolute URL. `URL(string:)` alone is very
permissive (it accepts relative paths and percent-encodes free text), so this also requires:

- a non-empty scheme
- a non-empty host when the URL has an authority (`scheme://…`), except for `file` URLs

```swift
"https://example.com".isValidURL      // true
"mailto:user@example.com".isValidURL  // true
"file:///Users/me/file.txt".isValidURL // true
"example.com".isValidURL              // false (no scheme)
"path/to/resource".isValidURL         // false (relative)
"https://".isValidURL                 // false (no host)
"not a url $$".isValidURL             // false
```

---

## UIApplication (iOS only)

**File:** `Extensions/UIApplicationExtensions.swift`  
**Availability:** UIKit only (`#if canImport(UIKit)`)

```swift
extension UIApplication {
    func getKeyWindow() -> UIWindow?
}
```

Returns the key `UIWindow` of the foreground-active scene, or `nil` if none can be found. If no active scene has a key window, foreground-inactive scenes (for example while the app switcher, Control Center or a system alert is showing) are searched next. Background scenes are never searched. Avoids the deprecated `keyWindow` property.

```swift
let window = UIApplication.shared.getKeyWindow()
```

---

## View (SwiftUI)

**File:** `SwiftUI/ViewExtension.swift`

```swift
extension View {
    var typeErased: AnyView { get }
}
```

Type-erases any `View` to `AnyView`. Shorthand for `AnyView(self)`.

> **Warning:** `AnyView` hides the concrete view type from SwiftUI, which defeats structural diffing and view identity. SwiftUI can no longer skip unchanged subtrees, and animations and transitions may behave unexpectedly. Prefer `@ViewBuilder`, generics, `some View`, or `Group` where possible, and only type erase when a single concrete type is genuinely required (for example, storing heterogeneous views in a collection).

```swift
let erased: AnyView = MyCustomView().typeErased
```
