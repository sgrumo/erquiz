import "../css/app.css"

import { Socket } from "phoenix"
import { LiveSocket } from "phoenix_live_view"

const csrfToken = document
  .querySelector("meta[name='csrf-token']")
  ?.getAttribute("content")

const Hooks = {
  OpenRoomTab: {
    mounted() {
      this.handleEvent("open_room_tab", ({ url }) => {
        window.open(url, "_blank")
      })
    },
  },
  CountdownTimer: {
    mounted() {
      this.startCountdown()
    },
    updated() {
      this.startCountdown()
    },
    destroyed() {
      this.clearTimer()
    },
    startCountdown() {
      this.clearTimer()
      const startedAt = this.el.dataset.startedAt
      const duration = parseInt(this.el.dataset.duration, 10)
      if (!startedAt || !duration) return

      const endTime = new Date(startedAt).getTime() + duration * 1000
      const display = this.el.querySelector("[data-countdown-display]")
      if (!display) return

      const tick = () => {
        const remaining = Math.max(0, Math.ceil((endTime - Date.now()) / 1000))
        display.textContent = remaining
        if (remaining <= 5) {
          display.style.color = "#c62828"
        } else {
          display.style.color = ""
        }
        if (remaining <= 0) {
          this.clearTimer()
        }
      }
      tick()
      this._interval = setInterval(tick, 250)
    },
    clearTimer() {
      if (this._interval) {
        clearInterval(this._interval)
        this._interval = null
      }
    },
  },
}

const liveSocket = new LiveSocket("/live", Socket, {
  params: { _csrf_token: csrfToken },
  hooks: Hooks,
})

liveSocket.connect()

window.liveSocket = liveSocket
