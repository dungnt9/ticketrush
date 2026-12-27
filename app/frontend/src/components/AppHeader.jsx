export default function AppHeader() {
  return (
    <header className="app-header">
      <div className="brand">
        <span className="brand__logo" aria-hidden="true">◆</span>
        <span className="brand__name">TicketRush</span>
      </div>
      <span className="live-badge" title="Flash sale đang diễn ra">
        <span className="live-badge__dot" aria-hidden="true" />
        <span className="live-badge__text">Flash sale đang diễn ra</span>
      </span>
    </header>
  )
}
