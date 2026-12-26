import assert from "node:assert/strict";
import fs from "node:fs";
import { after, before, beforeEach, test } from "node:test";
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from "@firebase/rules-unit-testing";
import {
  GeoPoint,
  Timestamp,
  collection,
  doc,
  getDocs,
  getDoc,
  query,
  runTransaction,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from "firebase/firestore";
import {
  getBytes,
  ref,
  uploadBytes,
} from "firebase/storage";

const projectId = "demo-highway-help";
const startCode = "4821";
let environment;

const requestData = (customerId, overrides = {}) => ({
  customerId,
  problem: "Puncture",
  vehicleType: "bike",
  location: new GeoPoint(22.3039, 70.8022),
  locationLabel: "22.30390, 70.80220",
  note: "",
  status: "requested",
  createdAt: serverTimestamp(),
  updatedAt: serverTimestamp(),
  ...overrides,
});

const projectionData = (data, overrides = {}) => ({
  problem: data.problem,
  vehicleType: data.vehicleType,
  location: new GeoPoint(22.30, 70.80),
  createdAt: data.createdAt,
  status: data.status,
  projectionVersion: 2,
  ...overrides,
});

const createRequest = (context, id, data) => {
  const firestore = context.firestore();
  const batch = writeBatch(firestore);
  batch.set(doc(firestore, "requests", id), data);
  batch.set(
    doc(firestore, "mechanic_requests", id),
    projectionData(data),
  );
  batch.set(
    doc(firestore, "requests", id, "private", "start_code"),
    { code: startCode },
  );
  return batch.commit();
};

const createMechanicProfile = async (
  mechanicId,
  { approvalStatus = "approved", online = true } = {},
) => {
  await environment.withSecurityRulesDisabled(async (context) => {
    const firestore = context.firestore();
    await setDoc(doc(firestore, "users", mechanicId), {
      name: `Mechanic ${mechanicId}`,
      phone: "+919876543210",
      role: "mechanic",
    });
    await setDoc(doc(firestore, "mechanics", mechanicId), {
      id: mechanicId,
      approvalStatus,
      services: [],
      online,
      rating: 0,
    });
  });
};

const offerData = (mechanicId, overrides = {}) => ({
  mechanicId,
  mechanicName: `Mechanic ${mechanicId}`,
  visitCharge: 300,
  repairCharge: 450,
  arrivalMinutes: 20,
  createdAt: serverTimestamp(),
  ...overrides,
});

const cancelRequest = (context, id) => {
  const firestore = context.firestore();
  const batch = writeBatch(firestore);
  batch.update(doc(firestore, "requests", id), {
    status: "cancelled",
    cancelledAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });
  batch.update(doc(firestore, "mechanic_requests", id), {
    status: "cancelled",
  });
  return batch.commit();
};

const recordStartCodeAttempt = (
  context,
  requestId,
  attemptId,
  code,
  attemptNumber,
) => {
  const firestore = context.firestore();
  const batch = writeBatch(firestore);
  const update = {
    startCodeAttempts: attemptNumber,
    startCodeLastAttemptId: attemptId,
    updatedAt: serverTimestamp(),
  };
  if (attemptNumber >= 5) {
    update.startCodeLockedAt = serverTimestamp();
  }
  batch.set(
    doc(firestore, "requests", requestId, "start_code_attempts", attemptId),
    { code, attemptedAt: serverTimestamp() },
  );
  batch.update(doc(firestore, "requests", requestId), update);
  return batch.commit();
};

before(async () => {
  environment = await initializeTestEnvironment({
    projectId,
    firestore: {
      rules: fs.readFileSync("firestore.rules", "utf8"),
    },
    storage: {
      rules: fs.readFileSync("storage.rules", "utf8"),
    },
  });
});

beforeEach(async () => {
  await environment.clearFirestore();
  await environment.clearStorage();
});

after(async () => {
  await environment.cleanup();
});

test("customers can create only their own requested job", async () => {
  const customer = environment.authenticatedContext("customer-a", {
    phone_number: "+919876543210",
  });
  const otherCustomer = environment.authenticatedContext("customer-b", {
    phone_number: "+919876543211",
  });

  await assertSucceeds(
    createRequest(customer, "request-a", requestData("customer-a")),
  );
  await assertFails(
    createRequest(otherCustomer, "request-b", requestData("customer-a")),
  );
  await assertFails(
    createRequest(
      customer,
      "request-c",
      requestData("customer-a", { status: "offered" }),
    ),
  );
  await assertFails(
    setDoc(
      doc(customer.firestore(), "requests", "request-without-feed"),
      requestData("customer-a"),
    ),
  );
});

test("customers can read only their own request", async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    await createRequest(
      context,
      "request-a",
      requestData("customer-a"),
    );
  });

  const owner = environment.authenticatedContext("customer-a");
  const other = environment.authenticatedContext("customer-b");
  await assertSucceeds(
    getDoc(doc(owner.firestore(), "requests", "request-a")),
  );
  await assertFails(
    getDoc(doc(other.firestore(), "requests", "request-a")),
  );
  await assertSucceeds(
    getDocs(
      query(
        collection(owner.firestore(), "requests"),
        where("customerId", "==", "customer-a"),
      ),
    ),
  );
  await assertFails(
    getDoc(doc(other.firestore(), "mechanic_requests", "request-a")),
  );
});

test("customers cannot publish a projection for another customer's request", async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    await createRequest(context, "request-a", requestData("customer-a"));
  });

  const otherCustomer = environment.authenticatedContext("customer-b");
  await assertFails(
    setDoc(
      doc(otherCustomer.firestore(), "mechanic_requests", "request-a"),
      {
        ...projectionData(requestData("customer-a")),
        problem: "Towing",
        vehicleType: "truck",
      },
    ),
  );
});

test("customers cannot expose exact coordinates in the mechanic feed", async () => {
  const customer = environment.authenticatedContext("customer-a");
  const firestore = customer.firestore();
  const batch = writeBatch(firestore);
  const data = requestData("customer-a");
  batch.set(doc(firestore, "requests", "request-exact"), data);
  batch.set(
    doc(firestore, "mechanic_requests", "request-exact"),
    projectionData(data, { location: data.location }),
  );
  await assertFails(batch.commit());
});

test("legacy exact-location feed records stay private until owner refreshes them", async () => {
  const data = requestData("customer-a", {
    createdAt: Timestamp.now(),
    updatedAt: Timestamp.now(),
  });
  await environment.withSecurityRulesDisabled(async (context) => {
    const firestore = context.firestore();
    const legacyProjection = projectionData(data, {
      location: data.location,
      locationLabel: data.locationLabel,
    });
    delete legacyProjection.projectionVersion;
    await setDoc(doc(firestore, "requests", "legacy-request"), data);
    await setDoc(
      doc(firestore, "mechanic_requests", "legacy-request"),
      legacyProjection,
    );
  });
  await createMechanicProfile("approved-online");

  const mechanic = environment.authenticatedContext("approved-online");
  const customer = environment.authenticatedContext("customer-a");
  const feedPath = ["mechanic_requests", "legacy-request"];
  await assertFails(getDoc(doc(mechanic.firestore(), ...feedPath)));
  await assertSucceeds(
    setDoc(doc(customer.firestore(), ...feedPath), projectionData(data)),
  );
  const repaired = (
    await getDoc(doc(mechanic.firestore(), ...feedPath))
  ).data();
  assert.deepEqual(Object.keys(repaired).sort(), [
    "createdAt",
    "location",
    "problem",
    "projectionVersion",
    "status",
    "vehicleType",
  ]);
});

test("customers may cancel their own requested job but cannot change status", async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    await createRequest(
      context,
      "request-a",
      requestData("customer-a"),
    );
    await createRequest(
      context,
      "request-b",
      requestData("customer-b"),
    );
  });

  const owner = environment.authenticatedContext("customer-a");
  const other = environment.authenticatedContext("customer-b");
  const ownReference = doc(owner.firestore(), "requests", "request-a");
  const otherReference = doc(owner.firestore(), "requests", "request-b");

  await assertFails(
    updateDoc(ownReference, {
      status: "offered",
      updatedAt: serverTimestamp(),
    }),
  );
  await assertFails(
    updateDoc(ownReference, {
      status: "cancelled",
      cancelledAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    }),
  );
  await assertSucceeds(cancelRequest(owner, "request-a"));
  await assertFails(
    updateDoc(otherReference, {
      status: "cancelled",
      cancelledAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    }),
  );
  await assertFails(cancelRequest(other, "request-a"));
});

test("only approved online mechanics can list the minimized request feed", async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    await createRequest(
      context,
      "request-a",
      requestData("customer-a", {
        note: "private roadside note",
      }),
    );
  });
  await createMechanicProfile("approved-online");
  await createMechanicProfile("approved-offline", { online: false });
  await createMechanicProfile("pending-online", {
    approvalStatus: "pending",
  });

  const approved = environment.authenticatedContext("approved-online");
  const offline = environment.authenticatedContext("approved-offline");
  const pending = environment.authenticatedContext("pending-online");
  const customer = environment.authenticatedContext("customer-a");
  const otherCustomer = environment.authenticatedContext("customer-b");

  const feed = doc(approved.firestore(), "mechanic_requests", "request-a");
  await assertSucceeds(getDoc(feed));
  await assertSucceeds(
    getDocs(
      query(
        collection(approved.firestore(), "mechanic_requests"),
        where("status", "==", "requested"),
        where("projectionVersion", "==", 2),
      ),
    ),
  );
  await assertFails(
    getDocs(
      query(
        collection(approved.firestore(), "mechanic_requests"),
        where("status", "==", "requested"),
      ),
    ),
  );
  const feedData = (await getDoc(feed)).data();
  assert.deepEqual(Object.keys(feedData).sort(), [
    "createdAt",
    "location",
    "problem",
    "projectionVersion",
    "status",
    "vehicleType",
  ]);
  assert.equal(
    feedData.location.latitude * 100,
    Math.trunc(feedData.location.latitude * 100),
  );
  assert.equal(
    feedData.location.longitude * 100,
    Math.trunc(feedData.location.longitude * 100),
  );
  assert.notEqual(feedData.location.latitude, 22.3039);
  assert.notEqual(feedData.location.longitude, 70.8022);
  assert.ok(Math.abs(feedData.location.latitude - 22.3039) <= 0.006);
  assert.ok(Math.abs(feedData.location.longitude - 70.8022) <= 0.006);
  await assertFails(
    getDoc(doc(offline.firestore(), "mechanic_requests", "request-a")),
  );
  await assertFails(
    getDoc(doc(pending.firestore(), "mechanic_requests", "request-a")),
  );
  await assertSucceeds(
    getDoc(doc(customer.firestore(), "mechanic_requests", "request-a")),
  );
  await assertFails(
    getDoc(doc(otherCustomer.firestore(), "mechanic_requests", "request-a")),
  );
});

test("mechanics cannot set their own approval flag", async () => {
  await createMechanicProfile("approved-mechanic", { online: false });
  await createMechanicProfile("pending-mechanic", {
    approvalStatus: "pending",
    online: false,
  });

  const approved = environment.authenticatedContext("approved-mechanic");
  const pending = environment.authenticatedContext("pending-mechanic");
  await assertFails(
    updateDoc(doc(pending.firestore(), "mechanics", "pending-mechanic"), {
      approvalStatus: "approved",
    }),
  );
  await assertFails(
    updateDoc(doc(approved.firestore(), "mechanics", "approved-mechanic"), {
      approvalStatus: "pending",
    }),
  );
});

test("only approved mechanics can change their own online flag", async () => {
  await createMechanicProfile("approved-mechanic", { online: false });
  await createMechanicProfile("pending-mechanic", {
    approvalStatus: "pending",
    online: false,
  });

  const approved = environment.authenticatedContext("approved-mechanic");
  const pending = environment.authenticatedContext("pending-mechanic");
  await assertSucceeds(
    updateDoc(doc(approved.firestore(), "mechanics", "approved-mechanic"), {
      online: true,
      updatedAt: serverTimestamp(),
    }),
  );
  await assertFails(
    updateDoc(doc(pending.firestore(), "mechanics", "pending-mechanic"), {
      online: true,
      updatedAt: serverTimestamp(),
    }),
  );
});

test("offers are private to the owning customer and creating mechanic", async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    await createRequest(context, "request-a", requestData("customer-a"));
    await createRequest(context, "request-b", requestData("customer-a"));
    await createRequest(context, "request-c", requestData("customer-a"));
  });
  await createMechanicProfile("mechanic-a");
  await createMechanicProfile("mechanic-b");

  const mechanic = environment.authenticatedContext("mechanic-a");
  const otherMechanic = environment.authenticatedContext("mechanic-b");
  const customer = environment.authenticatedContext("customer-a");
  const otherCustomer = environment.authenticatedContext("customer-b");
  const offer = doc(
    mechanic.firestore(),
    "requests",
    "request-a",
    "offers",
    "mechanic-a",
  );

  await assertSucceeds(setDoc(offer, offerData("mechanic-a")));
  await assertFails(
    setDoc(
      doc(
        mechanic.firestore(),
        "requests",
        "request-b",
        "offers",
        "mechanic-a",
      ),
      offerData("mechanic-a", { mechanicName: "Not the profile name" }),
    ),
  );
  await assertFails(
    setDoc(
      doc(
        mechanic.firestore(),
        "requests",
        "request-c",
        "offers",
        "mechanic-a",
      ),
      offerData("mechanic-a", { visitCharge: -1 }),
    ),
  );
  await assertSucceeds(getDoc(offer));
  await assertSucceeds(
    getDoc(
      doc(
        customer.firestore(),
        "requests",
        "request-a",
        "offers",
        "mechanic-a",
      ),
    ),
  );
  await assertSucceeds(
    getDocs(collection(customer.firestore(), "requests", "request-a", "offers")),
  );
  await assertFails(
    getDoc(
      doc(
        otherCustomer.firestore(),
        "requests",
        "request-a",
        "offers",
        "mechanic-a",
      ),
    ),
  );
  await assertFails(
    getDoc(
      doc(
        otherMechanic.firestore(),
        "requests",
        "request-a",
        "offers",
        "mechanic-a",
      ),
    ),
  );
  await assertFails(
    updateDoc(offer, { visitCharge: 1 }),
  );
  await assertFails(
    updateDoc(
      doc(
        otherMechanic.firestore(),
        "requests",
        "request-a",
        "offers",
        "mechanic-a",
      ),
      { visitCharge: 1 },
    ),
  );
});

test("exact request location is private until its offer is accepted", async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    const firestore = context.firestore();
    await createRequest(context, "request-a", requestData("customer-a"));
    await setDoc(
      doc(firestore, "requests", "request-a", "offers", "mechanic-a"),
      offerData("mechanic-a"),
    );
  });
  await createMechanicProfile("mechanic-a", { online: false });

  const owner = environment.authenticatedContext("customer-a");
  const mechanic = environment.authenticatedContext("mechanic-a");
  const otherMechanic = environment.authenticatedContext("mechanic-b");
  const request = doc(owner.firestore(), "requests", "request-a");
  const feed = doc(owner.firestore(), "mechanic_requests", "request-a");

  await assertSucceeds(getDoc(request));
  await assertFails(getDoc(doc(mechanic.firestore(), "requests", "request-a")));
  const pendingJobs = await assertSucceeds(
    getDocs(
      query(
        collection(mechanic.firestore(), "requests"),
        where("acceptedMechanicId", "==", "mechanic-a"),
        where("status", "in", [
          "accepted",
          "arrived",
          "working",
          "completed",
        ]),
      ),
    ),
  );
  assert.equal(pendingJobs.size, 0);

  const invalidAcceptance = writeBatch(owner.firestore());
  invalidAcceptance.update(request, {
    status: "accepted",
    acceptedMechanicId: "mechanic-b",
    acceptedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });
  invalidAcceptance.update(feed, { status: "accepted" });
  await assertFails(invalidAcceptance.commit());

  const batch = writeBatch(owner.firestore());
  batch.update(request, {
    status: "accepted",
    acceptedMechanicId: "mechanic-a",
    acceptedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });
  batch.update(feed, { status: "accepted" });
  await assertSucceeds(batch.commit());

  const acceptedRequest = doc(mechanic.firestore(), "requests", "request-a");
  const exactData = (await getDoc(acceptedRequest)).data();
  assert.equal(exactData.location.latitude, 22.3039);
  assert.equal(exactData.location.longitude, 70.8022);
  await assertSucceeds(
    getDocs(
      query(
        collection(mechanic.firestore(), "requests"),
        where("acceptedMechanicId", "==", "mechanic-a"),
        where("status", "in", [
          "accepted",
          "arrived",
          "working",
          "completed",
        ]),
      ),
    ),
  );
  await assertFails(
    getDoc(doc(otherMechanic.firestore(), "requests", "request-a")),
  );
  await assertFails(
    updateDoc(doc(mechanic.firestore(), "requests", "request-a"), {
      status: "working",
      updatedAt: serverTimestamp(),
    }),
  );
});

test("only the customer can read the start code", async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    const firestore = context.firestore();
    await createRequest(context, "request-a", requestData("customer-a"));
    await setDoc(
      doc(firestore, "requests", "request-a", "offers", "mechanic-a"),
      offerData("mechanic-a"),
    );
    await updateDoc(doc(firestore, "requests", "request-a"), {
      status: "accepted",
      acceptedMechanicId: "mechanic-a",
    });
  });
  await createMechanicProfile("mechanic-a");
  await createMechanicProfile("mechanic-b");

  const owner = environment.authenticatedContext("customer-a");
  const mechanic = environment.authenticatedContext("mechanic-a");
  const otherMechanic = environment.authenticatedContext("mechanic-b");
  const secret = doc(
    owner.firestore(),
    "requests",
    "request-a",
    "private",
    "start_code",
  );
  await assertSucceeds(getDoc(secret));
  await assertFails(getDoc(doc(mechanic.firestore(), "requests", "request-a", "private", "start_code")));
  await assertFails(
    getDoc(
      doc(
        otherMechanic.firestore(),
        "requests",
        "request-a",
        "private",
        "start_code",
      ),
    ),
  );
  await assertFails(
    updateDoc(secret, { code: "1111" }),
  );
});

test("assigned mechanic must use the start code and advance job status in order", async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    const firestore = context.firestore();
    await createRequest(context, "request-a", requestData("customer-a"));
    await setDoc(
      doc(firestore, "requests", "request-a", "offers", "mechanic-a"),
      offerData("mechanic-a"),
    );
    await updateDoc(doc(firestore, "requests", "request-a"), {
      status: "accepted",
      acceptedMechanicId: "mechanic-a",
    });
  });
  await createMechanicProfile("mechanic-a");
  await createMechanicProfile("mechanic-b");

  const owner = environment.authenticatedContext("customer-a");
  const mechanic = environment.authenticatedContext("mechanic-a");
  const otherMechanic = environment.authenticatedContext("mechanic-b");
  const request = doc(mechanic.firestore(), "requests", "request-a");

  await assertSucceeds(
    recordStartCodeAttempt(
      mechanic,
      "request-a",
      "wrong-attempt",
      "9999",
      1,
    ),
  );
  assert.equal((await getDoc(request)).data().status, "accepted");
  assert.equal((await getDoc(request)).data().startCodeAttempts, 1);

  await assertFails(
    recordStartCodeAttempt(
      otherMechanic,
      "request-a",
      "other-mechanic-attempt",
      startCode,
      2,
    ),
  );

  await assertSucceeds(
    recordStartCodeAttempt(
      mechanic,
      "request-a",
      "correct-attempt",
      startCode,
      2,
    ),
  );
  await assertSucceeds(
    updateDoc(request, {
      status: "arrived",
      updatedAt: serverTimestamp(),
    }),
  );
  await assertFails(
    getDoc(
      doc(
        mechanic.firestore(),
        "requests",
        "request-a",
        "start_code_attempts",
        "correct-attempt",
      ),
    ),
  );

  await assertSucceeds(
    updateDoc(request, {
      status: "working",
      updatedAt: serverTimestamp(),
    }),
  );
  await assertSucceeds(
    updateDoc(request, {
      status: "completed",
      updatedAt: serverTimestamp(),
    }),
  );
  await assertFails(
    updateDoc(request, {
      status: "paid",
      updatedAt: serverTimestamp(),
    }),
  );
  await assertFails(
    updateDoc(
      doc(owner.firestore(), "requests", "request-a"),
      { status: "working", updatedAt: serverTimestamp() },
    ),
  );
});

test("five start-code failures lock arrival attempts for 15 minutes", async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    const firestore = context.firestore();
    await createRequest(context, "request-a", requestData("customer-a"));
    await setDoc(
      doc(firestore, "requests", "request-a", "offers", "mechanic-a"),
      offerData("mechanic-a"),
    );
    await updateDoc(doc(firestore, "requests", "request-a"), {
      status: "accepted",
      acceptedMechanicId: "mechanic-a",
    });
  });
  await createMechanicProfile("mechanic-a");

  const mechanic = environment.authenticatedContext("mechanic-a");
  const request = doc(mechanic.firestore(), "requests", "request-a");
  for (let attempt = 1; attempt <= 5; attempt++) {
    await assertSucceeds(
      recordStartCodeAttempt(
        mechanic,
        "request-a",
        `wrong-${attempt}`,
        "9999",
        attempt,
      ),
    );
  }

  const lockedRequest = (await getDoc(request)).data();
  assert.equal(lockedRequest.startCodeAttempts, 5);
  assert.ok(lockedRequest.startCodeLockedAt instanceof Timestamp);
  await assertFails(
    recordStartCodeAttempt(
      mechanic,
      "request-a",
      "locked-correct-code",
      startCode,
      6,
    ),
  );
  await assertFails(
    updateDoc(request, {
      status: "arrived",
      updatedAt: serverTimestamp(),
    }),
  );
  assert.equal((await getDoc(request)).data().status, "accepted");

  await environment.withSecurityRulesDisabled(async (context) => {
    await updateDoc(doc(context.firestore(), "requests", "request-a"), {
      startCodeLockedAt: Timestamp.fromDate(
        new Date(Date.now() - 16 * 60 * 1000),
      ),
    });
  });
  await assertSucceeds(
    recordStartCodeAttempt(
      mechanic,
      "request-a",
      "after-lock-correct-code",
      startCode,
      6,
    ),
  );
  await assertSucceeds(
    updateDoc(request, {
      status: "arrived",
      updatedAt: serverTimestamp(),
    }),
  );
});

test("completed job ratings are owner-created, immutable, and participant-private", async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    const firestore = context.firestore();
    await createRequest(context, "completed-job", requestData("customer-a"));
    await updateDoc(doc(firestore, "requests", "completed-job"), {
      status: "completed",
      acceptedMechanicId: "mechanic-a",
    });
    await createRequest(context, "open-job", requestData("customer-a"));
  });
  await createMechanicProfile("mechanic-a");

  const owner = environment.authenticatedContext("customer-a");
  const mechanic = environment.authenticatedContext("mechanic-a");
  const other = environment.authenticatedContext("customer-b");
  const rating = doc(
    owner.firestore(),
    "requests",
    "completed-job",
    "ratings",
    "customer-a",
  );
  const ratingData = {
    customerId: "customer-a",
    mechanicId: "mechanic-a",
    stars: 5,
    comment: "Arrived quickly.",
    createdAt: serverTimestamp(),
  };

  await assertSucceeds(setDoc(rating, ratingData));
  await assertSucceeds(getDoc(rating));
  await assertSucceeds(
    getDoc(
      doc(
        mechanic.firestore(),
        "requests",
        "completed-job",
        "ratings",
        "customer-a",
      ),
    ),
  );
  await assertFails(
    getDoc(
      doc(
        other.firestore(),
        "requests",
        "completed-job",
        "ratings",
        "customer-a",
      ),
    ),
  );
  await assertFails(
    updateDoc(rating, { stars: 1 }),
  );
  await assertFails(
    setDoc(
      doc(
        other.firestore(),
        "requests",
        "completed-job",
        "ratings",
        "customer-a",
      ),
      ratingData,
    ),
  );
  await assertFails(
    setDoc(
      doc(
        owner.firestore(),
        "requests",
        "open-job",
        "ratings",
        "customer-a",
      ),
      ratingData,
    ),
  );
});

test("simultaneous acceptance of two offers assigns the job to only one mechanic", async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    const firestore = context.firestore();
    await createRequest(context, "race-request", requestData("customer-a"));
    await setDoc(
      doc(firestore, "requests", "race-request", "offers", "mechanic-a"),
      offerData("mechanic-a"),
    );
    await setDoc(
      doc(firestore, "requests", "race-request", "offers", "mechanic-b"),
      offerData("mechanic-b"),
    );
  });
  await createMechanicProfile("mechanic-a");
  await createMechanicProfile("mechanic-b");

  const owner = environment.authenticatedContext("customer-a");
  const firestore = owner.firestore();
  const request = doc(firestore, "requests", "race-request");
  const feed = doc(firestore, "mechanic_requests", "race-request");
  let arrived = 0;
  let release;
  const bothRead = new Promise((resolve) => {
    release = resolve;
  });
  const rendezvous = async () => {
    arrived += 1;
    if (arrived === 2) release();
    await bothRead;
  };
  const accept = (mechanicId) =>
    runTransaction(firestore, async (transaction) => {
      const requestSnapshot = await transaction.get(request);
      const offerSnapshot = await transaction.get(
        doc(firestore, "requests", "race-request", "offers", mechanicId),
      );
      await transaction.get(feed);
      await rendezvous();
      assert.equal(requestSnapshot.data().status, "requested");
      assert.equal(offerSnapshot.data().mechanicId, mechanicId);
      transaction.update(request, {
        status: "accepted",
        acceptedMechanicId: mechanicId,
        acceptedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      });
      transaction.update(feed, { status: "accepted" });
    });

  const results = await Promise.allSettled([
    accept("mechanic-a"),
    accept("mechanic-b"),
  ]);
  assert.equal(results.filter((result) => result.status === "fulfilled").length, 1);
  assert.equal(results.filter((result) => result.status === "rejected").length, 1);
  const accepted = (await getDoc(request)).data();
  assert.equal(accepted.status, "accepted");
  assert.ok(["mechanic-a", "mechanic-b"].includes(accepted.acceptedMechanicId));
});

test("cancellation racing an offer leaves the request cancelled and blocks later offers", async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    await createRequest(
      context,
      "cancel-race",
      requestData("customer-a"),
    );
  });
  await createMechanicProfile("mechanic-a");
  await createMechanicProfile("mechanic-b");

  const owner = environment.authenticatedContext("customer-a");
  const mechanic = environment.authenticatedContext("mechanic-a");
  const firestore = owner.firestore();
  const request = doc(firestore, "requests", "cancel-race");
  const feed = doc(firestore, "mechanic_requests", "cancel-race");
  const mechanicFirestore = mechanic.firestore();
  const profile = doc(mechanicFirestore, "mechanics", "mechanic-a");
  const user = doc(mechanicFirestore, "users", "mechanic-a");
  const offer = doc(
    mechanicFirestore,
    "requests",
    "cancel-race",
    "offers",
    "mechanic-a",
  );
  let arrived = 0;
  let release;
  const bothRead = new Promise((resolve) => {
    release = resolve;
  });
  const rendezvous = async () => {
    arrived += 1;
    if (arrived === 2) release();
    await bothRead;
  };

  const cancel = runTransaction(firestore, async (transaction) => {
    const requestSnapshot = await transaction.get(request);
    await transaction.get(feed);
    await rendezvous();
    assert.equal(requestSnapshot.data().status, "requested");
    transaction.update(request, {
      status: "cancelled",
      cancelledAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
    transaction.update(feed, { status: "cancelled" });
  });
  const sendOffer = runTransaction(mechanicFirestore, async (transaction) => {
    const profileSnapshot = await transaction.get(profile);
    const userSnapshot = await transaction.get(user);
    const offerSnapshot = await transaction.get(offer);
    await rendezvous();
    assert.equal(profileSnapshot.data().approvalStatus, "approved");
    assert.equal(userSnapshot.data().role, "mechanic");
    assert.equal(offerSnapshot.exists, false);
    transaction.set(offer, offerData("mechanic-a"));
  });

  const results = await Promise.allSettled([cancel, sendOffer]);
  assert.equal(results[0].status, "fulfilled");
  const finalRequest = (await getDoc(request)).data();
  assert.equal(finalRequest.status, "cancelled");
  assert.equal((await getDoc(feed)).data().status, "cancelled");

  await assertFails(
    setDoc(
      doc(
        environment.authenticatedContext("mechanic-b").firestore(),
        "requests",
        "cancel-race",
        "offers",
        "mechanic-b",
      ),
      offerData("mechanic-b"),
    ),
  );
});

test("pending or offline mechanics cannot submit offers", async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    await createRequest(context, "request-a", requestData("customer-a"));
  });
  await createMechanicProfile("offline-mechanic", { online: false });
  await createMechanicProfile("pending-mechanic", {
    approvalStatus: "pending",
  });

  const offline = environment.authenticatedContext("offline-mechanic");
  const pending = environment.authenticatedContext("pending-mechanic");
  await assertFails(
    setDoc(
      doc(
        offline.firestore(),
        "requests",
        "request-a",
        "offers",
        "offline-mechanic",
      ),
      offerData("offline-mechanic"),
    ),
  );
  await assertFails(
    setDoc(
      doc(
        pending.firestore(),
        "requests",
        "request-a",
        "offers",
        "pending-mechanic",
      ),
      offerData("pending-mechanic"),
    ),
  );
});

test("a customer can attach one photo path only to their own request", async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    await createRequest(
      context,
      "request-a",
      requestData("customer-a"),
    );
  });

  const owner = environment.authenticatedContext("customer-a");
  const other = environment.authenticatedContext("customer-b");
  await assertSucceeds(
    updateDoc(doc(owner.firestore(), "requests", "request-a"), {
      photoPath: "request-photos/request-a/photo.jpg",
      updatedAt: serverTimestamp(),
    }),
  );
  await assertFails(
    updateDoc(doc(other.firestore(), "requests", "request-a"), {
      photoPath: "request-photos/request-a/photo.jpg",
      updatedAt: serverTimestamp(),
    }),
  );
  await assertFails(
    updateDoc(doc(owner.firestore(), "requests", "request-a"), {
      photoPath: "request-photos/request-a/photo.jpg",
      updatedAt: serverTimestamp(),
    }),
  );
});

test("request photos are private and tied to the owning requested job", async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    await createRequest(
      context,
      "request-a",
      requestData("customer-a"),
    );
    await createRequest(
      context,
      "request-b",
      requestData("customer-a"),
    );
  });

  const owner = environment.authenticatedContext("customer-a");
  const other = environment.authenticatedContext("customer-b");
  const ownerPhoto = ref(
    owner.storage(),
    "request-photos/request-a/photo.jpg",
  );
  const otherPhoto = ref(
    other.storage(),
    "request-photos/request-a/photo.jpg",
  );
  const imageBytes = new Uint8Array([0xff, 0xd8, 0xff, 0xd9]);

  await assertSucceeds(
    uploadBytes(ownerPhoto, imageBytes, { contentType: "image/jpeg" }),
  );
  await assertSucceeds(getBytes(ownerPhoto));
  await assertFails(getBytes(otherPhoto));
  await assertFails(
    uploadBytes(otherPhoto, imageBytes, { contentType: "image/jpeg" }),
  );
  await assertFails(
    uploadBytes(
      ref(owner.storage(), "request-photos/request-b/photo.jpg"),
      new Uint8Array(1024 * 1024 + 1),
      { contentType: "image/jpeg" },
    ),
  );
  await assertFails(
    uploadBytes(
      ref(owner.storage(), "request-photos/request-b/photo.jpg"),
      imageBytes,
      { contentType: "image/png" },
    ),
  );
});
