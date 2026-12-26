# Project status

## Step 4 plan

1. Connect the mechanic's online request list to real customer requests.
2. Let a mechanic submit an arrival estimate and visit/repair charges for a request.
3. Show matching mechanic offers to the request's customer.
4. Keep mechanic availability and offers private to their intended users, with
   emulator tests for each new Firestore field or collection.

Approved data boundary:

- Existing customer request documents remain readable only by their owner and
  admin, plus the mechanic assigned after the owner accepts an offer; missing
  document lookups reveal no data.
- An atomic, versioned `mechanic_requests` projection includes the request ID
  as its document ID, problem, vehicle, a coarse location rounded to a
  roughly-1-km grid, creation time, and status. It omits the exact point,
  location label, customer identity, and free-text note.
- Only signed-in, admin-approved mechanics marked online can list active,
  current-version feed entries. Older exact-location projections are hidden
  from mechanics until the customer retries the request and refreshes the
  minimized projection.
- Mechanic location is requested only when going online, used in memory to
  sort requests, and is not stored.
- Offers are immutable and visible only to the creating mechanic and the owner
  of the associated request.

Implemented and deployed to `highway-help-f0865` after explicit user approval.
Firestore emulator tests cover these rules. Firebase Storage remains off and
its rules are not deployed.

## Step 5 plan

1. Make the mechanic request feed coarse (about 1 km) and reject exact or
   malformed feed projections.
2. Keep exact request reads owner-only until an owner accepts an offer; then
   grant that accepted mechanic access to the exact location.
3. Persist customer offer acceptance atomically and show the accepted job to
   its mechanic. Keep the existing tracking/contact/chat demo boundaries.
4. Cover the security and acceptance behavior with emulator and Flutter tests,
   run all required checks, and commit once.

The Step 5 Firestore rules were deployed after explicit user approval. Do not
enable Storage or deploy Storage rules. Do not deploy other services.

## Step 6 plan and current verification

1. Persist the mechanic's accepted-job progress through Firestore and permit
   only the assigned, approved mechanic to advance the status in order.
2. Keep the start code readable only by the customer; validate the mechanic's
   arrival attempt in Firestore rules.
3. Store customer ratings in a participant-private, immutable request
   subcollection.
4. Limit repeated start-code guesses with a Firestore-enforced counter and
   15-minute lockout; leave payment, Storage, and chat integrations unchanged.

Implemented locally. `flutter analyze` passed, all 19 Flutter tests passed, and
all 20 Firestore/Storage rules tests passed against local emulators, including
the five-attempt lockout and post-lock recovery. Added the Step 6 status,
start-code, and rating path to the Android integration test, but could not run
that suite: `flutter devices` found only Linux and no Android emulator or
phone. The Firestore rules have not been deployed. No Storage or billing
changes were made.

## Outstanding before launch

- Customer/mechanic Firebase Auth + Firestore integration suite: NOT RUN on an
  Android emulator or phone; no Android emulator or connected device is
  available in this environment. The hosted GitHub Actions emulator job is
  configured but has not run yet.
- OTP login: NOT tested on a real phone.
- Location allowed: NOT tested on a real phone.
- Location denied: NOT tested on a real phone.
- GPS off: NOT tested on a real phone.
- Submit request and customer-visible status: NOT tested on a real phone.
- Retry after no internet: NOT tested on a real phone.
- Repeated taps / no duplicate request: NOT tested on a real phone.
- Request status display: NOT tested on a real phone.
- Customer cancellation: NOT tested on a real phone.
- Mechanic online/offline, live request visibility, and offer submission/customer
  visibility: NOT tested on a real phone.
- Customer offer acceptance and exact-location access: NOT tested on a real
  phone.
- Distance sorting and mechanic location permission/denial: NOT tested on a
  real phone.
- Photo selection and failure messaging: NOT tested on a real phone.
- Mechanic start-code verification and accepted → arrived → working → completed
  status progression: NOT tested on a real phone.
- Repeated wrong start-code attempts and the lockout message: NOT tested on a
  real phone.
- Customer rating submission: NOT tested on a real phone.
