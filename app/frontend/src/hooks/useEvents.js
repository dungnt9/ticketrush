import { useCallback, useState } from 'react'
import { getEvents } from '../api/bookingApi.js'
import { usePolling } from './usePolling.js'

const REFRESH_MS = 5000

export function useEvents() {
  const [events, setEvents] = useState([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState(null)

  const refresh = useCallback(async () => {
    try {
      const response = await getEvents()
      if (!response.ok) throw new Error(`HTTP ${response.status}`)
      setEvents(response.body)
      setError(null)
    } catch (err) {
      setError(err.message)
    } finally {
      setLoading(false)
    }
  }, [])

  usePolling(refresh, REFRESH_MS)
  return { events, loading, error, refresh }
}
