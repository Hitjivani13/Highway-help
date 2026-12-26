# Project status

## Step 4 plan

1. Connect the mechanic's online request list to real customer requests.
2. Let a mechanic submit an arrival estimate and visit/repair charges for a request.
3. Show matching mechanic offers to the request's customer.
4. Keep mechanic availability and offers private to their intended users, with
   emulator tests for each new Firestore field or collection.

Approved data boundary:

- Existing customer request documents remain readable only by their owner and
  admin; non-existent document lookups reveal no data.
- An atomic `mechanic_requests` projection includes request ID (document ID),
  problem, vehicle, precise location, location label, created time, and status.
  It omits customer identity and free-text note.
- Only signed-in, admin-approved mechanics marked online can list active feed
  entries. Customer owners can read their own projection.
- Mechanic location is requested only when going online, used in memory to
  sort requests, and is not stored.
- Offers are immutable and visible only to the creating mechanic and the owner
  of the associated request.

Implemented locally. Firestore emulator tests cover these rules. The updated
Firestore rules have NOT been deployed; deployment requires a separate user
request. Firebase Storage remains off and its rules are not deployed.

## Outstanding before launch

- OTP login: NOT tested on a real phone.
- Location allowed: NOT tested on a real phone.
- Location denied: NOT tested on a real phone.
- GPS off: NOT tested on a real phone.
- Submit request: NOT tested on a real phone.
- Retry after no internet: NOT tested on a real phone.
- Repeated taps / no duplicate request: NOT tested on a real phone.
- Request status display: NOT tested on a real phone.
- Customer cancellation: NOT tested on a real phone.
- Mechanic online/offline, live request visibility, and offer submission/customer
  visibility: NOT tested on a real phone.
- Distance sorting and mechanic location permission/denial: NOT tested on a
  real phone.
- Photo selection and failure messaging: NOT tested on a real phone.
