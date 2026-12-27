// SPDX-FileCopyrightText: 2026 Torsten Albrecht
// SPDX-License-Identifier: AGPL-3.0-or-later
// Bridge between the web interface and iOS/Android (Capacitor).
// Bundled by scripts/build-www.mjs and loaded before app.js.
import { Capacitor, registerPlugin } from "@capacitor/core";
import { App } from "@capacitor/app";
import { Directory, Filesystem } from "@capacitor/filesystem";
import { Share } from "@capacitor/share";
import { LocalNotifications } from "@capacitor/local-notifications";
import { StatusBar, Style } from "@capacitor/status-bar";
import { SecureStorage } from "@aparajita/capacitor-secure-storage";
import { installIfMissing } from "./subtle-polyfill.js";

// Language: stored choice, otherwise the device language (German for de-*, otherwise English); load the matching page
(() => {
  let want = null;
  try { want = localStorage.getItem("kw-lang"); } catch (e) { /* doesn't matter */ }
  if (want !== "de" && want !== "en") want = /^de\b/i.test(navigator.language || "") ? "de" : "en";
  const isEn = /\/en\.html$/.test(location.pathname);
  if (want === "en" && !isEn) location.replace("en.html");
  else if (want === "de" && isEn) location.replace("index.html");
})();

// If the WebView offers no WebCrypto: use a compatible replacement (before app.js)
const usingPolyfill = installIfMissing();

const TOKEN_KEY = "session-token";
const SERVER_KEY = "kw-server";
const native = Capacitor.isNativePlatform();

// Server: default from app.config.json, can be changed in the app (own Kopfwetter server). Only an https origin without a path.
const ORIGIN_RE = /^https:\/\/[a-z0-9.-]+(:\d{1,5})?$/i;
function storedServer() {
  try { const s = localStorage.getItem(SERVER_KEY); return s && ORIGIN_RE.test(s) ? s : null; } catch (e) { return null; }
}

function blobToBase64(blob) {
  return new Promise((resolve, reject) => {
    const r = new FileReader();
    r.onload = () => resolve(String(r.result).split(",")[1]);
    r.onerror = () => reject(r.error);
    r.readAsDataURL(blob);
  });
}

// Own plugin (android/…/BiometricKeyPlugin.java, ios/App/App/KwBiometricPlugin.swift): secret behind
// fingerprint/Face ID in the Android Keystore or the iOS Keychain. Errors carry a code:
// CANCELED, LOCKOUT, INVALIDATED (biometrics changed), NOT_STORED, AUTH_ERROR, STORE_FAILED, LOAD_FAILED.
const Bio = native ? registerPlugin("KwBiometric") : null;

window.KopfwetterPlatform = {
  native,
  // Notifications are scheduled on the device: the server never learns when someone takes medication.
  notify: {
    available: native,
    async permission() {
      try { return (await LocalNotifications.checkPermissions()).display; } catch (e) { return "denied"; }
    },
    async request() {
      try { return (await LocalNotifications.requestPermissions()).display; } catch (e) { return "denied"; }
    },
    // list: [{ id, title, body, at: Date }] – replaces everything scheduled so far
    async replace(list) {
      try {
        const pending = await LocalNotifications.getPending();
        if (pending.notifications.length) await LocalNotifications.cancel({ notifications: pending.notifications.map((n) => ({ id: n.id })) });
        if (!list.length) return;
        await LocalNotifications.schedule({ notifications: list.map((n) => ({
          id: n.id, title: n.title, body: n.body, schedule: { at: n.at, allowWhileIdle: true }, smallIcon: "ic_stat_kopfwetter", channelId: "kw-reminders",
        })) });
      } catch (e) { console.warn("Notifications:", e && e.message); }
    },
    async setup(name, description) {
      try { await LocalNotifications.createChannel({ id: "kw-reminders", name, description, importance: 4, visibility: 0 }); } catch (e) { /* iOS: no channels */ }
    },
  },
  bio: {
    async info() {
      if (!Bio) return { available: false, type: "none", stored: false };
      try { return await Bio.isAvailable(); } catch (e) { return { available: false, type: "none", stored: false }; }
    },
    store: (secret, texts) => Bio.store({ secret, ...texts }),
    async load(texts) { return (await Bio.load(texts)).secret; },
    async remove() { if (Bio) { try { await Bio.remove(); } catch (e) { /* doesn't matter */ } } },
  },
  usingPolyfill,
  apiBase: storedServer() || __API_BASE__,
  defaultServer: __API_BASE__,
  serverPattern: ORIGIN_RE,
  // New server: used at the next start. The sign-in and stored keys belong to the old server
  // and are deleted by the caller.
  setServer(url) {
    if (url && !ORIGIN_RE.test(url)) throw new Error("bad server");
    try { if (!url || url === __API_BASE__) localStorage.removeItem(SERVER_KEY); else localStorage.setItem(SERVER_KEY, url); } catch (e) { /* doesn't matter */ }
  },
  // Token in the Keychain (iOS) or Android Keystore, not in the WebView storage
  async getToken() { return native ? await SecureStorage.getItem(TOKEN_KEY) : null; },
  async setToken(t) { if (native) await SecureStorage.setItem(TOKEN_KEY, t); },
  async clearToken() { if (native) await SecureStorage.removeItem(TOKEN_KEY); },
  // PDF/CSV: write to the app cache and open the share menu (files, mail, print …)
  async saveFile(blob, filename) {
    const data = await blobToBase64(blob);
    const res = await Filesystem.writeFile({ path: filename, data, directory: Directory.Cache });
    try {
      await Share.share({ title: filename, url: res.uri, dialogTitle: "Speichern oder teilen" });
    } finally {
      // delete the copy in the cache again after a short time (contains health data in plain text)
      setTimeout(() => Filesystem.deleteFile({ path: filename, directory: Directory.Cache }).catch(() => {}), 120000);
    }
  },
};

if (native) {
  const setBar = () => StatusBar.setStyle({ style: matchMedia("(prefers-color-scheme: dark)").matches ? Style.Dark : Style.Light }).catch(() => {});
  setBar();
  matchMedia("(prefers-color-scheme: dark)").addEventListener("change", setBar);
  // Android back button: close open forms instead of leaving the app
  App.addListener("backButton", ({ canGoBack }) => {
    const cancel = document.querySelector("#phq-form:not([hidden]) #phq-cancel");
    if (cancel) return cancel.click();
    if (canGoBack) history.back(); else App.minimizeApp();
  });
}
