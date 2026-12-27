import { eventCover, eventDateBadge, formatEventDate } from '../utils/format.js'

// Every event is seeded with 100 seats (deploy/helm/ticketrush/files/init.sql).
const TOTAL_SEATS = 100

export default function EventCard({ event, selected, onSelect }) {
  const soldOut = event.available === 0
  const badge = eventDateBadge(event.startsAt)
  const soldPercent = Math.round(((TOTAL_SEATS - event.available) / TOTAL_SEATS) * 100)

  return (
    <button
      type="button"
      className={`event-card${selected ? ' event-card--selected' : ''}`}
      onClick={() => onSelect(event.id)}
      aria-pressed={selected}
    >
      <div className="event-card__cover" style={{ background: eventCover(event.id) }}>
        <span className="date-badge">
          <span className="date-badge__day">{badge.day}</span>
          <span className="date-badge__month">{badge.month}</span>
        </span>
        {soldOut && <span className="tag tag--danger">Hết vé</span>}
        {!soldOut && event.available <= 20 && <span className="tag tag--warning">Sắp hết</span>}
      </div>
      <div className="event-card__body">
        <h3 className="event-card__title">{event.name}</h3>
        <p className="event-card__date">{formatEventDate(event.startsAt)}</p>
        <div className="progress" aria-label={`Đã bán ${soldPercent}%`}>
          <div className="progress__bar" style={{ width: `${soldPercent}%` }} />
        </div>
        <p className="event-card__stock">
          <strong>{event.available}</strong> / {TOTAL_SEATS} ghế còn trống
        </p>
      </div>
    </button>
  )
}
