import { useMemo } from 'react';
import type { User } from 'oidc-client-ts';
import { decodeJwt } from '../auth';

interface ProfileProps {
  user: User;
}

export default function Profile({ user }: ProfileProps) {
  const decodedAccess = useMemo(() => decodeJwt(user.access_token), [user.access_token]);
  const decodedId = useMemo(() => decodeJwt(user.id_token ?? ''), [user.id_token]);

  const profile = user.profile;
  const accessRoles = (decodedAccess?.realm_access as { roles?: string[] } | undefined)?.roles
    || (Array.isArray(decodedAccess?.roles) ? decodedAccess?.roles as string[] : undefined);
  const roles = Array.isArray(profile.roles)
    ? profile.roles
    : accessRoles?.length
      ? accessRoles
      : [];

  return (
    <div className="profile-page">
      <h1>Profile</h1>

      {/* ── User info ─────────────────────────────────────────── */}
      <section className="profile-section">
        <h2>User Information</h2>
        <div className="info-grid">
          <div className="info-row">
            <span className="info-label">Name</span>
            <span className="info-value">{profile.name ?? '—'}</span>
          </div>
          <div className="info-row">
            <span className="info-label">Username</span>
            <span className="info-value">{profile.preferred_username ?? '—'}</span>
          </div>
          <div className="info-row">
            <span className="info-label">Email</span>
            <span className="info-value">{profile.email ?? '—'}</span>
          </div>
          <div className="info-row">
            <span className="info-label">Email Verified</span>
            <span className="info-value">{profile.email_verified ? 'Yes' : 'No'}</span>
          </div>
          <div className="info-row">
            <span className="info-label">Subject (sub)</span>
            <span className="info-value mono">{profile.sub ?? '—'}</span>
          </div>
          <div className="info-row">
            <span className="info-label">Roles</span>
            <span className="info-value">{roles.length ? roles.join(', ') : '—'}</span>
          </div>
        </div>
      </section>

      {/* ── Token info ───────────────────────────────────────── */}
      <section className="profile-section">
        <h2>Token Information</h2>
        <div className="info-grid">
          <div className="info-row">
            <span className="info-label">Token Type</span>
            <span className="info-value">{user.token_type || 'Bearer'}</span>
          </div>
          <div className="info-row">
            <span className="info-label">Scope</span>
            <span className="info-value">{user.scope || '—'}</span>
          </div>
          <div className="info-row">
            <span className="info-label">Expires At</span>
            <span className="info-value">
              {user.expires_at ? new Date(user.expires_at * 1000).toLocaleString() : '—'}
            </span>
          </div>
          <div className="info-row">
            <span className="info-label">Expired</span>
            <span className="info-value">{user.expired ? 'Yes' : 'No'}</span>
          </div>
        </div>
      </section>

      {/* ── Decoded Access Token ──────────────────────────────── */}
      {decodedAccess && (
        <section className="profile-section">
          <h2>Decoded Access Token (JWT)</h2>
          <pre className="jwt-display">{JSON.stringify(decodedAccess, null, 2)}</pre>
        </section>
      )}

      {/* ── Decoded ID Token ──────────────────────────────────── */}
      {decodedId && (
        <section className="profile-section">
          <h2>Decoded ID Token (JWT)</h2>
          <pre className="jwt-display">{JSON.stringify(decodedId, null, 2)}</pre>
        </section>
      )}

      {/* ── Raw tokens (truncated) ────────────────────────────── */}
      <section className="profile-section">
        <h2>Raw Tokens</h2>
        <details>
          <summary>Access Token (click to expand)</summary>
          <pre className="jwt-display raw">{user.access_token}</pre>
        </details>
        {user.id_token && (
          <details>
            <summary>ID Token (click to expand)</summary>
            <pre className="jwt-display raw">{user.id_token}</pre>
          </details>
        )}
        {user.refresh_token && (
          <details>
            <summary>Refresh Token (click to expand)</summary>
            <pre className="jwt-display raw">{user.refresh_token}</pre>
          </details>
        )}
      </section>
    </div>
  );
}
