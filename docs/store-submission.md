# Store submission — MuscleDesk 1.1.0 (build 103)

Both stores use the same app ID: `com.semgroup.gymmanagement`.
Public pages (both stores ask for them):

- Privacy policy: https://gym-api.semgroup.in/privacy-policy
- Account deletion: https://gym-api.semgroup.in/account-deletion (deletion is also inside the app)

Icons: `release/store/play-icon-512.png` (Play) and `release/store/app-store-icon-1024.png` (App Store; no transparency).

## Before either store

1. Backend deployed with the dependency security fixes (`npm install --omit=dev`, then restart).
2. **Reviewer account.** Reviewers cannot receive our SMS codes. Create one owner account that signs in with
   **email and password**, with a demo gym (a few members, plans, a payment). Put the email and password in
   the review notes of both stores. Do not use a real gym.
3. Atlas backups: confirm the cluster tier has backups (Flex/M10+). M0 (free) has none.

## Google Play (Android)

Upload `release/store/MuscleDesk-1.1.0-103.aab` (signed with the "MuscleDesk Upload" key; keep that key safe —
it cannot be replaced without Google support). Follow `docs/play-release.md`, `docs/play-data-safety.md` and
`docs/play-store-listing-draft.md`.

- New personal developer accounts must run a **closed test with at least 12 testers for 14 days** before
  production. Organisation accounts can go straight to production.
- Content rating questionnaire, target audience (18+ / not for children), ads: none.
- Every later upload needs a higher build number: bump `version:` in `pubspec.yaml` (e.g. `1.1.0+104`).

## App Store (iPhone)

1. App Store Connect → Apps → **+ New App**: platform iOS, name **MuscleDesk**, bundle ID
   `com.semgroup.gymmanagement` (register it under Certificates, IDs & Profiles → Identifiers first if it is
   not listed), SKU e.g. `muscledesk-ios`.
2. Upload the build: open `build/ios/archive/Runner.xcarchive` in Xcode → **Distribute App** →
   App Store Connect → Upload (or drag `build/ios/ipa/*.ipa` into the Transporter app).
3. App information: category **Health & Fitness** (secondary: Business), privacy policy URL above.
4. App Privacy ("nutrition label") — data linked to the user, used for app functionality, not for tracking:
   name, phone number, email address, photos (optional profile photo), purchase history (membership payments
   recorded by the gym), user ID, device ID (push notifications). No tracking, no ads.
5. Screenshots: 6.9" iPhone (1320×2868 or 1290×2796). Take them from the iOS Simulator
   (iPhone 17 Pro Max) with the demo gym.
6. Review notes: the reviewer account above, plus: "Members sign in by phone OTP; for review please use the
   email login on the sign-in screen. The QR check-in needs a gym QR, which the owner account can show
   from the sidebar (Gym QR)."
7. Export compliance is pre-answered in Info.plist (`ITSAppUsesNonExemptEncryption = false`; HTTPS only).

### Push notifications on iPhone

Included from build 101. Firebase app "MuscleDesk iOS" (project gym-management-44161) uses the team's APNs
auth key H789CTAW52 (team-scoped, shared with OneXhib — never revoke it). `ios/Runner/GoogleService-Info.plist`
is git-ignored like `google-services.json`: copy it from the Firebase console onto a new machine before building.
Pushes only arrive on a real iPhone (TestFlight or App Store build), not in the Simulator.
