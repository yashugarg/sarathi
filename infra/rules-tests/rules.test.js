// Run with: make test-rules (firebase emulators:exec). HLD §16.
import { initializeTestEnvironment, assertSucceeds, assertFails } from "@firebase/rules-unit-testing";
import { doc, getDoc, setDoc, deleteDoc } from "firebase/firestore";
import { ref, uploadBytes, getBytes } from "firebase/storage";
import { readFileSync } from "node:fs";
import { before, after, beforeEach, describe, it } from "node:test";

const root = new URL("../", import.meta.url);
let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "sarathi-rules-test",
    firestore: { rules: readFileSync(new URL("firestore.rules", root), "utf8"), host: "127.0.0.1", port: 8081 },
    storage: { rules: readFileSync(new URL("storage.rules", root), "utf8"), host: "127.0.0.1", port: 9199 },
  });
});
after(() => env.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "farmers/demo_ramesh/parties/ramu"), { name: "रामू" });
    await setDoc(doc(db, "farmers/other/parties/x"), { name: "x" });
    await setDoc(doc(db, "mandis/indore"), { district: "Indore" });
    await setDoc(doc(db, "prices_today/soybean"), { as_of: "2026-12-04" });
    await setDoc(doc(db, "ingest_runs/r1"), { job: "mandi-ingest" });
  });
});

const farmer = (id) => env.authenticatedContext("uid-" + id, { farmer_id: id }).firestore();

describe("firestore rules", () => {
  it("farmer reads own tree", async () => {
    await assertSucceeds(getDoc(doc(farmer("demo_ramesh"), "farmers/demo_ramesh/parties/ramu")));
  });
  it("farmer cannot read another tree", async () => {
    await assertFails(getDoc(doc(farmer("demo_ramesh"), "farmers/other/parties/x")));
  });
  it("signed-in user without the claim reads nothing of a farmer tree", async () => {
    const db = env.authenticatedContext("anon").firestore();
    await assertFails(getDoc(doc(db, "farmers/demo_ramesh/parties/ramu")));
  });
  it("unauthenticated reads are denied", async () => {
    const db = env.unauthenticatedContext().firestore();
    await assertFails(getDoc(doc(db, "farmers/demo_ramesh/parties/ramu")));
    await assertFails(getDoc(doc(db, "prices_today/soybean")));
  });
  it("any client write is denied, even to own tree", async () => {
    const db = farmer("demo_ramesh");
    await assertFails(setDoc(doc(db, "farmers/demo_ramesh/parties/new"), { name: "n" }));
    await assertFails(setDoc(doc(db, "farmers/demo_ramesh/parties/ramu"), { name: "changed" }));
    await assertFails(deleteDoc(doc(db, "farmers/demo_ramesh/parties/ramu")));
    await assertFails(setDoc(doc(db, "prices_today/soybean"), { as_of: "x" }));
  });
  it("prices are readable by signed-in users", async () => {
    const db = env.authenticatedContext("anon").firestore();
    await assertSucceeds(getDoc(doc(db, "mandis/indore")));
    await assertSucceeds(getDoc(doc(db, "prices_today/soybean")));
  });
  it("ingest_runs are not client-readable", async () => {
    await assertFails(getDoc(doc(farmer("demo_ramesh"), "ingest_runs/r1")));
  });
});

describe("storage rules", () => {
  const png = (n) => new Uint8Array(n);
  const st = (id) => env.authenticatedContext("uid-" + id, { farmer_id: id }).storage();

  it("farmer uploads a small image to own folder and reads it back", async () => {
    const r = ref(st("demo_ramesh"), "uploads/demo_ramesh/a.jpg");
    await assertSucceeds(uploadBytes(r, png(1000), { contentType: "image/jpeg" }));
    await assertSucceeds(getBytes(r));
  });
  it("denies another farmer's folder", async () => {
    await assertFails(uploadBytes(ref(st("demo_ramesh"), "uploads/other/a.jpg"), png(10), { contentType: "image/jpeg" }));
  });
  it("lets only the owner read a briefing mp3, and never write one", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await uploadBytes(ref(ctx.storage(), "briefings/demo_ramesh/2026-12-04.mp3"), png(10), { contentType: "audio/mpeg" });
    });
    const mp3 = (s) => ref(s, "briefings/demo_ramesh/2026-12-04.mp3");
    await assertSucceeds(getBytes(mp3(st("demo_ramesh"))));
    await assertFails(getBytes(mp3(st("other"))));
    await assertFails(uploadBytes(mp3(st("demo_ramesh")), png(10), { contentType: "audio/mpeg" }));
  });
  it("denies non-images and files over 1 MB", async () => {
    await assertFails(uploadBytes(ref(st("demo_ramesh"), "uploads/demo_ramesh/a.pdf"), png(10), { contentType: "application/pdf" }));
    await assertFails(uploadBytes(ref(st("demo_ramesh"), "uploads/demo_ramesh/big.jpg"), png(1024 * 1024 + 1), { contentType: "image/jpeg" }));
  });
});
