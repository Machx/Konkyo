///
/// Copyright 2023 Colin Wheeler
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

import SwiftUI

public extension View {

	/// Returns a type erased version of the view.
	///
	/// - Warning: This wraps the view in an `AnyView`, which hides its concrete type from
	///   SwiftUI. That defeats structural diffing and view identity, so SwiftUI can no
	///   longer skip unchanged subtrees, and animations and transitions may behave
	///   unexpectedly. Prefer `@ViewBuilder`, generics, `some View`, or `Group` where
	///   possible, and only type erase when a single concrete type is genuinely required
	///   (for example, storing heterogeneous views in a collection).
	var typeErased: AnyView {
		AnyView(self)
	}
}
