import EventCard from './EventCard.jsx'

export default function EventList({ events, loading, error, selectedEventId, onSelect }) {
  if (loading) {
    return (
      <div className="event-grid">
        <div className="skeleton skeleton--card" />
        <div className="skeleton skeleton--card" />
      </div>
    )
  }

  if (error) {
    return <p className="empty-state">Không tải được danh sách sự kiện ({error}). Đang thử lại…</p>
  }

  return (
    <div className="event-grid">
      {events.map(event => (
        <EventCard
          key={event.id}
          event={event}
          selected={event.id === selectedEventId}
          onSelect={onSelect}
        />
      ))}
    </div>
  )
}
