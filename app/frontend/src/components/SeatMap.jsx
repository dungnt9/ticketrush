import { groupSeatsByRow } from '../utils/format.js'
import SeatLegend from './SeatLegend.jsx'

const AVAILABLE = 'AVAILABLE'

export default function SeatMap({ seats, loading, selectedSeatId, onSelect }) {
  if (loading) return <div className="skeleton skeleton--map" />

  return (
    <section className="seat-map" aria-label="Sơ đồ ghế">
      <div className="stage">SÂN KHẤU</div>
      <div className="seat-rows">
        {groupSeatsByRow(seats).map(([row, rowSeats]) => (
          <div className="seat-row" key={row}>
            <span className="seat-row__label">{row}</span>
            {rowSeats.map(seat => {
              const available = seat.status === AVAILABLE
              const selected = seat.id === selectedSeatId
              const state = selected ? 'selected' : available ? 'available' : 'reserved'
              return (
                <button
                  type="button"
                  key={seat.id}
                  className={`seat seat--${state}`}
                  disabled={!available}
                  onClick={() => onSelect(seat)}
                  title={`Ghế ${seat.label}${available ? '' : ' (đã bán)'}`}
                  aria-pressed={selected}
                >
                  {seat.label.replace(/^[A-Z]+/, '')}
                </button>
              )
            })}
            <span className="seat-row__label">{row}</span>
          </div>
        ))}
      </div>
      <SeatLegend />
    </section>
  )
}
