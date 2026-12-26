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
    updateDoc(
      doc(approved.firestore(), "mechanics", "approved-mechanic"),
      {
        online: true,
        approvalStatus: "pending",
        updatedAt: serverTimestamp(),
      },
    ),
  );
  await assertFails(
    updateDoc(doc(pending.firestore(), "mechanics", "pending-mechanic"), {
      approvalStatus: "approved",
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
