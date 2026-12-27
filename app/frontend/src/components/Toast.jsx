import { useEffect } from 'react'

const AUTO_HIDE_MS = 4000

export default function Toast({ toast, onClose }) {
  useEffect(() => {
    if (!toast) return undefined
    const id = setTimeout(onClose, AUTO_HIDE_MS)
    return () => clearTimeout(id)
  }, [toast, onClose])

  if (!toast) return null

  return (
    <div className={`toast toast--${toast.type}`} role="status">
      <span>{toast.message}</span>
      <button type="button" className="toast__close" onClick={onClose} aria-label="Đóng">×</button>
    </div>
  )
}
