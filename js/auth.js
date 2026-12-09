// Thin wrapper that exposes Google Identity Services (GIS) token requests as Promises.
// Called from Ruby via JS.global[:TicketAuth]. The token lives only in memory (gone on reload).
(() => {
  const SCOPE = "https://www.googleapis.com/auth/drive.file";
  const MARGIN_MS = 60 * 1000; // treat the token as expired 1 minute early

  let client = null;
  let token = null;   // { value, expiresAt }
  let pending = null; // in-flight { promise, resolve, reject }
  let markReady;
  const ready = new Promise((resolve) => (markReady = resolve));

  function ensureClient() {
    if (client) return;
    client = google.accounts.oauth2.initTokenClient({
      client_id: window.APP_CONFIG.clientId,
      scope: SCOPE,
      callback: (resp) => {
        const p = pending;
        pending = null;
        if (!p) return;
        if (resp.error) {
          p.reject(new Error(`${resp.error} ${resp.error_description || ""}`));
          return;
        }
        token = { value: resp.access_token, expiresAt: Date.now() + Number(resp.expires_in) * 1000 - MARGIN_MS };
        p.resolve(token.value);
      },
      // popup blocked or closed (type: popup_failed_to_open / popup_closed / unknown)
      error_callback: (err) => {
        const p = pending;
        pending = null;
        if (p) p.reject(new Error(err.type));
      },
    });
  }

  function request() {
    if (pending) return pending.promise; // only one popup no matter how many concurrent calls
    ensureClient();
    let resolve, reject;
    const promise = new Promise((res, rej) => { resolve = res; reject = rej; });
    pending = { promise, resolve, reject };
    client.requestAccessToken({ prompt: "" }); // skip the consent screen if already granted
    return promise;
  }

  window.TicketAuth = {
    onGisLoad() { markReady(); },
    whenReady() { return ready; },
    isSignedIn() { return !!token && token.expiresAt > Date.now(); },
    // Returns the valid token if any; otherwise requests a new one via popup.
    // Note: browsers block the popup unless it follows a user action (click).
    getToken() {
      if (this.isSignedIn()) return Promise.resolve(token.value);
      return ready.then(request);
    },
    invalidate() { token = null; },
    signOut() {
      if (token) google.accounts.oauth2.revoke(token.value, () => {});
      token = null;
    },
  };
})();
