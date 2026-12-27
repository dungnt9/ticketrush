// Flash-sale load test (k6 — https://grafana.com/docs/k6/).
//
// Models ticket sales opening: traffic ramps from a trickle to a spike, holds, then drops.
// Each virtual user browses events, opens a seat map and tries to buy a random seat.
// 409 Conflict ("seat already taken") is an EXPECTED business outcome, not an error.
//
// Run:  k6 run loadtest/flash-sale.js
//       k6 run -e BASE_URL=http://ticketrush.localtest.me:8090 -e PEAK_RPS=150 loadtest/flash-sale.js
import http from 'k6/http'
import { check } from 'k6'
import { Counter } from 'k6/metrics'

const BASE_URL = __ENV.BASE_URL || 'http://ticketrush.localtest.me:8090'
const PEAK_RPS = Number(__ENV.PEAK_RPS || 100)

const seatsSold = new Counter('seats_sold')
const seatsConflict = new Counter('seats_conflict')

http.setResponseCallback(http.expectedStatuses(200, 409))

export const options = {
  scenarios: {
    flash_sale: {
      // Arrival-rate executor: k6 starts iterations at a fixed rate regardless of how slow
      // the server is — like real users, who don't wait for each other.
      executor: 'ramping-arrival-rate',
      startRate: 5,
      timeUnit: '1s',
      preAllocatedVUs: 50,
      maxVUs: 300,
      stages: [
        { target: 5, duration: '30s' },          // before sales open
        { target: PEAK_RPS, duration: '30s' },   // sales open: spike
        { target: PEAK_RPS, duration: '3m' },    // hold the peak
        { target: 5, duration: '30s' },          // traffic drops
      ],
    },
  },
  thresholds: {
    http_req_failed: ['rate<0.01'],                  // < 1% real errors (5xx, timeouts)
    'http_req_duration{name:events}': ['p(95)<800'], // p95 of the main page API
    'http_req_duration{name:reserve}': ['p(95)<800'],
  },
}

export default function () {
  const events = http.get(`${BASE_URL}/api/events`, { tags: { name: 'events' } })
  check(events, { 'events 200': r => r.status === 200 })

  const eventId = 1 + Math.floor(Math.random() * 2)
  const seats = http.get(`${BASE_URL}/api/events/${eventId}/seats`, { tags: { name: 'seats' } })
  if (!check(seats, { 'seats 200': r => r.status === 200 })) {
    return
  }

  const seatList = seats.json()
  const seat = seatList[Math.floor(Math.random() * seatList.length)]
  const reserve = http.post(
    `${BASE_URL}/api/seats/${seat.id}/reserve`,
    JSON.stringify({ customer: `vu${__VU}-it${__ITER}` }),
    { headers: { 'Content-Type': 'application/json' }, tags: { name: 'reserve' } },
  )

  check(reserve, { 'reserve 200 or 409': r => r.status === 200 || r.status === 409 })
  if (reserve.status === 200) seatsSold.add(1)
  if (reserve.status === 409) seatsConflict.add(1)
}
