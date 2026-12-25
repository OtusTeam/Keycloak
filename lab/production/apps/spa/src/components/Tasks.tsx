import { useCallback, useEffect, useState } from 'react';
import { getAccessToken } from '../auth';

interface Task {
  id: number;
  title: string;
  description?: string;
  status: string;
  priority?: string;
  created_at: string;
}

const apiBase = () =>
  (import.meta.env.VITE_API_BASE_URL || 'https://app.iam-course.local/api').replace(/\/$/, '');

export default function Tasks() {
  const [tasks, setTasks] = useState<Task[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    const token = await getAccessToken();
    if (!token) {
      throw new Error('No access token — please log in again.');
    }
    const resp = await fetch(`${apiBase()}/tasks`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    if (!resp.ok) {
      throw new Error(`API error: ${resp.status} ${resp.statusText}`);
    }
    const data: Task[] = await resp.json();
    setTasks(Array.isArray(data) ? data : []);
  }, []);

  useEffect(() => {
    let mounted = true;
    (async () => {
      try {
        await load();
      } catch (err) {
        if (mounted) setError(err instanceof Error ? err.message : 'Failed to fetch tasks');
      } finally {
        if (mounted) setLoading(false);
      }
    })();
    return () => {
      mounted = false;
    };
  }, [load]);

  const notify = async (id: number) => {
    setNotice(null);
    const token = await getAccessToken();
    if (!token) return;
    const resp = await fetch(`${apiBase()}/tasks/${id}/notify`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ message: 'notify from spa' }),
    });
    const body = await resp.json().catch(() => ({}));
    setNotice(resp.ok ? `Notify #${id}: ok` : `Notify #${id}: ${resp.status} ${body.error || ''}`);
  };

  if (loading) {
    return <div className="loading">Loading tasks…</div>;
  }

  if (error) {
    return (
      <div className="error-box">
        <h2>Error</h2>
        <p>{error}</p>
      </div>
    );
  }

  if (tasks.length === 0) {
    return (
      <div className="empty-state">
        <h2>No tasks found</h2>
        <p>Your task list is empty. Tasks created via the API will appear here.</p>
      </div>
    );
  }

  return (
    <div className="tasks-page">
      <h1>Your Tasks</h1>
      {notice && <p className="task-desc">{notice}</p>}
      <div className="task-list">
        {tasks.map((task) => (
          <div key={task.id} className="task-card">
            <div className="task-header">
              <span className="task-id">#{task.id}</span>
              <span className={`task-status status-${(task.status || 'todo').toLowerCase()}`}>
                {task.status}
              </span>
              {task.priority ? (
                <span className={`task-priority priority-${task.priority.toLowerCase()}`}>
                  {task.priority}
                </span>
              ) : null}
            </div>
            <h3 className="task-title">{task.title}</h3>
            {task.description ? <p className="task-desc">{task.description}</p> : null}
            <small className="task-date">
              Created: {task.created_at ? new Date(task.created_at).toLocaleString() : '—'}
            </small>
            <div>
              <button className="btn" type="button" onClick={() => notify(task.id)}>
                Notify
              </button>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}
