"use strict";

const api = typeof browser !== "undefined" ? browser : chrome;
const form = document.getElementById("form");
const languageSelect = document.getElementById("language");
const savedMsg = document.getElementById("savedMsg");

async function load() {
  await NautaI18n.load();
  NautaI18n.apply();
  const { settings } = await api.storage.local.get("settings");
  languageSelect.value = settings?.lang || "auto";
}

form.addEventListener("submit", async (event) => {
  event.preventDefault();
  await api.storage.local.set({ settings: { lang: languageSelect.value } });
  await NautaI18n.load();
  NautaI18n.apply();
  savedMsg.hidden = false;
  setTimeout(() => { savedMsg.hidden = true; }, 1500);
});

load();
