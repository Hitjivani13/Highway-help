# Highway Help

A structured Flutter application for roadside help in India. Customer help
requests and Step 4 mechanic availability/offers use Firestore. Later workflow
stages still contain demo interactions.

## Step 1

The current app includes:

- Customer and mechanic role selection
- Customer problem choices
- Dummy customer request status
- Dummy nearby mechanic requests
- Shared app theme and basic project structure

## Step 2

The app now includes:

- Customer or mechanic role selection
- Indian 10-digit phone validation
- Firebase phone OTP verification
- Name and optional customer vehicle fields
- User profile creation in Firestore
- Mechanic profiles start with pending approval

Enable Phone sign-in in Firebase Console before requesting OTPs. Android phone
verification also needs the app's signing certificate SHA-1/SHA-256 fingerprints
registered in Firebase.

## Step 3

The customer can now:

- Choose a roadside problem
- Choose a bike, car, or truck
- Request location permission only after being told why it is needed
- See recovery guidance if permission is denied or GPS is off
- Add an optional photo, compressed before private upload
- Submit a Firestore request with a server-confirmed `requested` status
- Retry a failed submission without creating duplicate requests
- View the request status and cancel while it is still `requested`

An optional photo upload failure does not invalidate the request. The Storage
bucket has not been provisioned and its rules have not been deployed; if an
optional photo upload fails, the customer is told it was not uploaded.

Request security rules have local emulator tests. Run them with:

```bash
npm install
firebase emulators:exec --project demo-highway-help --only firestore,storage "npm test"
```

## Step 4

The mechanic flow now includes:

- Firestore-backed online/offline availability for admin-approved mechanics
- Foreground location request only when going online; coordinates are kept in
  memory to sort requests by distance and are not saved for mechanics
- A minimal live request feed (problem, vehicle, roughly 1-km location) visible
  only to approved mechanics while online; customer identity, exact location,
  location label, and free-text note are not included
- Firestore-backed visit charge, repair charge, and arrival-time offers
- Customer offer list for their own request

The customer owner retains access to the exact location; the selected mechanic
receives access only after offer acceptance. Firestore rules have been deployed
to `highway-help-f0865`. Firebase Storage remains off.

## Step 5

The app now includes:

- Atomically accepting an offer in Firestore
- Showing an accepted request and its exact location to the assigned,
  approved mechanic; the customer owner retains access
- Revealing a demo mechanic phone number after acceptance
- Existing mechanic tracking and customer-mechanic chat remain demos

### Verification status

| Test or setup check | Status | Where |
| --- | --- | --- |
| Firestore Standard database in `asia-south1` | PASS | Firebase CLI check |
| Phone sign-in provider enabled | PASS (user-confirmed) | Firebase Console |
| Two Firebase Auth test phone numbers configured | PASS (user-confirmed) | Firebase Console |
| Android SHA-1/SHA-256 registered | PASS (user-confirmed) | Firebase Console |
| Flutter unit/widget suite (19 tests) | PASS | Linux `flutter test` |
| Mechanic self-approval denied (`mechanics cannot set their own approval flag`) | PASS | Firestore rules emulator |
| Coarse mechanic feed (`only approved online mechanics can list the minimized request feed`) | PASS | Firestore rules emulator |
| Exact location only after acceptance (`exact request location is private until its offer is accepted`) | PASS | Firestore rules emulator |
| Firestore and Storage rules suite (20 tests) | PASS | Local Firestore and Storage emulators only; Storage was not enabled or deployed |
| Emulator: two mechanics accept concurrently | PASS | Firebase Firestore emulator |
| Emulator: cancellation races offer submission | PASS | Firebase Firestore emulator |
| Start-code privacy (`only the customer can read the start code`) | PASS | Firestore rules emulator |
| Mechanic status progression (`assigned mechanic must use the start code and advance job status in order`) | PASS | Firestore rules emulator; Flutter widget test |
| Five wrong start-code attempts trigger a 15-minute lockout | PASS | Firestore rules emulator (`five start-code failures lock arrival attempts for 15 minutes`) |
| Customer rating privacy and immutability (`completed job ratings are owner-created, immutable, and participant-private`) | PASS | Firestore rules emulator |
| Customer/mechanic app integration suite | NOT TESTED locally; CI job configured | Hosted Android emulator job, first run pending |
| Release app can connect to test emulators | PASS: no production emulator wiring; test harness rejects release mode | Source/config review |
| Real-phone OTP login | NOT TESTED | Real Android phone |
| Real-phone location allowed | NOT TESTED | Real Android phone |
| Real-phone location denied | NOT TESTED | Real Android phone |
| Real-phone GPS off | NOT TESTED | Real Android phone |
| Real-phone request submit/status | NOT TESTED | Real Android phone |
| Real-phone no-internet retry | NOT TESTED | Real Android phone |
| Real-phone repeated taps/no duplicate | NOT TESTED | Real Android phone |
| Real-phone customer cancellation | NOT TESTED | Real Android phone |
| Real-phone mechanic online and request feed | NOT TESTED | Real Android phone |
| Real-phone mechanic location permission and distance sorting | NOT TESTED | Real Android phone |
| Real-phone offer submission and customer visibility | NOT TESTED | Real Android phone |
| Real-phone offer acceptance and exact-location access | NOT TESTED | Real Android phone |
| Real-phone optional photo/failure behavior | NOT TESTED | Real Android phone |
| Real-phone mechanic start-code verification and job status progression | NOT TESTED | Real Android phone |
| Real-phone repeated wrong start-code attempts and 15-minute lockout | NOT TESTED | Real Android phone |
| Real-phone customer rating submission | NOT TESTED | Real Android phone |

### Demo-only screens

- **Contact:** the post-acceptance mechanic phone number is a hard-coded demo
  value. A real flow needs a verified mechanic contact field, user consent,
  access limited to the accepted job, and appropriate abuse/privacy controls.
- **Tracking:** the displayed tracking location and job progression are local
  demo state. A real flow needs authorized mechanic location updates, a
  live transport/store, freshness and permission handling, and rules that let
  only the customer and assigned mechanic read that job's updates.
- **Chat:** messages are kept in local in-memory demo state. A real flow needs
  per-job Firestore messages, participant-only read/write rules, validation,
  retention/moderation decisions, and optionally push notifications.

These are not being implemented in this testing pass.

## Step 6

The app now includes:

- Firestore-backed mechanic job progress: accepted → arrived → working →
  completed
- A customer-only four-digit start code; the assigned mechanic submits it at
  arrival and Firestore rules verify it without exposing the saved code. Five
  consecutive guesses trigger a 15-minute lockout.
- Customer ratings stored under the request, readable only by the customer and
  assigned mechanic, and immutable after submission
- Emulator coverage for code privacy/verification, ordered status changes, and
  rating privacy/immutability

Payment and chat remain demo flows. These Step 6 Firestore rule changes have
not been deployed; deployment requires separate approval. Storage remains off.

## Step 7

The app now includes:

- Cash payment confirmation
- Razorpay test checkout UI through the `razorpay_flutter` SDK
- Public test key provided only through `--dart-define`
- Extra-charge approval before payment
- Payment status kept separate from checkout success messages

Payment capture and verification are not production-ready; server-side order
creation, signature verification, and webhooks are still required.

## Step 8

The app now includes:

- Admin role entry
- Mechanic approval and rejection controls
- Job overview
- Complaint resolution controls
- Starter [Firestore rules](./firestore.rules)
- Starter [Storage rules](./storage.rules)

The Standard Firestore database is in `asia-south1` (Mumbai). Firestore rules
were deployed after explicit approval. The Storage bucket is not provisioned,
and Storage has not been enabled.

## Step 9

The customer app now includes:

- Nearby petrol pump and charging station demo list
- All, petrol, and charging filters
- Distance and open-status labels
- OpenStreetMap search links
- A demo-places notice until live map data is connected

## Step 10

Before a real release, test on real Android phones:

- OTP verification on a weak 3G/4G/mobile-data connection
- Request submit, photo selection, and location permission
- Mechanic online/offline mode and offer submission
- Offer acceptance, chat, tracking, and start-code entry
- Cash and Razorpay test payment flows
- App use while switching between Wi-Fi and mobile data
- Airplane mode: confirm the offline banner appears and Retry works
- Low-battery and low-storage behavior

Real-device results should be recorded for 10–15 test sessions. A successful
widget test does not prove real-phone behavior.

## Firebase setup still needed

- Enable Phone as a sign-in provider in Firebase Authentication.
- Add Android signing SHA-1 and SHA-256 fingerprints in Firebase project
  settings.
- Configure iOS APNs for phone authentication before testing on iPhones.
- The default Standard Firestore database is in `asia-south1` (Mumbai).
- Ask before deploying Firestore rules. Storage setup/deployment requires
  separate approval.

Real-phone results and outstanding launch checks are tracked in
[docs/STATUS.md](./docs/STATUS.md).

## Local Android integration tests

The customer/mechanic integration tests use only the Auth and Firestore
emulators under the demo project ID `demo-highway-help`. They do not connect to
the production Firebase project. From an Android emulator with the app's
development prerequisites installed, run:

```bash
firebase emulators:exec --project demo-highway-help --only auth,firestore \
  "flutter test --dart-define=FIREBASE_EMULATOR_HOST=10.0.2.2 -d YOUR_ANDROID_DEVICE_ID integration_test/customer_mechanic_flows_test.dart"
```

The test harness throws if run in release mode. Emulator connections exist only
in `integration_test/`; production app startup remains unchanged.

## Continuous integration

The [GitHub Actions workflow](./.github/workflows/ci.yml) runs `flutter analyze`,
`flutter test`, and the rules emulator suite on every push and pull request. It
also runs the app integration suite in a hosted Android emulator against only
the Auth and Firestore emulators. The rules job starts a local Storage emulator
only because the existing rules tests cover Storage rules; it does not enable
or deploy Firebase Storage.

## Run

```bash
flutter pub get
flutter run
```