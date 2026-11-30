"use strict";

(() => {
  const origin = "https://secure.etecsa.net:8443";

  function readTime(element) {
    const text = element?.textContent?.trim() || "";
    return /^[0-9]+:[0-5][0-9]:[0-5][0-9]$/.test(text) ? text : null;
  }

  function readPortalState(page, location) {
    if (location.origin !== origin) return null;

    for (const form of page.querySelectorAll("form[action]")) {
      let target;
      try {
        target = new URL(form.getAttribute("action"), location.href);
      } catch {
        continue;
      }
      if (target.origin !== origin) continue;
      if (target.pathname === "/EtecsaQueryServlet" &&
          form.querySelector('input[name="op"][value="getLeftTime"]') &&
          form.querySelector('input[name="ATTRIBUTE_UUID"]') &&
          form.querySelector('input[name="CSRFHW"]')) {
        return {
          state: "connected",
          timeLeft: readTime(page.querySelector("#timeLeft, #leftTime, #tiempoRestante")),
          portalTimer: readTime(page.getElementById("onlineTime")),
        };
      }
      if (/^\/{1,2}LoginServlet$/.test(target.pathname) &&
          form.querySelector('input[name="password"]')) {
        return { state: "login" };
      }
    }
    return { state: "unknown" };
  }

  if (typeof module !== "undefined") {
    module.exports = { readPortalState };
  } else if (location.origin === origin) {
    const api = typeof browser !== "undefined" ? browser : chrome;
    api.runtime.onMessage.addListener((message, sender, reply) => {
      if (sender.id === api.runtime.id && message.type === "readPortalState") {
        reply(readPortalState(document, location));
      }
    });
  }
})();
