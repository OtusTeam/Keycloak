import { useEffect } from 'react';
import { userManager } from '../auth';

export default function SilentRenew() {
  useEffect(() => {
    userManager.signinSilentCallback().catch(() => {
      // iframe callback — errors are handled by the parent page
    });
  }, []);

  return null;
}
