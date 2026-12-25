import { useEffect, useState } from 'react';
import { signinCallback } from '../auth';

interface CallbackProps {
  onSuccess: () => void;
}

export default function Callback({ onSuccess }: CallbackProps) {
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    let mounted = true;

    (async () => {
      try {
        await signinCallback();
        if (mounted) onSuccess();
      } catch (err) {
        if (mounted) {
          setError(err instanceof Error ? err.message : 'Callback failed');
        }
      }
    })();

    return () => {
      mounted = false;
    };
  }, [onSuccess]);

  if (error) {
    return (
      <div className="error-box">
        <h2>Authentication Error</h2>
        <p>{error}</p>
      </div>
    );
  }

  return (
    <div className="callback-page">
      <div className="spinner" />
      <p>Completing authentication…</p>
    </div>
  );
}
