export default function SeatLegend() {
  return (
    <ul className="seat-legend">
      <li><span className="seat seat--sample seat--available" /> Còn trống</li>
      <li><span className="seat seat--sample seat--selected" /> Đang chọn</li>
      <li><span className="seat seat--sample seat--reserved" /> Đã bán</li>
    </ul>
  )
}
