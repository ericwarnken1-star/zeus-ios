// Prüft supabase/functions/rezept/logic.ts ohne Netz: node --experimental-strip-types tests/rezeptlink/server.mjs
import assert from "node:assert";
import { blocks, checkUrl, isPrivate, recipeBlocks } from "../../supabase/functions/rezept/logic.ts";
for (const u of ["http://a.de", "https://localhost/", "https://127.0.0.1/", "https://[::1]/", "https://2130706433/", "https://0x7f.1/", "https://a.de:8443/", "https://x:y@a.de/", "https://metadata.google.internal/", "ftp://a.de", "x", null]) assert.throws(() => checkUrl(u), undefined, String(u));
assert.equal(checkUrl("https://küche.de/a#b").href, "https://xn--kche-0ra.de/a");
for (const ip of ["10.1.1.1", "127.0.0.1", "169.254.169.254", "172.20.0.1", "192.168.0.1", "100.64.0.1", "0.0.0.0", "::1", "fe80::1", "fd00::1", "::ffff:127.0.0.1", "64:ff9b::10.0.0.1"]) assert(isPrivate(ip), ip);
for (const ip of ["93.184.216.34", "172.32.0.1", "2a00:1450::1"]) assert(!isPrivate(ip), ip);
const ld = '<script type="application/ld+json">{"@type":"Recipe"}</script>', html = (b, h = {}) => new Response(b, { headers: { "content-type": "text/html; charset=utf-8", ...h } }), pub = async () => ["93.184.216.34"];
assert.deepEqual(blocks(ld + '<script type="application/ld+json">{"@type":"Person","email":"a"}</script>'), ['{"@type":"Recipe"}']);
const seen = [], hop = async (u) => { seen.push(u); return seen.length < 2 ? new Response(null, { status: 301, headers: { location: "http://www.a.de/r" } }) : html(ld); };
assert.equal((await recipeBlocks("https://a.de/r", hop, pub)).length, 1); assert.deepEqual(seen, ["https://a.de/r", "https://www.a.de/r"]);
await assert.rejects(recipeBlocks("https://a.de", async () => new Response(null, { status: 302, headers: { location: "https://127.0.0.1/" } }), pub));
await assert.rejects(recipeBlocks("https://a.de", async () => html(ld), async () => ["10.0.0.1"]));
await assert.rejects(recipeBlocks("https://a.de", async () => html(ld), async () => []), /nicht erreichbar/);
await assert.rejects(recipeBlocks("https://a.de", async () => new Response(null, { status: 302, headers: { location: "/x" } }), pub), /leitet/);
await assert.rejects(recipeBlocks("https://a.de", async () => new Response("", { status: 403 }), pub), /nicht automatisch/);
assert.deepEqual(await recipeBlocks("https://a.de", async () => new Response(ld, { headers: { "content-type": "application/pdf" } }), pub), []);
let sent = 0; const big = new ReadableStream({ pull(c) { sent++; c.enqueue(new Uint8Array(500_000)); } }); await recipeBlocks("https://a.de", async () => html(big), pub); assert(sent < 12, "bricht große Seiten ab");
console.log("Server-Regeln: alles richtig");
