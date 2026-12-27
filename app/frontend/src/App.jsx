import { useCallback, useState } from 'react'
import { reserveSeat } from './api/bookingApi.js'
import { useEvents } from './hooks/useEvents.js'
import { useSeats } from './hooks/useSeats.js'
import AppHeader from './components/AppHeader.jsx'
import BookingPanel from './components/BookingPanel.jsx'
import EventList from './components/EventList.jsx'
import SeatMap from './components/SeatMap.jsx'
import Toast from './components/Toast.jsx'

export default function App() {
  const { events, loading: eventsLoading, error: eventsError, refresh: refreshEvents } = useEvents()
  const [selectedEventId, setSelectedEventId] = useState(null)
  const { seats, loading: seatsLoading, refresh: refreshSeats } = useSeats(selectedEventId)
  const [selectedSeat, setSelectedSeat] = useState(null)
  const [customer, setCustomer] = useState('')
  const [submitting, setSubmitting] = useState(false)
  const [toast, setToast] = useState(null)
  const closeToast = useCallback(() => setToast(null), [])

  const selectedEvent = events.find(event => event.id === selectedEventId)

  function selectEvent(eventId) {
    setSelectedEventId(eventId)
    setSelectedSeat(null)
  }

  async function confirmBooking() {
    setSubmitting(true)
    try {
      const response = await reserveSeat(selectedSeat.id, customer.trim())
      if (response.ok) {
        setToast({ type: 'success', message: `Thành công! Ghế ${selectedSeat.label} là của bạn.` })
      } else if (response.status === 409) {
        setToast({ type: 'error', message: `Chậm một nhịp: ghế ${selectedSeat.label} vừa có người mua.` })
      } else {
        setToast({ type: 'error', message: `Lỗi ${response.status}: ${response.body.error ?? 'thử lại sau'}` })
      }
      setSelectedSeat(null)
      await Promise.all([refreshSeats(), refreshEvents()])
    } catch {
      setToast({ type: 'error', message: 'Mất kết nối tới máy chủ, thử lại sau.' })
    } finally {
      setSubmitting(false)
    }
  }

  return (
    <div className="app">
      <AppHeader />
      <main className="app__content">
        <section className="hero">
          <h1 className="hero__title">Săn vé trong vài giây.</h1>
          <p className="hero__subtitle">
            Chọn sự kiện, chọn ghế, giữ chỗ. Sơ đồ ghế cập nhật trực tiếp.
          </p>
        </section>

        <h2 className="section-title">Sự kiện</h2>
        <EventList
          events={events}
          loading={eventsLoading}
          error={eventsError}
          selectedEventId={selectedEventId}
          onSelect={selectEvent}
        />

        {selectedEventId != null && (
          <div className="booking-layout">
            <SeatMap
              seats={seats}
              loading={seatsLoading}
              selectedSeatId={selectedSeat?.id}
              onSelect={setSelectedSeat}
            />
            <BookingPanel
              event={selectedEvent}
              seat={selectedSeat}
              customer={customer}
              onCustomerChange={setCustomer}
              onConfirm={confirmBooking}
              submitting={submitting}
            />
          </div>
        )}
      </main>
      <footer className="app-footer">TicketRush · .NET 10 · React · Kubernetes</footer>
      <Toast toast={toast} onClose={closeToast} />
    </div>
  )
}
