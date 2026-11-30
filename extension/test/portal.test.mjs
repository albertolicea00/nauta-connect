import { readFileSync } from "node:fs";
import { test } from "node:test";
import assert from "node:assert/strict";
import portal from "../src/portal.js";

const origin = "https://secure.etecsa.net:8443";
const fixture = (name) => readFileSync(new URL(`./fixtures/${name}.html`, import.meta.url), "utf8");

function pageFromFixture(html, timeLeft) {
  const attributes = (tag) => Object.fromEntries(
    Array.from(tag.matchAll(/([\w-]+)=["']([^"']*)["']/g), ([, key, value]) => [key, value]),
  );
  const forms = Array.from(html.matchAll(/(<form\b[^>]*>)([\s\S]*?)<\/form>/gi), ([, tag, body]) => ({
    getAttribute: (name) => attributes(tag)[name],
    querySelector(selector) {
      const criteria = attributes(selector);
      return Array.from(body.matchAll(/<input\b[^>]*>/gi), ([input]) => attributes(input))
        .find((input) => Object.entries(criteria).every(([key, value]) => input[key] === value));
    },
  }));
  return {
    querySelectorAll: () => forms,
    querySelector: () => timeLeft ? { textContent: timeLeft } : null,
    getElementById: (id) => {
      const value = html.match(new RegExp(`id="${id}"[^>]*>([^<]+)`))?.[1];
      return value ? { textContent: value } : null;
    },
  };
}

test("recognizes a session established on the portal and returns display data only", () => {
  const page = pageFromFixture(fixture("online_page"), " 103:02:01 ");
  assert.deepEqual(portal.readPortalState(page, new URL(origin)), {
    state: "connected", timeLeft: "103:02:01", portalTimer: "04:29:37",
  });
});

test("shows only observed time values and keeps the login form distinct", () => {
  assert.deepEqual(portal.readPortalState(pageFromFixture(fixture("online_page"), "12:99:10"), new URL(origin)), {
    state: "connected", timeLeft: null, portalTimer: "04:29:37",
  });
  assert.deepEqual(portal.readPortalState(pageFromFixture(fixture("login_page")), new URL(origin)), {
    state: "login",
  });
});

test("rejects another origin, port, and a forged form action", () => {
  const page = pageFromFixture(fixture("online_page"));
  assert.equal(portal.readPortalState(page, new URL("https://example.invalid:8443")), null);
  assert.equal(portal.readPortalState(page, new URL("https://secure.etecsa.net")), null);
  const changed = pageFromFixture(fixture("online_page").replace(origin, "https://example.invalid"));
  assert.deepEqual(portal.readPortalState(changed, new URL(origin)), { state: "unknown" });
});
