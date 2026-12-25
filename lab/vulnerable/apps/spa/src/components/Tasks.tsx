import { useEffect, useState } from 'react';
import { getAccessToken } from '../auth';

interface Task {
  id: number;
  title: string;
  description?: string;
  status: string;
  priority?: string;
  created_at?: string;
}

export default function Tasks() {
  const [tasks, setTasks] = useState<Task[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    let mounted = true;

    (async () => {
      setLoading(true);
      setError(null);

      try {
        const token = await getAccessToken();
        if (!token) {
          throw new Error('No access token — please log in again.');
        }

        const baseUrl = import.meta.env.VITE_API_BASE_URL;
        const resp = await fetch(`${baseUrl}/tasks`, {
          headers: {
            Authorization: `Bearer ${token}`,
            'Content-Type': 'application/json',
          },
        });

        if (!resp.ok) {
          throw new Error(`API error: ${resp.status} ${resp.statusText}`);
        }

        const data = await resp.json();
        const list: Task[] = Array.isArray(data)
          ? data
          : Array.isArray(data?.tasks)
            ? data.tasks
            : [];
        if (mounted) {
          setTasks(list);
          setLoading(false);
        }
      } catch (err) {
        if (mounted) {
          setError(err instanceof Error ? err.message : 'Failed to fetch tasks');
          setLoading(false);
        }
      }
    })();

    return () => {
      mounted = false;
    };
  }, []);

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
      <div className="task-list">
        {tasks.map((task) => (
          <div key={task.id} className="task-card">
            <div className="task-header">
              <span className="task-id">#{task.id}</span>
              <span className={`task-status status-${(task.status || 'todo').toLowerCase()}`}>{task.status}</span>
              {task.priority ? (
                <span className={`task-priority priority-${task.priority.toLowerCase()}`}>
                  {task.priority}
                </span>
              ) : null}
            </div>
            <h3 className="task-title">{task.title}</h3>
            <p className="task-desc">{task.description}</p>
            {task.created_at ? (
              <small className="task-date">
                Created: {new Date(task.created_at).toLocaleString()}
              </small>
            ) : null}
          </div>
        ))}
      </div>
    </div>
  );
}
