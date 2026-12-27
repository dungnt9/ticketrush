import { useCallback, useState } from 'react'
import { getSeats } from '../api/bookingApi.js'
import { usePolling } from './usePolling.js'

// Live seat map: other buyers take seats while you look, so refresh often.
const REFRESH_MS = 3000

export function useSeats(eventId) {
  const [seats, setSeats] = useState([])
  const [loadedFor, setLoadedFor] = useState(null)

  const refresh = useCallback(async () => {
    if (eventId == null) return
    const response = await getSeats(eventId)
    if (response.ok) {
      setSeats(response.body)
      setLoadedFor(eventId)
    }
  }, [eventId])

  usePolling(refresh, REFRESH_MS, eventId != null)

  const loading = eventId != null && loadedFor !== eventId
  return { seats: loading ? [] : seats, loading, refresh }
}
