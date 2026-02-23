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
}

const liveSocket = new LiveSocket("/live", Socket, {
  params: { _csrf_token: csrfToken },
  hooks: Hooks,
})

liveSocket.connect()

window.liveSocket = liveSocket
