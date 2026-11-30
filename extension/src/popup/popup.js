"use strict";

const api = typeof browser !== "undefined" ? browser : chrome;
const portal = new URL("https://secure.etecsa.net:8443/");
const statusDot = document.getElementById("statusDot");
const statusText = document.getElementById("statusText");
const timeLeftRow = document.getElementById("timeLeftRow");
const timeLeftValue = document.getElementById("timeLeftValue");
const portalTimerRow = document.getElementById("portalTimerRow");
const portalTimerValue = document.getElementById("portalTimerValue");
const mainBtn = document.getElementById("mainBtn");
const errorEl = document.getElementById("error");

let selectedTab;
let refreshing = false;

async function portalTabs() {
  const tabs = await api.tabs.query({ url: "https://secure.etecsa.net/*" });
  return tabs.filter((tab) => tab.id !== undefined && tab.url &&
    new URL(tab.url).origin === portal.origin);
}

function render(tab, snapshot) {
  selectedTab = tab;
  const connected = snapshot?.state === "connected";
  statusDot.classList.toggle("connected", connected);
  const text = connected ? "statusConnected"
    : snapshot?.state === "login" ? "portalSignIn"
    : tab ? "portalUnknown" : "portalClosed";
  statusText.textContent = NautaI18n.t(text);
  timeLeftRow.hidden = !snapshot?.timeLeft;
  timeLeftValue.textContent = snapshot?.timeLeft || "";
  portalTimerRow.hidden = !snapshot?.portalTimer || snapshot.portalTimer === snapshot.timeLeft;
  portalTimerValue.textContent = snapshot?.portalTimer || "";
  mainBtn.textContent = NautaI18n.t(tab ? "viewPortal" : "openPortal");
}

async function refresh() {
  if (refreshing) return;
  refreshing = true;
  try {
    const tabs = await portalTabs();
    const snapshots = await Promise.all(tabs.map(async (tab) => {
      try {
        const state = await api.tabs.sendMessage(tab.id, { type: "readPortalState" });
        return { tab, state };
      } catch {
        return { tab, state: null };
      }
    }));
    const best = snapshots.find(({ state }) => state?.state === "connected")
      || snapshots.find(({ tab }) => tab.active) || snapshots[0];
    render(best?.tab, best?.state);
    errorEl.hidden = true;
  } catch {
    errorEl.hidden = false;
    errorEl.textContent = NautaI18n.t("portalTabError");
  } finally {
    refreshing = false;
  }
}

mainBtn.addEventListener("click", async () => {
  try {
    const tabs = await portalTabs();
    const tab = tabs.find(({ id }) => id === selectedTab?.id) || tabs[0];
    if (tab) {
      await api.tabs.update(tab.id, { active: true });
      await api.windows.update(tab.windowId, { focused: true });
    } else {
      await api.tabs.create({ url: portal.href });
    }
  } catch {
    errorEl.hidden = false;
    errorEl.textContent = NautaI18n.t("portalTabError");
  }
});
document.getElementById("optionsBtn").addEventListener("click", () => api.runtime.openOptionsPage());

(async function init() {
  await NautaI18n.load();
  NautaI18n.apply();
  await refresh();
  setInterval(refresh, 1000);
})();
