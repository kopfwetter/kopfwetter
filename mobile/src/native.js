// SPDX-FileCopyrightText: 2026 Torsten Albrecht
// SPDX-License-Identifier: AGPL-3.0-or-later
// Brücke zwischen Weboberfläche und iOS/Android (Capacitor).
// Wird von scripts/build-www.mjs gebündelt und vor app.js geladen.
import { Capacitor, registerPlugin } from "@capacitor/core";
import { App } from "@capacitor/app";
import { Directory, Filesystem } from "@capacitor/filesystem";
import { Share } from "@capacitor/share";
import { LocalNotifications } from "@capacitor/local-notifications";
import { StatusBar, Style } from "@capacitor/status-bar";
import { SecureStorage } from "@aparajita/capacitor-secure-storage";
import { installIfMissing } from "./subtle-polyfill.js";

// Sprache: gespeicherte Wahl, sonst Gerätesprache (Deutsch für de-*, sonst Englisch); passende Seite laden
(() => {
  let want = null;
  try { want = localStorage.getItem("kw-lang"); } catch (e) { /* egal */ }
  if (want !== "de" && want !== "en") want = /^de\b/i.test(navigator.language || "") ? "de" : "en";
  const isEn = /\/en\.html$/.test(location.pathname);
  if (want === "en" && !isEn) location.replace("en.html");
  else if (want === "de" && isEn) location.replace("index.html");
})();

// Falls das WebView kein WebCrypto anbietet: kompatiblen Ersatz einsetzen (vor app.js)
const usingPolyfill = installIfMissing();

const TOKEN_KEY = "session-token";
const SERVER_KEY = "kw-server";
const native = Capacitor.isNativePlatform();

// Server: Standard aus app.config.json, in der App änderbar (eigener Kopfwetter-Server). Nur https-Ursprung ohne Pfad.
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

// Eigenes Plugin (android/…/BiometricKeyPlugin.java, ios/App/App/KwBiometricPlugin.swift): Geheimnis hinter
// Fingerabdruck/Face ID im Android Keystore bzw. in der iOS-Keychain. Fehler tragen einen code:
// CANCELED, LOCKOUT, INVALIDATED (Biometrie geändert), NOT_STORED, AUTH_ERROR, STORE_FAILED, LOAD_FAILED.
const Bio = native ? registerPlugin("KwBiometric") : null;

window.KopfwetterPlatform = {
  native,
  // Benachrichtigungen werden auf dem Gerät geplant: der Server erfährt nie, wann jemand Tabletten nimmt.
  notify: {
    available: native,
    async permission() {
      try { return (await LocalNotifications.checkPermissions()).display; } catch (e) { return "denied"; }
    },
    async request() {
      try { return (await LocalNotifications.requestPermissions()).display; } catch (e) { return "denied"; }
    },
    // list: [{ id, title, body, at: Date }] – ersetzt alle bisher geplanten
    async replace(list) {
      try {
        const pending = await LocalNotifications.getPending();
        if (pending.notifications.length) await LocalNotifications.cancel({ notifications: pending.notifications.map((n) => ({ id: n.id })) });
        if (!list.length) return;
        await LocalNotifications.schedule({ notifications: list.map((n) => ({
          id: n.id, title: n.title, body: n.body, schedule: { at: n.at, allowWhileIdle: true }, smallIcon: "ic_stat_kopfwetter", channelId: "kw-reminders",
        })) });
      } catch (e) { console.warn("Benachrichtigungen:", e && e.message); }
    },
    async setup(name, description) {
      try { await LocalNotifications.createChannel({ id: "kw-reminders", name, description, importance: 4, visibility: 0 }); } catch (e) { /* iOS: keine Kanäle */ }
    },
  },
  bio: {
    async info() {
      if (!Bio) return { available: false, type: "none", stored: false };
      try { return await Bio.isAvailable(); } catch (e) { return { available: false, type: "none", stored: false }; }
    },
    store: (secret, texts) => Bio.store({ secret, ...texts }),
    async load(texts) { return (await Bio.load(texts)).secret; },
    async remove() { if (Bio) { try { await Bio.remove(); } catch (e) { /* egal */ } } },
  },
  usingPolyfill,
  apiBase: storedServer() || __API_BASE__,
  defaultServer: __API_BASE__,
  serverPattern: ORIGIN_RE,
  // Neuer Server: wird beim nächsten Start verwendet. Anmeldung und gespeicherte Schlüssel gehören zum alten Server
  // und werden vom Aufrufer gelöscht.
  setServer(url) {
    if (url && !ORIGIN_RE.test(url)) throw new Error("bad server");
    try { if (!url || url === __API_BASE__) localStorage.removeItem(SERVER_KEY); else localStorage.setItem(SERVER_KEY, url); } catch (e) { /* egal */ }
  },
  // Token im Keychain (iOS) bzw. Android Keystore, nicht im WebView-Speicher
  async getToken() { return native ? await SecureStorage.getItem(TOKEN_KEY) : null; },
  async setToken(t) { if (native) await SecureStorage.setItem(TOKEN_KEY, t); },
  async clearToken() { if (native) await SecureStorage.removeItem(TOKEN_KEY); },
  // PDF/CSV: in den App-Cache schreiben und das Teilen-Menü öffnen (Dateien, Mail, Drucken …)
  async saveFile(blob, filename) {
    const data = await blobToBase64(blob);
    const res = await Filesystem.writeFile({ path: filename, data, directory: Directory.Cache });
    try {
      await Share.share({ title: filename, url: res.uri, dialogTitle: "Speichern oder teilen" });
    } finally {
      // Kopie im Cache nach kurzer Zeit wieder löschen (enthält Gesundheitsdaten im Klartext)
      setTimeout(() => Filesystem.deleteFile({ path: filename, directory: Directory.Cache }).catch(() => {}), 120000);
    }
  },
};

if (native) {
  const setBar = () => StatusBar.setStyle({ style: matchMedia("(prefers-color-scheme: dark)").matches ? Style.Dark : Style.Light }).catch(() => {});
  setBar();
  matchMedia("(prefers-color-scheme: dark)").addEventListener("change", setBar);
  // Android-Zurücktaste: offene Formulare schließen statt die App zu beenden
  App.addListener("backButton", ({ canGoBack }) => {
    const cancel = document.querySelector("#phq-form:not([hidden]) #phq-cancel");
    if (cancel) return cancel.click();
    if (canGoBack) history.back(); else App.minimizeApp();
  });
}
