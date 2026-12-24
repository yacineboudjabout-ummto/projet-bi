const pending = new Map<string, Promise<void>>();

/** Adds a script from public/ once per document, however many times the dashboard is mounted. */
export function loadScript(src: string): Promise<void> {
  let promise = pending.get(src);
  if (!promise) {
    promise = new Promise((resolve, reject) => {
      const el = document.createElement("script");
      el.src = src;
      el.onload = () => resolve();
      el.onerror = () => {
        pending.delete(src);
        el.remove();
        reject(new Error(`Could not load ${src}`));
      };
      document.head.append(el);
    });
    pending.set(src, promise);
  }
  return promise;
}
