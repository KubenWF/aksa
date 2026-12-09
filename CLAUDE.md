# Aksa

A personal life app for one iPhone (money, gym trainings, diet): SwiftUI, SwiftData, App Intents, iOS 17, no third-party libraries, no server. Not for the App Store; installed from the Mac on a free Apple ID.

- Apple Pay history cannot be read by an app. Payments arrive through the Shortcuts "Transaction" automation, which runs `LogPaymentIntent` (`Aksa/Intents/`). Its parameter names and types are what the user's automation is wired to: changing them breaks the automation until they set it up again. Keep every parameter optional: with Run Immediately, a missing required value makes Shortcuts skip the action silently, losing the payment.
- `Aksa.xcodeproj` is generated: change `project.yml`, then run `xcodegen`.
- The look is in `Aksa/Views/Theme.swift`: near-black, near-white and pink, Helvetica Neue and JetBrains Mono, square corners, always light. Only fonts with an open licence go in the repo, which is public, as is everything else here: no team or device IDs, no real payments or subscriptions.
- A subscription becomes a `Payment` when its date comes (`SubscriptionBook`), so past payments keep their price.
- A session holds copies of its training's exercises, and starts from the numbers last done, matched by exercise name in any training (`SessionPlan`). Whatever is stored also goes in `Backup`, whose columns are read by name so that older files still restore.
- Logic that can be wrong goes in `Aksa/Logic/` as plain Swift with tests in `AksaTests/` (Swift Testing).
- Tests: `xcodebuild test -scheme Aksa -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath build/sim`, booting that simulator first, then `xcrun simctl shutdown` of that one device. Never `shutdown all`: other sessions (Tamyr) test on simulators at the same time, and a run ended by signal TERM is usually theirs shutting down yours; run it again. SwiftData prints "CoreData: error: Failed to stat path" on a first launch; it is creating its folder.
- Phone: `xcodebuild build -scheme Aksa -destination 'id=<phone UDID>' -derivedDataPath build/ios-device -allowProvisioningUpdates`, then `xcrun devicectl device install app`. Install over the app, never delete it first: deleting it deletes the payments.
- A model change must migrate the data already on the phone. Add fields with defaults; do not rename or remove stored ones without a migration.
- Commit per milestone, after the user has tried it on the phone. Stage files by name.
