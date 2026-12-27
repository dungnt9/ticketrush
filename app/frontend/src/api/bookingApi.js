// All calls use relative URLs: nginx (same origin) proxies /api to booking-api.
// No backend host is baked into the bundle, so one image works in every environment.
const API_BASE = '/api'

async function request(path, options = {}) {
  const response = await fetch(`${API_BASE}${path}`, {
    headers: { 'Content-Type': 'application/json' },
    ...options,
  })
  // 502/504 from a proxy have an HTML body: do not let JSON parsing hide the real status.
  const body = await response.json().catch(() => ({ error: response.statusText }))
  return { ok: response.ok, status: response.status, body }
}

export function getEvents() {
  return request('/events')
}

export function getSeats(eventId) {
  return request(`/events/${eventId}/seats`)
}

export function reserveSeat(seatId, customer) {
  return request(`/seats/${seatId}/reserve`, {
    method: 'POST',
    body: JSON.stringify({ customer }),
  })
}
