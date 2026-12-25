import { login } from '../auth';

export default function Login({ error }: { error?: string | null }) {
  return (
    <div className="login-page">
      <div className="login-card">
        <h1>Task Tracker</h1>
        <p className="login-desc">
          A secure IAM course application demonstrating <strong>Authorization Code Flow
          with PKCE (S256)</strong> through Keycloak.
        </p>
        <ul className="login-features">
          <li>OIDC / OAuth 2.0 authentication via Keycloak</li>
          <li>Bearer token authorization for API calls</li>
          <li>Silent token renewal (no page reload)</li>
          <li>Protected routes with automatic redirect</li>
        </ul>
        <button className="btn btn-login btn-large" type="button" onClick={() => void login()}>
          Sign in with Keycloak
        </button>
        {error ? <p className="login-error">{error}</p> : null}
      </div>
    </div>
  );
}
