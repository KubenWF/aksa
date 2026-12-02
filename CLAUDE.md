# Aksa

A personal spending tracker for one iPhone: SwiftUI, SwiftData, App Intents, iOS 17, no third-party libraries, no server. Not for the App Store; installed from the Mac on a free Apple ID.

- Apple Pay history cannot be read by an app. Payments arrive through the Shortcuts "Transaction" automation, which runs `LogPaymentIntent` (`Aksa/Intents/`). Its parameter names and types are what the user's automation is wired to: changing them breaks the automation until they set it up again.
- `Aksa.xcodeproj` is generated: change `project.yml`, then run `xcodegen`.
- Logic that can be wrong goes in `Aksa/Logic/` as plain Swift with tests in `AksaTests/` (Swift Testing).
- Tests: `xcodebuild test -scheme Aksa -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath build/sim`, then `xcrun simctl shutdown all`. SwiftData prints "CoreData: error: Failed to stat path" on a first launch; it is creating its folder.
- Phone: `xcodebuild build -scheme Aksa -destination 'id=<phone UDID>' -derivedDataPath build/ios-device -allowProvisioningUpdates`, then `xcrun devicectl device install app`. Install over the app, never delete it first: deleting it deletes the payments.
- A model change must migrate the data already on the phone. Add fields with defaults; do not rename or remove stored ones without a migration.
- Commit per milestone, after the user has tried it on the phone. Stage files by name.
