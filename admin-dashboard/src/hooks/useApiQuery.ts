import {
  useCallback,
  useEffect,
  useState,
} from "react";

interface QueryState<T> {
  data: T | null;
  error: string | null;
  isLoading: boolean;
  isRefreshing: boolean;
}

export function useApiQuery<T>(
  query: (signal: AbortSignal) => Promise<T>,
) {
  const [revision, setRevision] = useState(0);

  const [state, setState] = useState<QueryState<T>>({
    data: null,
    error: null,
    isLoading: true,
    isRefreshing: false,
  });

  const refresh = useCallback(() => {
    setRevision((current) => current + 1);
  }, []);

  useEffect(() => {
    const controller = new AbortController();

    const timer = window.setTimeout(async () => {
      if (controller.signal.aborted) return;

      setState((current) => ({
        ...current,
        error: null,
        isLoading: current.data === null,
        isRefreshing: current.data !== null,
      }));

      try {
        const data = await query(controller.signal);

        if (controller.signal.aborted) return;

        setState({
          data,
          error: null,
          isLoading: false,
          isRefreshing: false,
        });
      } catch (error) {
        if (controller.signal.aborted) return;

        setState((current) => ({
          ...current,
          error:
            error instanceof Error
              ? error.message
              : "Unable to load data.",
          isLoading: false,
          isRefreshing: false,
        }));
      }
    }, 0);

    return () => {
      window.clearTimeout(timer);
      controller.abort();
    };
  }, [query, revision]);

  return {
    ...state,
    refresh,
  };
}