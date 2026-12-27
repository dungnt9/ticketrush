export default function BookingPanel({ event, seat, customer, onCustomerChange, onConfirm, submitting }) {
  const canSubmit = Boolean(seat && customer.trim()) && !submitting

  function handleSubmit(formEvent) {
    formEvent.preventDefault()
    if (canSubmit) onConfirm()
  }

  return (
    <aside className="booking-panel">
      <h2 className="booking-panel__title">Đặt vé</h2>
      <dl className="booking-panel__summary">
        <dt>Sự kiện</dt>
        <dd>{event ? event.name : '—'}</dd>
        <dt>Ghế</dt>
        <dd className="booking-panel__seat">{seat ? seat.label : 'Chọn ghế trên sơ đồ'}</dd>
      </dl>
      <form onSubmit={handleSubmit}>
        <label className="field">
          <span className="field__label">Tên người mua</span>
          <input
            className="field__input"
            placeholder="Nguyễn Văn A"
            value={customer}
            maxLength={100}
            onChange={changeEvent => onCustomerChange(changeEvent.target.value)}
          />
        </label>
        <button type="submit" className="button button--primary" disabled={!canSubmit}>
          {submitting ? 'Đang giữ ghế…' : 'Giữ ghế ngay'}
        </button>
      </form>
      <p className="booking-panel__hint">
        Mỗi ghế chỉ bán cho đúng một người: nếu ai đó nhanh hơn, bạn sẽ được báo ngay.
      </p>
    </aside>
  )
}
