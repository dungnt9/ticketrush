import { useEffect, useRef } from 'react'

// Calls `callback` now and then every `intervalMs` while `enabled`.
// Pauses when the tab is hidden, so idle tabs do not load the API during a flash sale.
export function usePolling(callback, intervalMs, enabled = true) {
  const savedCallback = useRef(callback)
  savedCallback.current = callback

  useEffect(() => {
    if (!enabled) return undefined

    const tick = () => {
      if (document.visibilityState === 'visible') savedCallback.current()
    }
    tick()
    const id = setInterval(tick, intervalMs)
    return () => clearInterval(id)
  }, [intervalMs, enabled])
}
