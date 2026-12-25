/** The admin's Campus365 token lives in sessionStorage only: it goes when the tab closes, and never in a cookie
 * or localStorage. Nothing else about the admin is kept. */
const KEY = "admission-aid.admin.token";

export function loadToken(): string | null {
  try {
    return window.sessionStorage.getItem(KEY);
  } catch {
    return null;
  }
}

export function saveToken(token: string): void {
  try {
    window.sessionStorage.setItem(KEY, token);
  } catch {
    // Storage blocked: the session lasts until reload.
  }
}

export function clearToken(): void {
  try {
    window.sessionStorage.removeItem(KEY);
  } catch {
    // Nothing stored.
  }
}
