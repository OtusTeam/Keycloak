import { useEffect, useState } from 'react';
import { Routes, Route, NavLink, Navigate, useNavigate } from 'react-router-dom';
import type { User } from 'oidc-client-ts';
import { userManager, login, logout, getUser, setLoginErrorHandler } from './auth';
import Login from './components/Login';
import Tasks from './components/Tasks';
import Callback from './components/Callback';
import SilentRenew from './components/SilentRenew';
import Profile from './components/Profile';

export default function App() {
  const [user, setUser] = useState<User | null>(null);
  const [loading, setLoading] = useState(true);
  const [loginError, setLoginError] = useState<string | null>(null);
  const navigate = useNavigate();

  useEffect(() => {
    let mounted = true;

    (async () => {
      try {
        const u = await getUser();
        if (mounted) {
          setUser(u);
          setLoading(false);
        }
      } catch {
        if (mounted) setLoading(false);
      }
    })();

    // Listen for token renewal / user loaded events
    const onLoad = async () => {
      const u = await userManager.getUser();
      if (mounted) setUser(u);
    };
    userManager.events.addUserLoaded(onLoad);

    const onUnload = () => {
      if (mounted) setUser(null);
    };
    userManager.events.addUserUnloaded(onUnload);

    const onExpired = () => {
      if (mounted) setUser(null);
    };
    userManager.events.addAccessTokenExpired(onExpired);

    setLoginErrorHandler(setLoginError);

    return () => {
      mounted = false;
      setLoginErrorHandler(null);
      userManager.events.removeUserLoaded(onLoad);
      userManager.events.removeUserUnloaded(onUnload);
      userManager.events.removeAccessTokenExpired(onExpired);
    };
  }, []);

  if (loading) {
    return (
      <div className="app">
        <div className="loading">Loading…</div>
      </div>
    );
  }

  const isAuthenticated = !!user && !user.expired;

  const handleLogout = async () => {
    await logout();
  };

  return (
    <div className="app">
      <header className="header">
        <div className="header-brand">
          <span className="logo">IAM Course</span>
          <span className="subtitle">Task Tracker</span>
        </div>
        <nav className="nav">
          {isAuthenticated && (
            <>
              <NavLink to="/tasks" className={({ isActive }) => (isActive ? 'nav-link active' : 'nav-link')}>
                Tasks
              </NavLink>
              <NavLink to="/profile" className={({ isActive }) => (isActive ? 'nav-link active' : 'nav-link')}>
                Profile
              </NavLink>
            </>
          )}
        </nav>
        <div className="header-user">
          {isAuthenticated ? (
            <>
              <span className="user-name">{user!.profile?.name || user!.profile?.preferred_username || 'User'}</span>
              <button className="btn btn-logout" onClick={handleLogout}>
                Logout
              </button>
            </>
          ) : (
            <button className="btn btn-login" type="button" onClick={() => void login()}>
              Login
            </button>
          )}
        </div>
      </header>

      <main className="main">
        <Routes>
          <Route
            path="/"
            element={isAuthenticated ? <Navigate to="/tasks" replace /> : <Login error={loginError} />}
          />
          <Route path="/callback" element={<Callback onSuccess={() => navigate('/tasks')} />} />
          <Route path="/silent-renew" element={<SilentRenew />} />
          <Route
            path="/tasks"
            element={isAuthenticated ? <Tasks /> : <Navigate to="/" replace />}
          />
          <Route
            path="/profile"
            element={isAuthenticated ? <Profile user={user!} /> : <Navigate to="/" replace />}
          />
          <Route path="*" element={<Navigate to="/" replace />} />
        </Routes>
      </main>

      <footer className="footer">
        <span>IAM Course — Task Tracker SPA · Authorization Code Flow + PKCE (S256)</span>
      </footer>
    </div>
  );
}
