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
receives access only after offer acceptance. Current Firestore rules are local
and have not been deployed. Firebase Storage remains off.

## Step 5

The app now includes:

- Atomically accepting an offer in Firestore
- Showing an accepted request and its exact location to the assigned,
  approved mechanic; the customer owner retains access
- Revealing a demo mechanic phone number after acceptance
- Existing mechanic tracking and customer-mechanic chat remain demos

## Step 6

The app now includes:

- Shared job status transitions
- Mechanic start-code verification
- Arrived, working, and completed actions
- Customer mechanic rating
- Demo rating submitted as paid/closed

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

The Standard Firestore database is created in `asia-south1` (Mumbai). Step 4
Firestore rules are local and have not been deployed. The Storage bucket is not
provisioned, and Storage has not been enabled.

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

## Run

```bash
flutter pub get
flutter run
```