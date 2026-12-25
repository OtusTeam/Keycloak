import { UserManager, WebStorageStateStore, type User } from 'oidc-client-ts';

/**
 * OIDC configuration for the production SPA.
 *
 * Uses Authorization Code Flow with PKCE (S256) — the recommended
 * approach for public SPA clients that cannot store a client secret.
 * Silent renew is enabled so tokens are refreshed without a full
 * redirect when a valid refresh token / session cookie is available.
 */

const authority =
  import.meta.env.VITE_OIDC_AUTHORITY || 'http://localhost:8080/realms/ctf-realm';
const redirectUri =
  import.meta.env.VITE_OIDC_REDIRECT_URI || 'http://localhost:3001/callback';

const oidcConfig = {
  authority,
  client_id: import.meta.env.VITE_OIDC_CLIENT_ID || 'spa-vulnerable',
  redirect_uri: redirectUri,
  post_logout_redirect_uri:
    import.meta.env.VITE_OIDC_POST_LOGOUT_REDIRECT_URI ||
    redirectUri.replace(/\/callback\/?$/, '/'),
  response_type: 'code',
  scope: 'openid profile email',

  // Must match spa-vulnerable pkce.code.challenge.method (S256)
  code_challenge_method: 'S256',

  automaticSilentRenew: true,
  silent_redirect_uri: redirectUri.replace(/\/callback\/?$/, '/silent-renew'),

  // Store OIDC state in sessionStorage so it survives page reloads
  // but is scoped to the current tab.
  userStore: new WebStorageStateStore({ store: window.sessionStorage }),
};

export const userManager = new UserManager(oidcConfig);

/**
 * Get the current authenticated user (or null).
 */
export async function getUser(): Promise<User | null> {
  return userManager.getUser();
}

/**
 * Redirect to Keycloak login page.
 */
export async function login(): Promise<void> {
  await userManager.signinRedirect();
}

/**
 * Handle the OIDC callback after login redirect.
 */
export async function signinCallback(): Promise<User> {
  return userManager.signinRedirectCallback();
}

/**
 * Sign out and redirect to Keycloak logout.
 */
export async function logout(): Promise<void> {
  await userManager.signoutRedirect();
}

/**
 * Get a valid access token, refreshing silently if possible.
 * Returns null if the user is not authenticated.
 */
export async function getAccessToken(): Promise<string | null> {
  const user = await userManager.getUser();
  if (!user) return null;
  if (user.expired) {
    try {
      const renewed = await userManager.signinSilent();
      return renewed?.access_token ?? null;
    } catch {
      return null;
    }
  }
  return user.access_token;
}

/**
 * Decode a JWT payload without verification (for display only).
 */
export function decodeJwt(token: string): Record<string, unknown> | null {
  try {
    const [, payload] = token.split('.');
    if (!payload) return null;
    const json = atob(payload.replace(/-/g, '+').replace(/_/g, '/'));
    return JSON.parse(decodeURIComponent(escape(json)));
  } catch {
    return null;
  }
}
