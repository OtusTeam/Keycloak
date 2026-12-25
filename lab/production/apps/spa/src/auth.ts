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
  import.meta.env.VITE_OIDC_AUTHORITY || 'https://auth.iam-course.local/realms/iam-course';
const redirectUri =
  import.meta.env.VITE_OIDC_REDIRECT_URI || 'https://app.iam-course.local/callback';

// Built-in Keycloak paths. Passing them skips the discovery fetch.
// That fetch is a different origin (auth.*) and dies silently on the
// self-signed course certificate, so the login button appears dead.
const metadata = {
  issuer: authority,
  authorization_endpoint: `${authority}/protocol/openid-connect/auth`,
  token_endpoint: `${authority}/protocol/openid-connect/token`,
  userinfo_endpoint: `${authority}/protocol/openid-connect/userinfo`,
  end_session_endpoint: `${authority}/protocol/openid-connect/logout`,
  jwks_uri: `${authority}/protocol/openid-connect/certs`,
  revocation_endpoint: `${authority}/protocol/openid-connect/revoke`,
  introspection_endpoint: `${authority}/protocol/openid-connect/token/introspect`,
};

const oidcConfig = {
  authority,
  metadata,
  client_id: import.meta.env.VITE_OIDC_CLIENT_ID || 'spa-app',
  redirect_uri: redirectUri,
  post_logout_redirect_uri:
    import.meta.env.VITE_OIDC_POST_LOGOUT_REDIRECT_URI ||
    redirectUri.replace(/\/callback\/?$/, '/'),
  response_type: 'code',
  scope: 'openid profile email',

  // PKCE with S256 challenge method
  code_challenge_method: 'S256',

  // Silent renew — refresh tokens without full-page redirect
  automaticSilentRenew: true,
  silent_redirect_uri: redirectUri.replace(/\/callback\/?$/, '/silent-renew'),

  // Store OIDC state in sessionStorage so it survives page reloads
  // but is scoped to the current tab.
  userStore: new WebStorageStateStore({ store: window.sessionStorage }),
};

let reportLoginError: ((message: string) => void) | null = null;

export function setLoginErrorHandler(handler: ((message: string) => void) | null): void {
  reportLoginError = handler;
}

function loginFailure(err: unknown): Error {
  const detail = err instanceof Error ? err.message : String(err);
  const message =
    `${detail}. Open https://auth.iam-course.local, accept the certificate, then click Sign in again.`;
  reportLoginError?.(message);
  return new Error(message);
}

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
  try {
    await userManager.signinRedirect();
  } catch (err) {
    throw loginFailure(err);
  }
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
