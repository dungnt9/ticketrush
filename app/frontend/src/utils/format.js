// Display helpers. Kept pure (no React) so they are easy to unit test later.

const dateFormatter = new Intl.DateTimeFormat('vi-VN', {
  weekday: 'short',
  day: '2-digit',
  month: '2-digit',
  year: 'numeric',
  hour: '2-digit',
  minute: '2-digit',
  timeZone: 'Asia/Ho_Chi_Minh',
})

export function formatEventDate(isoString) {
  return dateFormatter.format(new Date(isoString))
}

// Seat labels look like "A1".."J10": group them into rows for the seat map.
export function groupSeatsByRow(seats) {
  const rows = new Map()
  for (const seat of seats) {
    const row = seat.label.match(/^[A-Z]+/)?.[0] ?? '?'
    if (!rows.has(row)) rows.set(row, [])
    rows.get(row).push(seat)
  }
  for (const rowSeats of rows.values()) {
    rowSeats.sort((a, b) => seatNumber(a) - seatNumber(b))
  }
  return [...rows.entries()].sort(([a], [b]) => a.localeCompare(b))
}

function seatNumber(seat) {
  return Number(seat.label.replace(/^[A-Z]+/, '')) || 0
}

// A stable gradient per event, so cards look distinct without image assets.
const COVERS = [
  ['#7c3aed', '#db2777'],
  ['#0ea5e9', '#22c55e'],
  ['#f59e0b', '#ef4444'],
  ['#6366f1', '#06b6d4'],
]

export function eventCover(eventId) {
  const [from, to] = COVERS[(eventId - 1) % COVERS.length]
  return `linear-gradient(135deg, ${from}, ${to})`
}

const dayFormatter = new Intl.DateTimeFormat('vi-VN', { day: '2-digit', timeZone: 'Asia/Ho_Chi_Minh' })
const monthFormatter = new Intl.DateTimeFormat('vi-VN', { month: 'short', timeZone: 'Asia/Ho_Chi_Minh' })

// { day: "15", month: "thg 3" } for the calendar badge on event cards.
export function eventDateBadge(isoString) {
  const date = new Date(isoString)
  return { day: dayFormatter.format(date), month: monthFormatter.format(date) }
}
